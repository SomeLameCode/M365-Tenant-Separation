#Requires -Version 7.0

<#
.SYNOPSIS
    Updates [Client] user UPNs from @[destination-tenant].onmicrosoft.com
    to @[client-domain] after the custom domain has been added to the tenant.

.DESCRIPTION
    MAKES CHANGES to the [Client] Entra ID tenant. Run with care.

    Queries all users whose UPN ends with @[destination-tenant].onmicrosoft.com
    and updates them to the matching @[client-domain] address.

    Exchange Online automatically updates the primary SMTP address when the UPN
    changes -- no separate Exchange step is required.
    The .onmicrosoft.com address is retained as a secondary alias by Exchange Online.

    THREE MODES
    -----------
    Dry run (default)  -- lists all planned changes; no modifications made.
    Single user        -- processes one UPN only (use to validate before full run).
    Full run           -- processes all matching users.

    Always run dry first, then single user, then full.

    OUTPUT
    ------
    Writes .\output\<timestamp>\dst-upn-update-results.csv with columns:
      OldUPN, NewUPN, Status, ErrorMessage

    Status values: Updated | AlreadyCorrect | DryRun | Failed

.PARAMETER SingleUser
    UPN of a single user to process (must end with
    @[destination-tenant].onmicrosoft.com). When specified, only this user
    is processed regardless of -Commit.

.PARAMETER Commit
    Apply changes. Without this switch the script is a dry run.
    Ignored when -SingleUser is supplied without -Commit -- in that case the
    single-user run also requires -Commit to apply.

.PARAMETER TenantId
    [Client] tenant ID or domain. Defaults to
    [destination-tenant].onmicrosoft.com.

.EXAMPLE
    # Dry run -- see all planned changes
    .\Set-DstUserUPNs.ps1

.EXAMPLE
    # Single user dry run
    .\Set-DstUserUPNs.ps1 -SingleUser "jsmith@[destination-tenant].onmicrosoft.com"

.EXAMPLE
    # Single user -- apply
    .\Set-DstUserUPNs.ps1 -SingleUser "jsmith@[destination-tenant].onmicrosoft.com" -Commit

.EXAMPLE
    # Full run -- apply all
    .\Set-DstUserUPNs.ps1 -Commit

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph module
      - Global Administrator or User Administrator role in [Client] tenant

    Run AFTER:
      - [client-domain] has been added and verified in [Client] Entra
      - User accounts are enabled (Set-DstUsersAccountEnabled.ps1)

    Graph scope required: User.ReadWrite.All
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [string] $SingleUser = '',

    [switch] $Commit,

    [Parameter()]
    [string] $TenantId = '[destination-tenant].onmicrosoft.com'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ---------------------------------------------------------------------------
# Step 1: Prerequisites
# ---------------------------------------------------------------------------
Write-Step "Checking prerequisites"

if (-not (Get-Module Microsoft.Graph.Authentication -ListAvailable)) {
    Write-Info "Installing Microsoft.Graph module..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force -AllowClobber
}
Import-Module Microsoft.Graph.Authentication
Write-Info "Microsoft.Graph.Authentication: OK"

$sourceDomain = '[destination-tenant].onmicrosoft.com'
$targetDomain = '[client-domain]'

# Determine mode
if (-not $Commit) {
    $modeLabel = if ($SingleUser) { "DRY RUN (single user: $SingleUser)" } else { 'DRY RUN (all users)' }
    Write-Host "`n    *** $modeLabel -- no changes will be made. Pass -Commit to apply. ***" -ForegroundColor Yellow
} else {
    $modeLabel = if ($SingleUser) { "COMMIT (single user: $SingleUser)" } else { 'COMMIT (all users)' }
    Write-Host "`n    Mode: $modeLabel" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Step 2: Connect to Microsoft Graph
# ---------------------------------------------------------------------------
Write-Step "Connecting to Microsoft Graph ([Client] tenant)"
Write-Info "A browser window will open -- sign in with a Global Administrator or User Administrator account."

# Browser auth required for write operations (D-027/D-028 -- DeviceCodeCredential
# token renewal fails on subsequent API calls; browser auth is reliable).
Connect-MgGraph -Scopes 'User.ReadWrite.All' -NoWelcome -TenantId $TenantId

$mgContext = Get-MgContext
if (-not $mgContext -or -not $mgContext.Account) {
    throw "Authentication failed or was not completed. Re-run and sign in when prompted."
}
Write-Info "Connected as: $($mgContext.Account)"

# ---------------------------------------------------------------------------
# Step 3: Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$resultCsv = Join-Path $outputDir 'dst-upn-update-results.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# ---------------------------------------------------------------------------
# Step 4: Retrieve users
# ---------------------------------------------------------------------------
Write-Step "Retrieving users"

if ($SingleUser) {
    if ($SingleUser -notlike "*@$sourceDomain") {
        throw "SingleUser must be a UPN ending with @$sourceDomain. Got: $SingleUser"
    }
    $encodedUpn = [Uri]::EscapeDataString($SingleUser)
    $response = Invoke-MgGraphRequest -Method GET `
        -Uri "https://graph.microsoft.com/v1.0/users/$encodedUpn`?`$select=id,userPrincipalName,displayName" `
        -ErrorAction Stop
    $users = @($response)
    Write-Info "User: $($response.userPrincipalName)"
} else {
    # Retrieve all users on the source domain
    $users = [System.Collections.Generic.List[object]]::new()
    # endsWith requires ConsistencyLevel: eventual + $count=true (Graph advanced query)
    $uri = "https://graph.microsoft.com/v1.0/users?`$select=id,userPrincipalName,displayName&`$filter=endsWith(userPrincipalName,'@$sourceDomain')&`$count=true&`$top=999"

    do {
        $response = Invoke-MgGraphRequest -Method GET -Uri $uri `
            -Headers @{ ConsistencyLevel = 'eventual' } -ErrorAction Stop
        foreach ($u in $response.value) { $users.Add($u) }
        $uri = if ($response.PSObject.Properties['@odata.nextLink']) { $response.'@odata.nextLink' } else { $null }
    } while ($uri)

    Write-Info "Users found with @$sourceDomain UPN: $($users.Count)"
}

if ($users.Count -eq 0) {
    Write-Host "`n    No users found. Domain may already be updated or filter returned no results." -ForegroundColor Yellow
    try { Disconnect-MgGraph | Out-Null } catch {}
    exit 0
}

# ---------------------------------------------------------------------------
# Step 5: Process users
# ---------------------------------------------------------------------------
Write-Step "Processing users"

$results       = [System.Collections.Generic.List[PSCustomObject]]::new()
$cntUpdated    = 0
$cntAlready    = 0
$cntDryRun     = 0
$cntFailed     = 0

foreach ($user in $users) {
    $oldUpn = $user.userPrincipalName
    $local  = ($oldUpn -split '@')[0]
    $newUpn = "$local@$targetDomain"

    Write-Host "    $oldUpn" -NoNewline

    # Idempotency -- already on target domain
    if ($oldUpn -like "*@$targetDomain") {
        Write-Host " -> ALREADY CORRECT" -ForegroundColor Yellow
        $results.Add([PSCustomObject]@{
            OldUPN       = $oldUpn
            NewUPN       = $oldUpn
            Status       = 'AlreadyCorrect'
            ErrorMessage = ''
        })
        $cntAlready++
        continue
    }

    if (-not $Commit) {
        Write-Host " -> DRY RUN: $newUpn" -ForegroundColor Cyan
        $results.Add([PSCustomObject]@{
            OldUPN       = $oldUpn
            NewUPN       = $newUpn
            Status       = 'DryRun'
            ErrorMessage = ''
        })
        $cntDryRun++
        continue
    }

    # Apply change via REST PATCH (D-028 -- Invoke-MgGraphRequest, not Update-MgUser)
    try {
        $body = @{ userPrincipalName = $newUpn } | ConvertTo-Json
        Invoke-MgGraphRequest -Method PATCH `
            -Uri "https://graph.microsoft.com/v1.0/users/$($user.id)" `
            -Body $body `
            -ContentType 'application/json' `
            -ErrorAction Stop

        Write-Host " -> UPDATED to $newUpn" -ForegroundColor Green
        $results.Add([PSCustomObject]@{
            OldUPN       = $oldUpn
            NewUPN       = $newUpn
            Status       = 'Updated'
            ErrorMessage = ''
        })
        $cntUpdated++

    } catch {
        $errMsg = $_.Exception.Message
        Write-Host " -> FAILED" -ForegroundColor Red
        Write-Warn "Error: $errMsg"
        $results.Add([PSCustomObject]@{
            OldUPN       = $oldUpn
            NewUPN       = $newUpn
            Status       = 'Failed'
            ErrorMessage = $errMsg
        })
        $cntFailed++
    }
}

# ---------------------------------------------------------------------------
# Step 6: Export results
# ---------------------------------------------------------------------------
Write-Step "Saving results"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8
Write-Info "Results CSV: $resultCsv"

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph | Out-Null } catch {}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host @"

==============================================================
  Set-DstUserUPNs complete -- $timestamp
==============================================================
  Mode              : $modeLabel
  Connected as      : $($mgContext.Account)

  Users processed   : $($users.Count)
    Updated         : $cntUpdated
    Already correct : $cntAlready
    Dry run         : $cntDryRun
    Failed          : $cntFailed

  Results CSV       : $resultCsv

$(if (-not $Commit -and $cntDryRun -gt 0) {
"  NEXT STEPS:
  1. Review the results CSV -- confirm all planned UPNs look correct.
  2. Test with a single user before applying to all:
       .\Set-DstUserUPNs.ps1 -SingleUser ""user@$sourceDomain"" -Commit
  3. Apply to all users:
       .\Set-DstUserUPNs.ps1 -Commit"
} elseif ($Commit -and $SingleUser -and $cntUpdated -gt 0) {
"  NEXT STEPS:
  1. Verify in Entra admin centre: Users -> user -> UPN shows @$targetDomain.
  2. Confirm sign-in works with new UPN before running full update.
  3. Apply to all users:
       .\Set-DstUserUPNs.ps1 -Commit"
} elseif ($Commit -and $cntUpdated -gt 0) {
"  NEXT STEPS:
  1. Verify in Entra admin centre: Users -> All users ->
     confirm 0 users with @$sourceDomain UPN remaining.
  2. Proceed to MX switch (Step 2 of cutover runbook)."
} elseif ($cntFailed -gt 0) {
"  ACTION REQUIRED:
  Review Failed rows in results CSV. Common causes:
  - [client-domain] not yet verified in [Client] tenant
  - Insufficient permissions (need User Administrator or Global Administrator)
  - Duplicate UPN conflict (another object already uses that address)"
})
==============================================================
"@

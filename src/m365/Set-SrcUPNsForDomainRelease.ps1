<#
.SYNOPSIS
    Changes [Source Tenant] AD user UPNs and primary SMTP addresses from @[client-domain]
    to @[source-tenant-domain], preparing the domain for release to [Client].

.DESCRIPTION
    MAKES CHANGES to the [Source Tenant] on-premises Active Directory. Run with care.

    Reads the UPN mapping CSV and for each user whose Source Email Address is
    @[client-domain], locates the AD account and:

      1. Changes UserPrincipalName to localpart@[source-tenant-domain]
      2. Removes ALL proxyAddresses containing @[client-domain]
         (domain release requires complete removal -- no aliases can remain)
      3. Adds SMTP:localpart@[source-tenant-domain] as the new primary SMTP
      4. Updates the mail attribute to localpart@[source-tenant-domain]

    Rows already on @[source-tenant-domain] are skipped (AlreadyChanged).
    Rows not found in AD are logged as NotFound -- these are shared mailboxes
    (cloud-only Exchange Online objects) and must be updated separately via
    Exchange Online admin centre or EXO PowerShell.

    DRY RUN BY DEFAULT
    ------------------
    Without -Commit, the script logs all planned changes but makes no modifications.
    Always run dry first to verify the output CSV before applying.

    OUTPUT
    ------
    Writes .\output\<timestamp>\[source-tenant]-upn-change-results.csv with columns:
      SourceUPN, NewUPN, Status, Notes

    Status values: Changed | AlreadyChanged | NotFound | Skipped | Failed

.PARAMETER CsvPath
    Path to the UPN mapping CSV (default: ..\endpoint-mgmt\input\upn-to-change.csv
    relative to this script).

.PARAMETER DomainController
    Target domain controller hostname. Optional -- uses the default DC locator
    if omitted. Specify when running remotely or to ensure a consistent DC.

.PARAMETER Commit
    Apply changes. Without this switch the script is a read-only dry run.

.EXAMPLE
    # Dry run -- review planned changes before applying
    .\Set-SrcUPNsForDomainRelease.ps1

.EXAMPLE
    # Apply changes against a specific DC
    .\Set-SrcUPNsForDomainRelease.ps1 -Commit -DomainController "[Source Tenant]-DC01"

.NOTES
    Prerequisites:
      - ActiveDirectory PowerShell module (RSAT-AD-PowerShell feature)
      - Domain-joined machine, or run directly on a [Source Tenant] domain controller
      - Account with permission to write UserPrincipalName and proxyAddresses
        (Domain Admins, or delegated Exchange Recipient Administrator)

    Run AFTER BitTitan delta passes complete.
    BitTitan identifies source mailboxes by their current @[client-domain]
    address -- changing UPNs before the delta pass breaks the migration mapping.

    After this script completes:
      1. Trigger AD Connect sync: Start-ADSyncSyncCycle -PolicyType Delta
      2. Wait ~15 minutes for Entra to reflect the changes
      3. Verify in [Source Tenant] Entra admin centre: 0 users with @[client-domain] UPN
      4. Change shared mailbox primary addresses via Exchange Online EAC (manual)
      5. Remove [client-domain] from [Source Tenant] Entra custom domain names
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [string] $CsvPath = '',

    [Parameter()]
    [string] $DomainController = '',

    [switch] $Commit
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

if (-not (Get-Module ActiveDirectory -ListAvailable)) {
    throw "ActiveDirectory module not found. Install RSAT: Install-WindowsFeature RSAT-AD-PowerShell (Server) or Add-WindowsCapability -Online -Name Rsat.ActiveDirectory* (Windows 10/11)."
}

Import-Module ActiveDirectory
Write-Info "ActiveDirectory module: OK"

if (-not $Commit) {
    Write-Host "`n    *** DRY RUN MODE -- no changes will be made. Pass -Commit to apply. ***" -ForegroundColor Yellow
}

# ---------------------------------------------------------------------------
# Step 2: Resolve CSV path
# ---------------------------------------------------------------------------
Write-Step "Loading input CSV"

if ([string]::IsNullOrWhiteSpace($CsvPath)) {
    $CsvPath = Join-Path $PSScriptRoot '..\endpoint-mgmt\input\upn-to-change.csv'
}

if (-not (Test-Path $CsvPath)) {
    throw "Input CSV not found: $CsvPath"
}

$allRows = Import-Csv -Path $CsvPath -Encoding UTF8
Write-Info "Rows in CSV: $($allRows.Count)"

# ---------------------------------------------------------------------------
# Step 3: Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$resultCsv = Join-Path $outputDir '[source-tenant]-upn-change-results.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# ---------------------------------------------------------------------------
# Step 4: Build AD Get-ADUser parameters
# ---------------------------------------------------------------------------
$adParams = @{}
if (-not [string]::IsNullOrWhiteSpace($DomainController)) {
    $adParams['Server'] = $DomainController
    Write-Info "Target DC: $DomainController"
} else {
    Write-Info "Target DC: default (DC locator)"
}

# ---------------------------------------------------------------------------
# Step 5: Process each row
# ---------------------------------------------------------------------------
Write-Step "Processing users"

$sourceDomain = '@[client-domain]'
$newDomain    = '[source-tenant-domain]'

$results       = [System.Collections.Generic.List[PSCustomObject]]::new()
$cntChanged    = 0
$cntAlready    = 0
$cntNotFound   = 0
$cntSkipped    = 0
$cntFailed     = 0

foreach ($row in $allRows) {
    $sourceAddr = $row.'Source Email Address'.Trim()

    # Skip rows not on @[client-domain] (already on [source-tenant] or other domain)
    if ($sourceAddr -notmatch [regex]::Escape($sourceDomain)) {
        Write-Host "    $sourceAddr" -NoNewline
        Write-Host " -> SKIPPED (not @[client-domain])" -ForegroundColor DarkGray
        $results.Add([PSCustomObject]@{
            SourceUPN = $sourceAddr
            NewUPN    = ''
            Status    = 'Skipped'
            Notes     = 'Source address is not @[client-domain] -- no AD change needed'
        })
        $cntSkipped++
        continue
    }

    $localPart = ($sourceAddr -split '@')[0]
    $newUPN    = "$localPart@$newDomain"

    Write-Host "    $sourceAddr" -NoNewline

    # Look up AD user by current UPN
    try {
        $adUser = Get-ADUser @adParams `
            -Filter "UserPrincipalName -eq '$sourceAddr'" `
            -Properties UserPrincipalName, mail, proxyAddresses `
            -ErrorAction Stop |
            Select-Object -First 1
    } catch {
        $adUser = $null
        Write-Warn "AD query failed for $sourceAddr`: $($_.Exception.Message)"
    }

    if (-not $adUser) {
        Write-Host " -> NOT FOUND (shared mailbox -- handle via EXO)" -ForegroundColor DarkYellow
        $results.Add([PSCustomObject]@{
            SourceUPN = $sourceAddr
            NewUPN    = $newUPN
            Status    = 'NotFound'
            Notes     = 'No AD user found at this UPN. Likely a cloud-only shared mailbox -- update primary address via Exchange Online admin centre or EXO PowerShell (Set-Mailbox -PrimarySmtpAddress).'
        })
        $cntNotFound++
        continue
    }

    # Idempotency -- already changed
    if ($adUser.UserPrincipalName -like "*@$newDomain") {
        Write-Host " -> ALREADY CHANGED ($($adUser.UserPrincipalName))" -ForegroundColor Yellow
        $results.Add([PSCustomObject]@{
            SourceUPN = $sourceAddr
            NewUPN    = $adUser.UserPrincipalName
            Status    = 'AlreadyChanged'
            Notes     = 'UPN already updated to @[source-tenant-domain]'
        })
        $cntAlready++
        continue
    }

    # Build new proxyAddresses list:
    # - Remove all entries containing @[client-domain]
    # - Add new primary SMTP
    # - Preserve everything else
    $currentProxies = @($adUser.proxyAddresses)
    $cleanedProxies = [System.Collections.Generic.List[string]]::new()
    foreach ($proxy in $currentProxies) {
        if ($proxy -notmatch [regex]::Escape($sourceDomain)) {
            # Remove existing primary SMTP marker if any (will re-add new primary below)
            if ($proxy -cmatch '^SMTP:') {
                $cleanedProxies.Add($proxy -replace '^SMTP:', 'smtp:')
            } else {
                $cleanedProxies.Add($proxy)
            }
        }
        # Silently drop all @[client-domain] entries
    }
    # Add new primary SMTP (uppercase SMTP = primary)
    $cleanedProxies.Insert(0, "SMTP:$newUPN")

    if (-not $Commit) {
        # Dry run -- report only
        $removedProxies = $currentProxies | Where-Object { $_ -match [regex]::Escape($sourceDomain) }
        Write-Host " -> DRY RUN: would change to $newUPN" -ForegroundColor Cyan
        Write-Info "       Current UPN      : $($adUser.UserPrincipalName)"
        Write-Info "       New UPN           : $newUPN"
        Write-Info "       mail attribute    : $($adUser.mail) -> $newUPN"
        Write-Info "       Proxy to remove   : $($removedProxies -join ', ')"
        Write-Info "       New primary proxy : SMTP:$newUPN"
        $results.Add([PSCustomObject]@{
            SourceUPN = $sourceAddr
            NewUPN    = $newUPN
            Status    = 'DryRun'
            Notes     = "Would set UPN + mail to $newUPN; remove $($removedProxies.Count) @[client-domain] proxy entries; add SMTP:$newUPN"
        })
        $cntChanged++
    } else {
        # Apply changes
        try {
            Set-ADUser @adParams -Identity $adUser.DistinguishedName `
                -UserPrincipalName $newUPN `
                -EmailAddress $newUPN `
                -Replace @{ proxyAddresses = $cleanedProxies.ToArray() } `
                -ErrorAction Stop

            Write-Host " -> CHANGED to $newUPN" -ForegroundColor Green
            $results.Add([PSCustomObject]@{
                SourceUPN = $sourceAddr
                NewUPN    = $newUPN
                Status    = 'Changed'
                Notes     = "UPN, mail, and proxyAddresses updated to @$newDomain"
            })
            $cntChanged++
        } catch {
            $errMsg = $_.Exception.Message
            Write-Host " -> FAILED" -ForegroundColor Red
            Write-Warn "Error: $errMsg"
            $results.Add([PSCustomObject]@{
                SourceUPN = $sourceAddr
                NewUPN    = $newUPN
                Status    = 'Failed'
                Notes     = $errMsg
            })
            $cntFailed++
        }
    }
}

# ---------------------------------------------------------------------------
# Step 6: Export results
# ---------------------------------------------------------------------------
Write-Step "Saving results"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8
Write-Info "Results CSV: $resultCsv"

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$modeLabel = if ($Commit) { 'COMMIT' } else { 'DRY RUN' }

Write-Host @"

==============================================================
  Set-SrcUPNsForDomainRelease complete -- $timestamp
==============================================================
  Mode              : $modeLabel
  Total rows        : $($allRows.Count)
    Changed         : $cntChanged$(if (-not $Commit -and $cntChanged -gt 0) { ' (dry run -- not applied)' })
    Already changed : $cntAlready
    Not found (EXO) : $cntNotFound
    Skipped         : $cntSkipped
    Failed          : $cntFailed

  Results CSV       : $resultCsv

$(if (-not $Commit) {
"  NEXT STEP: Review the results CSV, then re-run with -Commit to apply changes.
  Example: .\Set-SrcUPNsForDomainRelease.ps1 -Commit"
} else {
"  NEXT STEPS:
  1. Trigger AD Connect delta sync on the AD Connect server:
       Start-ADSyncSyncCycle -PolicyType Delta
  2. Wait ~15 minutes, then verify in [Source Tenant] Entra admin centre:
       Users -> All users -> confirm 0 users with @[client-domain] UPN
  3. Handle NotFound rows (shared mailboxes) via Exchange Online EAC:
       Exchange admin centre -> Recipients -> Mailboxes -> select mailbox
       -> Email address tab -> remove @[client-domain] -> add @[source-tenant-domain] as primary
  4. Once all objects are clear: [Source Tenant] Entra admin centre -> Custom domain names
       -> [client-domain] -> Remove domain"
})
==============================================================
"@

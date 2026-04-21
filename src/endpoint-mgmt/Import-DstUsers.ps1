#Requires -Version 7.0

<#
.SYNOPSIS
    Creates [Client] user accounts in Entra ID from a CSV using Microsoft Graph.

.DESCRIPTION
    MAKES CHANGES to the [Client] Entra ID tenant. Run with care.

    Reads .\input\dst-users-import_v02.csv and creates accounts via New-MgUser.
    All accounts are created DISABLED (AccountEnabled = $false) with
    ForceChangePasswordNextSignIn = $true.

    PILOT MODE (-PilotOnly switch)
    ------------------------------
    Processes only the first row of the CSV. Use this to validate a single account
    in the Entra portal before committing to a full import.

    FULL IMPORT (no switch)
    -----------------------
    Processes all rows. The script is idempotent — if the pilot user already exists
    it is skipped automatically. Safe to re-run after partial failures.

    OUTPUT
    ------
    Writes .\output\<timestamp>\import-results.csv with columns:
      UserPrincipalName, DisplayName, Status, ErrorMessage

    Status values: Created | Skipped | Failed

.PARAMETER PilotOnly
    When present, process only the first user row. Omit to process all users.

.EXAMPLE
    # Pilot run — import first user only
    .\Import-DstUsers.ps1 -PilotOnly

.EXAMPLE
    # Full import — all users (pilot user skipped automatically if already created)
    .\Import-DstUsers.ps1

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph module  (script will offer to install if missing)
      - Global Administrator or User Administrator role in [Client] tenant

    Graph scope required:
      User.ReadWrite.All

    Input file:
      src/input/dst-users-import_v02.csv

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [switch] $PilotOnly,
    # Supply the [Client] tenant domain or GUID to avoid reusing a cached
    # session from a different tenant (e.g. '[destination-tenant].onmicrosoft.com').
    [Parameter()]
    [string] $TenantId = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Helpers ───────────────────────────────────────────────────────────────────

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ── Step 1: Prerequisites ─────────────────────────────────────────────────────

Write-Step "Checking prerequisites"

if (-not (Get-Module Microsoft.Graph.Authentication -ListAvailable)) {
    Write-Info "Installing Microsoft.Graph module..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force -AllowClobber
}

Import-Module Microsoft.Graph.Authentication

Write-Info "Microsoft.Graph.Authentication: OK"

# ── Step 2: Load CSV ──────────────────────────────────────────────────────────

Write-Step "Loading input CSV"

$inputCsv = Join-Path $PSScriptRoot 'input\dst-users-import.csv'

if (-not (Test-Path $inputCsv)) {
    throw "Input CSV not found: $inputCsv"
}

$allUsers = Import-Csv -Path $inputCsv -Encoding UTF8

if ($PilotOnly) {
    Write-Host "`n    PILOT MODE: processing first user only." -ForegroundColor Yellow
    $users = $allUsers | Select-Object -First 1
} else {
    $users = $allUsers
}

Write-Info "Users in CSV     : $($allUsers.Count)"
Write-Info "Users to process : $($users.Count)"

# ── Step 3: Output folder ─────────────────────────────────────────────────────

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$resultCsv = Join-Path $outputDir 'import-results.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory : $outputDir"

# ── Step 4: Connect to Microsoft Graph ────────────────────────────────────────

Write-Step "Connecting to Microsoft Graph ([Client] tenant)"
Write-Info "A browser window will open for interactive sign-in."
Write-Info "Sign in with a Global Administrator or User Administrator account."

$connectParams = @{ Scopes = 'User.ReadWrite.All'; NoWelcome = $true }
# Note: UseDeviceAuthentication is intentionally omitted here.
# The DeviceCodeCredential SDK bug causes token renewal to fail on subsequent API
# calls (Invoke-MgGraphRequest throws "Object reference not set to an instance of
# an object"). Browser-based interactive auth is reliable for this script.
# TenantId below still scopes the sign-in to the correct tenant.
if (-not [string]::IsNullOrWhiteSpace($TenantId)) {
    $connectParams['TenantId'] = $TenantId
    Write-Info "Scoping sign-in to tenant: $TenantId"
}
Connect-MgGraph @connectParams

$mgContext = Get-MgContext
if (-not $mgContext -or -not $mgContext.Account) {
    throw "Microsoft Graph authentication failed or was not completed. Re-run the script and sign in when prompted."
}

Write-Info "Connected as: $($mgContext.Account)"

# ── Step 5: Create users ──────────────────────────────────────────────────────

Write-Step "Creating users"

$results      = [System.Collections.Generic.List[PSCustomObject]]::new()
$countCreated = 0
$countSkipped = 0
$countFailed  = 0

foreach ($row in $users) {
    $upn         = $row.UserPrincipalName.Trim()
    $displayName = $row.DisplayName.Trim()

    Write-Host "    $upn" -NoNewline

    # Idempotency — skip if user already exists
    try {
        $existing = Invoke-MgGraphRequest -Method GET `
            -Uri "https://graph.microsoft.com/v1.0/users/$([Uri]::EscapeDataString($upn))" `
            -ErrorAction Stop
    } catch { $existing = $null }
    if ($existing) {
        Write-Host " -> SKIPPED (already exists)" -ForegroundColor Yellow
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Skipped'
            ErrorMessage      = 'User already exists in Entra ID'
        })
        $countSkipped++
        continue
    }

    # Build BusinessPhones list — must serialize as a JSON array, never a bare string.
    # ConvertTo-Json unwraps single-element PowerShell arrays to primitives;
    # List[string] always serializes as [] regardless of element count.
    $businessPhones = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($row.BusinessPhone)) {
        $businessPhones.Add($row.BusinessPhone.Trim())
    }

    # IMPORTANT: use [System.Convert]::ToBoolean() — not [bool]"FALSE" which
    # evaluates to $true for any non-empty string, silently breaking AccountEnabled.
    $accountEnabled              = [System.Convert]::ToBoolean($row.AccountEnabled)
    $forceChangePasswordNextSignIn = [System.Convert]::ToBoolean($row.ForceChangePasswordNextSignIn)

    $passwordProfile = @{
        Password                      = $row.TempPassword
        ForceChangePasswordNextSignIn = $forceChangePasswordNextSignIn
    }

    try {
        $body = @{
            userPrincipalName = $upn
            displayName       = $displayName
            givenName         = $row.GivenName.Trim()
            surname           = $row.Surname.Trim()
            mailNickname      = $row.MailNickname.Trim()
            accountEnabled    = $accountEnabled
            passwordProfile   = @{
                password                      = $row.TempPassword
                forceChangePasswordNextSignIn = $forceChangePasswordNextSignIn
            }
            businessPhones    = $businessPhones
        }

        # Graph rejects empty strings for all optional/validated properties — omit when blank.
        # usageLocation must be a valid ISO 3166-1 alpha-2 code (e.g. 'AU') or absent.
        foreach ($field in @(
            @{ Key = 'department';       Value = $row.Department },
            @{ Key = 'companyName';      Value = $row.CompanyName },
            @{ Key = 'usageLocation';    Value = $row.UsageLocation },
            @{ Key = 'mobilePhone';      Value = $row.MobilePhone },
            @{ Key = 'jobTitle';         Value = $row.JobTitle },
            @{ Key = 'officeLocation';   Value = $row.OfficeLocation },
            @{ Key = 'streetAddress';    Value = $row.StreetAddress },
            @{ Key = 'city';             Value = $row.City },
            @{ Key = 'state';            Value = $row.State },
            @{ Key = 'postalCode';       Value = $row.PostalCode },
            @{ Key = 'country';          Value = $row.Country },
            @{ Key = 'preferredLanguage'; Value = $row.PreferredLanguage }
        )) {
            if (-not [string]::IsNullOrWhiteSpace($field.Value)) {
                $body[$field.Key] = $field.Value.Trim()
            }
        }

        $json = $body | ConvertTo-Json -Depth 5
        $resp = Invoke-MgGraphRequest -Method POST `
            -Uri 'https://graph.microsoft.com/v1.0/users' `
            -Body $json `
            -ContentType 'application/json' `
            -SkipHttpErrorCheck `
            -OutputType PSObject

        if ($resp -and $resp.PSObject.Properties['error']) {
            throw "$($resp.error.code): $($resp.error.message)"
        }

        Write-Host " -> CREATED" -ForegroundColor Green
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Created'
            ErrorMessage      = ''
        })
        $countCreated++

    } catch {
        $errMsg = $_.Exception.Message
        Write-Host " -> FAILED" -ForegroundColor Red
        Write-Warn "Error: $errMsg"
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Failed'
            ErrorMessage      = $errMsg
        })
        $countFailed++
    }
}

# ── Step 6: Export results ────────────────────────────────────────────────────

Write-Step "Saving results"

$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8
Write-Info "Results CSV: $resultCsv"

# ── Disconnect ────────────────────────────────────────────────────────────────

try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

# ── Summary ───────────────────────────────────────────────────────────────────

$modeLabel = if ($PilotOnly) { 'PILOT (first user only)' } else { "FULL ($($allUsers.Count) users)" }

Write-Host @"

==============================================================
  Import-DstUsers complete — $timestamp
==============================================================
  Mode              : $modeLabel
  Connected as      : $($mgContext.Account)

  Users in CSV      : $($allUsers.Count)
  Users processed   : $($users.Count)
    Created         : $countCreated
    Skipped (exist) : $countSkipped
    Failed          : $countFailed

  Results CSV       : $resultCsv

  Next steps:
$(if ($PilotOnly) {
"    1. Open Entra admin center -> Users -> All users -> find pilot user by UPN.
    2. Verify all attributes match the CSV (name, job title, department, etc.).
    3. Confirm account is DISABLED and password requires change at sign-in.
    4. Check Usage Location is set to AU (required before licence assignment).
    5. If pilot user looks correct, re-run WITHOUT -PilotOnly to import all users.
       The pilot user will be automatically skipped (already exists)."
} else {
"    1. Review import-results.csv for any Failed rows.
    2. For failed users: check ErrorMessage, correct the source CSV, and re-run.
       Already-created users are skipped safely — no duplicates will be created.
    3. Assign M365 licences to all users (UsageLocation must be AU — already set).
    4. Accounts are DISABLED. Enable each account at migration cutover."
})
==============================================================
"@

#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Applies shared mailbox permissions in the [Client] Exchange Online tenant.

.DESCRIPTION
    MAKES CHANGES to the [Client] Exchange Online tenant. Run with care.

    Reads src\input\dst-shared-mailbox-permissions.csv (produced by
    New-DstSharedMailboxPermissionsCsv.ps1) and applies FullAccess, SendAs, and
    SendOnBehalf permissions to shared mailboxes in Exchange Online.

    The script is IDEMPOTENT -- existing permissions are detected and logged as
    'AlreadyExists' rather than re-applied. Safe to re-run after partial failures.

    PILOT MODE (-PilotMailbox)
    --------------------------
    Processes only rows for the specified destination mailbox address.
    Confirm the pilot mailbox in EAC before running the full set.

    FULL RUN (no -PilotMailbox)
    ---------------------------
    Processes all rows in the input CSV.

    MANUAL PERMISSIONS (not covered by this script)
    ------------------------------------------------
    Some trustees were skipped during CSV generation because only a display name
    was stored in the source tenant (no UPN available). These must be applied manually:

        Mailbox                         Permission   Trustee to add
        location1s-wages1@[client-domain]   SendOnBehalf user@[destination-tenant].onmicrosoft.com
        location1s-wages2@[client-domain]   SendOnBehalf user@[destination-tenant].onmicrosoft.com

    Apply via EAC -> Recipients -> Shared -> [mailbox] -> Manage mailbox delegation,
    or run Set-Mailbox manually:
        Set-Mailbox -Identity location1s-wages1@[destination-tenant].onmicrosoft.com ``
                    -GrantSendOnBehalfTo @{Add='user@[destination-tenant].onmicrosoft.com'}
        Set-Mailbox -Identity location1s-wages2@[destination-tenant].onmicrosoft.com ``
                    -GrantSendOnBehalfTo @{Add='user@[destination-tenant].onmicrosoft.com'}

    OUTPUT
    ------
    Writes .\output\<timestamp>\shared-mailbox-permission-results.csv with columns:
        SharedMailboxDestination, Permission, TrusteeDestinationEmail, Status, ErrorMessage

    Status values: Applied | AlreadyExists | Failed

.PARAMETER PilotMailbox
    Destination address of a single shared mailbox to process.
    Example: Location1North@[destination-tenant].onmicrosoft.com
    When omitted, all rows in the input CSV are processed.

.EXAMPLE
    # Pilot -- Location1 North Branch only
    pwsh -File .\src\Set-DstSharedMailboxPermissions.ps1 `
         -PilotMailbox Location1North@[destination-tenant].onmicrosoft.com

.EXAMPLE
    # Full run -- all shared mailboxes
    pwsh -File .\src\Set-DstSharedMailboxPermissions.ps1

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+
      - Exchange Administrator or Global Administrator role in [Client] tenant

    Authentication:
      Interactive device-login flow. Sign in with a [Client] admin account when
      prompted (e.g. your admin account at @[destination-tenant].onmicrosoft.com).

    Input file:
      src\input\dst-shared-mailbox-permissions.csv
      (produced by New-DstSharedMailboxPermissionsCsv.ps1)

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $PilotMailbox
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ---------------------------------------------------------------------------
# Step 1: Prerequisites
# ---------------------------------------------------------------------------

Write-Step "Checking prerequisites"

if (-not (Get-Module ExchangeOnlineManagement -ListAvailable)) {
    Write-Info "Installing ExchangeOnlineManagement module..."
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force
}
Import-Module ExchangeOnlineManagement
Write-Info "ExchangeOnlineManagement: OK"

# ---------------------------------------------------------------------------
# Step 2: Load CSV
# ---------------------------------------------------------------------------

Write-Step "Loading input CSV"

$inputCsv = Join-Path $PSScriptRoot 'input\dst-shared-mailbox-permissions.csv'

if (-not (Test-Path $inputCsv)) {
    throw "Input CSV not found: $inputCsv`nRun New-DstSharedMailboxPermissionsCsv.ps1 first."
}

$allRows = Import-Csv -Path $inputCsv -Encoding UTF8

if ($PilotMailbox) {
    Write-Host "`n    PILOT MODE: processing '$PilotMailbox' only." -ForegroundColor Yellow
    $rows = @($allRows | Where-Object { $_.SharedMailboxDestination -ieq $PilotMailbox })
    if ($rows.Count -eq 0) {
        throw "No rows found for mailbox '$PilotMailbox' in $inputCsv.`nCheck the address matches the SharedMailboxDestination column exactly."
    }
} else {
    $rows = $allRows
}

Write-Info "Total rows in CSV    : $($allRows.Count)"
Write-Info "Rows to process      : $($rows.Count)"

# ---------------------------------------------------------------------------
# Step 3: Output folder
# ---------------------------------------------------------------------------

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$resultCsv = Join-Path $outputDir 'shared-mailbox-permission-results.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory     : $outputDir"

# ---------------------------------------------------------------------------
# Step 4: Connect to [Client] Exchange Online
# ---------------------------------------------------------------------------

Write-Step "Connecting to [Client] Exchange Online"
Write-Info "Open https://microsoft.com/devicelogin and enter the code shown below."
Write-Info "Sign in with a [Client] Exchange Administrator or Global Administrator account."

Connect-ExchangeOnline -Device -ShowBanner:$false

Write-Info "Connected to Exchange Online."

# ---------------------------------------------------------------------------
# Step 5: Apply permissions
# ---------------------------------------------------------------------------

Write-Step "Applying permissions"

$results      = [System.Collections.Generic.List[PSCustomObject]]::new()
$countApplied = 0
$countExists  = 0
$countFailed  = 0

foreach ($row in $rows) {
    $mailbox    = $row.SharedMailboxDestination.Trim()
    $permission = $row.Permission.Trim()
    $trustee    = $row.TrusteeDestinationEmail.Trim()

    Write-Host ("    [{0,-13}] {1} <- {2}" -f $permission, $mailbox, $trustee) -NoNewline

    try {
        switch ($permission) {

            'FullAccess' {
                $existing = Get-MailboxPermission -Identity $mailbox -User $trustee `
                                -ErrorAction SilentlyContinue |
                            Where-Object { $_.AccessRights -contains 'FullAccess' }

                if ($existing) {
                    Write-Host " -> ALREADY EXISTS" -ForegroundColor Yellow
                    $results.Add([PSCustomObject]@{
                        SharedMailboxDestination = $mailbox
                        Permission               = $permission
                        TrusteeDestinationEmail  = $trustee
                        Status                   = 'AlreadyExists'
                        ErrorMessage             = ''
                    })
                    $countExists++
                    break
                }

                Add-MailboxPermission -Identity $mailbox `
                    -User $trustee `
                    -AccessRights FullAccess `
                    -InheritanceType All `
                    -Confirm:$false | Out-Null

                Write-Host " -> APPLIED" -ForegroundColor Green
                $results.Add([PSCustomObject]@{
                    SharedMailboxDestination = $mailbox
                    Permission               = $permission
                    TrusteeDestinationEmail  = $trustee
                    Status                   = 'Applied'
                    ErrorMessage             = ''
                })
                $countApplied++
            }

            'SendAs' {
                $existing = Get-RecipientPermission -Identity $mailbox -Trustee $trustee `
                                -ErrorAction SilentlyContinue |
                            Where-Object { $_.AccessRights -contains 'SendAs' }

                if ($existing) {
                    Write-Host " -> ALREADY EXISTS" -ForegroundColor Yellow
                    $results.Add([PSCustomObject]@{
                        SharedMailboxDestination = $mailbox
                        Permission               = $permission
                        TrusteeDestinationEmail  = $trustee
                        Status                   = 'AlreadyExists'
                        ErrorMessage             = ''
                    })
                    $countExists++
                    break
                }

                Add-RecipientPermission -Identity $mailbox `
                    -Trustee $trustee `
                    -AccessRights SendAs `
                    -Confirm:$false | Out-Null

                Write-Host " -> APPLIED" -ForegroundColor Green
                $results.Add([PSCustomObject]@{
                    SharedMailboxDestination = $mailbox
                    Permission               = $permission
                    TrusteeDestinationEmail  = $trustee
                    Status                   = 'Applied'
                    ErrorMessage             = ''
                })
                $countApplied++
            }

            'SendOnBehalf' {
                # Set-Mailbox -GrantSendOnBehalfTo @{Add=...} is additive and safe to
                # call even if the trustee is already present -- EXO does not error on
                # duplicates for this operation.
                Set-Mailbox -Identity $mailbox `
                    -GrantSendOnBehalfTo @{Add = $trustee} `
                    -Confirm:$false

                Write-Host " -> APPLIED" -ForegroundColor Green
                $results.Add([PSCustomObject]@{
                    SharedMailboxDestination = $mailbox
                    Permission               = $permission
                    TrusteeDestinationEmail  = $trustee
                    Status                   = 'Applied'
                    ErrorMessage             = ''
                })
                $countApplied++
            }

            default {
                throw "Unknown permission type '$permission' -- expected FullAccess, SendAs, or SendOnBehalf."
            }
        }

    } catch {
        $errMsg = $_.Exception.Message
        Write-Host " -> FAILED" -ForegroundColor Red
        Write-Warn "Error: $errMsg"
        $results.Add([PSCustomObject]@{
            SharedMailboxDestination = $mailbox
            Permission               = $permission
            TrusteeDestinationEmail  = $trustee
            Status                   = 'Failed'
            ErrorMessage             = $errMsg
        })
        $countFailed++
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

try { Disconnect-ExchangeOnline -Confirm:$false } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------

$modeLabel = if ($PilotMailbox) { "PILOT ($PilotMailbox)" } else { "FULL ($($allRows.Count) rows total)" }

Write-Host @"

==============================================================
  Set-DstSharedMailboxPermissions complete -- $timestamp
==============================================================
  Mode           : $modeLabel
  Rows processed : $($rows.Count)
    Applied      : $countApplied
    Already OK   : $countExists
    Failed       : $countFailed

  Results CSV    : $resultCsv

  Next steps:
$(if ($PilotMailbox) {
"    1. Open EAC -> Recipients -> Shared -> open '$PilotMailbox'.
    2. Go to 'Manage mailbox delegation' and verify:
         - Full Access entries match expected users
         - Send As entries match expected users
         - Send on Behalf entries match expected users
    3. Review results CSV for any Failed rows and resolve before full run.
    4. If pilot is confirmed, re-run WITHOUT -PilotMailbox to apply all mailboxes.
    5. After full run, apply MANUAL permissions listed in this script's .DESCRIPTION."
} else {
"    1. Review results CSV for any Failed rows.
       For failed entries: check ErrorMessage, resolve, and re-run.
       Already-applied permissions are skipped safely -- no duplicates.
    2. Spot-check a few mailboxes in EAC -> Recipients -> Shared.
    3. Apply MANUAL permissions listed in this script's .DESCRIPTION section
       (SendOnBehalf entries that could not be resolved from display names)."
})
==============================================================
"@

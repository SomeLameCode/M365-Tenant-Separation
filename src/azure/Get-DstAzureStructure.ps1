#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of the [Client] Azure management group hierarchy and subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure using the same Entra ID tenant as the [Client] M365 environment
    ([destination-tenant].onmicrosoft.com) and reports:

      - All management groups (flat list + indented hierarchy tree)
      - All subscriptions visible to the signed-in account

    Useful for tracking management group and subscription changes being made by a colleague
    without requiring access to the Azure portal.

    OUTPUT
    ------
    Console : indented hierarchy tree, then subscription table
    CSV     : .\output\<timestamp>\azure-management-groups.csv
              .\output\<timestamp>\azure-subscriptions.csv

.PARAMETER TenantId
    Entra tenant ID (GUID) of the [Client] tenant. Optional — if omitted, Azure will
    sign you in to your default tenant. Supply it to ensure you land in the correct tenant
    when the signed-in account has access to multiple tenancies.

.EXAMPLE
    # Sign in to default tenant
    .\Get-DstAzureStructure.ps1

.EXAMPLE
    # Sign in scoped to a specific tenant
    .\Get-DstAzureStructure.ps1 -TenantId "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az module  (script will offer to install if missing)
      - Reader role on the root management group (or individual management groups/subscriptions)

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

[CmdletBinding()]
param(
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

foreach ($mod in @('Az.Accounts', 'Az.Resources')) {
    if (-not (Get-Module $mod -ListAvailable)) {
        Write-Info "Installing Az module (required for $mod)..."
        Install-Module Az -Scope CurrentUser -Force -AllowClobber
        break
    }
}

Import-Module Az.Accounts  -ErrorAction Stop
Import-Module Az.Resources -ErrorAction Stop

Write-Info "Az.Accounts : OK"
Write-Info "Az.Resources: OK"

# ── Step 2: Output folder ─────────────────────────────────────────────────────

$timestamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir  = Join-Path (Get-Location) "output\$timestamp"
$mgCsv      = Join-Path $outputDir 'azure-management-groups.csv'
$subCsv     = Join-Path $outputDir 'azure-subscriptions.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# ── Step 3: Connect to Azure ──────────────────────────────────────────────────

Write-Step "Connecting to Azure"
Write-Info "A browser window will open for interactive sign-in."

$connectParams = @{}
if (-not [string]::IsNullOrWhiteSpace($TenantId)) {
    $connectParams['TenantId'] = $TenantId
    Write-Info "Scoping sign-in to TenantId: $TenantId"
}

Connect-AzAccount @connectParams | Out-Null

$context = Get-AzContext
if (-not $context -or -not $context.Account) {
    throw "Azure authentication failed or was not completed. Re-run the script and sign in when prompted."
}

Write-Info "Connected as : $($context.Account.Id)"
Write-Info "Tenant       : $($context.Tenant.Id)"

# ── Step 4: Management groups — flat list ─────────────────────────────────────

Write-Step "Reading management groups"

$mgList = Get-AzManagementGroup -ErrorAction SilentlyContinue

if (-not $mgList -or $mgList.Count -eq 0) {
    Write-Warn "No management groups returned. The account may lack Reader access on the root management group."
    Write-Warn "Ask your colleague to grant you 'Management Group Reader' at the tenant root level."
    $mgRows = @()
} else {
    Write-Info "Management groups found: $($mgList.Count)"

    $mgRows = $mgList | ForEach-Object {
        [PSCustomObject]@{
            Id               = $_.Id
            Name             = $_.Name
            DisplayName      = $_.DisplayName
            TenantId         = $_.TenantId
            Type             = $_.Type
        }
    } | Sort-Object DisplayName

    $mgRows | Export-Csv -Path $mgCsv -NoTypeInformation -Encoding UTF8
    Write-Info "Saved: $mgCsv"
}

# ── Step 5: Management group hierarchy tree ───────────────────────────────────

Write-Step "Management group hierarchy"

# Find root group — the one whose name matches the tenant ID
$rootGroup = $mgList | Where-Object { $_.Name -eq $context.Tenant.Id } | Select-Object -First 1

if ($rootGroup) {
    try {
        $rootExpanded = Get-AzManagementGroup -GroupName $rootGroup.Name -Expand -Recurse -ErrorAction Stop

        function Write-MgTree ([object]$node, [int]$depth = 0) {
            $indent = '    ' + ('  ' * $depth) + $(if ($depth -gt 0) { '|- ' } else { '' })
            $label  = if ($node.DisplayName) { $node.DisplayName } else { $node.Name }
            Write-Host "$indent$label" -ForegroundColor $(if ($depth -eq 0) { 'White' } else { 'Gray' })
            if ($node.Children) {
                foreach ($child in $node.Children | Sort-Object DisplayName) {
                    Write-MgTree $child ($depth + 1)
                }
            }
        }

        Write-MgTree $rootExpanded

    } catch {
        Write-Warn "Could not expand hierarchy: $($_.Exception.Message)"
        Write-Info "Flat list (no hierarchy available):"
        $mgRows | ForEach-Object { Write-Info "  $($_.DisplayName)" }
    }
} else {
    Write-Warn "Root management group not identified. Showing flat list:"
    $mgRows | ForEach-Object { Write-Info "  $($_.DisplayName)" }
}

# ── Step 6: Subscriptions ─────────────────────────────────────────────────────

Write-Step "Reading subscriptions"

$subs = Get-AzSubscription -TenantId $context.Tenant.Id -ErrorAction SilentlyContinue

if (-not $subs -or $subs.Count -eq 0) {
    Write-Warn "No subscriptions returned. The account may not have Reader access on any subscription."
    $subRows = @()
} else {
    Write-Info "Subscriptions found: $($subs.Count)"

    $subRows = $subs | ForEach-Object {
        [PSCustomObject]@{
            SubscriptionId   = $_.Id
            Name             = $_.Name
            TenantId         = $_.TenantId
            State            = $_.State
        }
    } | Sort-Object Name

    $subRows | Export-Csv -Path $subCsv -NoTypeInformation -Encoding UTF8
    Write-Info "Saved: $subCsv"

    Write-Host ""
    $subRows | Format-Table -AutoSize | Out-String | ForEach-Object { Write-Host $_ }
}

# ── Disconnect ────────────────────────────────────────────────────────────────

try { Disconnect-AzAccount | Out-Null } catch { <# ignore cleanup errors #> }

# ── Summary ───────────────────────────────────────────────────────────────────

Write-Host @"

==============================================================
  Get-DstAzureStructure complete — $timestamp
==============================================================
  Connected as        : $($context.Account.Id)
  Tenant              : $($context.Tenant.Id)

  Management groups   : $($mgRows.Count)
  Subscriptions       : $($subRows.Count)

  Output folder       : $outputDir
$(if ($mgRows.Count -gt 0) { "  Management groups   : $mgCsv" })
$(if ($subRows.Count -gt 0) { "  Subscriptions       : $subCsv" })

  NOTE: If counts are lower than expected, the signed-in account
  may need 'Management Group Reader' granted at the tenant root:
    Azure portal -> Management groups -> Tenant Root Group ->
    Access control (IAM) -> Add role assignment -> Reader
==============================================================
"@

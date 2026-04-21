#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of Azure RBAC role assignments and custom role definitions
    across all [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    For each subscription it collects all role assignments (users, groups, service
    principals, managed identities) and any custom role definitions. Scope is parsed
    into a human-readable level (Subscription / ResourceGroup / Resource).

    Resource types collected:
      1. rbac-role-assignments.csv  -- All assignments with scope, principal type, role
      2. rbac-custom-roles.csv      -- Custom role definitions (non-built-in only)

    Requires Az.Accounts, Az.Resources (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID). Optional.

.EXAMPLE
    .\Get-DstAzureRBAC.ps1

.EXAMPLE
    .\Get-DstAzureRBAC.ps1 -TenantId ""

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.Resources
      - Reader role on each subscription (sufficient for role assignment enumeration)
#>

[CmdletBinding()]
param(
    [string] $TenantId = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# -- Helpers ------------------------------------------------------------------

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

function Get-ScopeLevel ([string]$scope) {
    # Returns: Subscription | ResourceGroup | Resource
    # /subscriptions/<id>
    # /subscriptions/<id>/resourceGroups/<rg>
    # /subscriptions/<id>/resourceGroups/<rg>/providers/...
    $parts = $scope.TrimStart('/') -split '/'
    if ($parts.Count -le 2)  { return 'Subscription' }
    if ($parts.Count -le 4)  { return 'ResourceGroup' }
    return 'Resource'
}

function Get-ScopeRG ([string]$scope) {
    $parts = $scope.TrimStart('/') -split '/'
    $rgIdx = [Array]::IndexOf($parts, 'resourceGroups')
    if ($rgIdx -ge 0 -and ($rgIdx + 1) -lt $parts.Count) {
        return $parts[$rgIdx + 1]
    }
    return ''
}

# -- Step 1: Prerequisites ----------------------------------------------------

Write-Step "Checking prerequisites"

$requiredMods = @('Az.Accounts', 'Az.Resources')
$missing = $requiredMods | Where-Object { -not (Get-Module $_ -ListAvailable) }

if ($missing) {
    Write-Info "Missing modules: $($missing -join ', ')"
    Write-Info "Installing Az module (includes all required submodules)..."
    Install-Module Az -Scope CurrentUser -Force -AllowClobber
}

foreach ($mod in $requiredMods) {
    Import-Module $mod -ErrorAction Stop
    Write-Info "$mod : OK"
}

# -- Step 2: Output folder ----------------------------------------------------

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# Accumulators
$allAssignments  = [System.Collections.Generic.List[PSCustomObject]]::new()
$allCustomRoles  = [System.Collections.Generic.List[PSCustomObject]]::new()
$seenCustomRoles = [System.Collections.Generic.HashSet[string]]::new()

# -- Step 3: Connect to Azure -------------------------------------------------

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

# -- Step 4: Get all subscriptions --------------------------------------------

Write-Step "Reading subscriptions"

$subs = @(Get-AzSubscription -TenantId $context.Tenant.Id -ErrorAction SilentlyContinue |
    Where-Object { $_.State -eq 'Enabled' } |
    Sort-Object Name)

if ($subs.Count -eq 0) {
    throw "No enabled subscriptions returned. Check that the account has Reader access."
}

Write-Info "Subscriptions found: $($subs.Count)"
$subs | ForEach-Object { Write-Info "  - $($_.Name) ($($_.Id))" }

# -- Step 5: Loop each subscription -------------------------------------------

foreach ($sub in $subs) {
    $subName = $sub.Name
    $subId   = $sub.Id

    Write-Step "Subscription: $subName"
    Set-AzContext -SubscriptionId $subId -TenantId $context.Tenant.Id | Out-Null

    # ---- 5.1 Role Assignments -----------------------------------------------

    Write-Info "Reading role assignments..."
    try {
        $assignments = @(Get-AzRoleAssignment -IncludeClassicAdministrators:$false `
            -ErrorAction SilentlyContinue)
        Write-Info "  Assignments found: $($assignments.Count)"

        foreach ($ra in $assignments) {
            $scope      = ''
            $signInName = ''
            $displayName = ''
            $objectType  = ''
            $objectId    = ''
            $roleName    = ''
            $roleId      = ''

            $scopeProp = $ra.PSObject.Properties['Scope']
            if ($scopeProp) { $scope = $scopeProp.Value }

            $sinProp = $ra.PSObject.Properties['SignInName']
            if ($sinProp) { $signInName = $sinProp.Value }

            $dnProp = $ra.PSObject.Properties['DisplayName']
            if ($dnProp) { $displayName = $dnProp.Value }

            $otProp = $ra.PSObject.Properties['ObjectType']
            if ($otProp) { $objectType = $otProp.Value }

            $oiProp = $ra.PSObject.Properties['ObjectId']
            if ($oiProp) { $objectId = $oiProp.Value }

            $rnProp = $ra.PSObject.Properties['RoleDefinitionName']
            if ($rnProp) { $roleName = $rnProp.Value }

            $riProp = $ra.PSObject.Properties['RoleDefinitionId']
            if ($riProp) { $roleId = ($riProp.Value -split '/')[-1] }

            $scopeLevel = Get-ScopeLevel $scope
            $scopeRG    = Get-ScopeRG    $scope

            $allAssignments.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ScopeLevel        = $scopeLevel
                ScopeRG           = $scopeRG
                Scope             = $scope
                RoleName          = $roleName
                RoleDefinitionId  = $roleId
                ObjectType        = $objectType
                DisplayName       = $displayName
                SignInName        = $signInName
                ObjectId          = $objectId
            })
        }
    } catch {
        Write-Warn "  Could not read role assignments in $subName : $($_.Exception.Message)"
    }

    # ---- 5.2 Custom Role Definitions ----------------------------------------

    Write-Info "Reading custom role definitions..."
    try {
        $customRoles = @(Get-AzRoleDefinition -Custom -ErrorAction SilentlyContinue)
        Write-Info "  Custom roles found: $($customRoles.Count)"

        foreach ($role in $customRoles) {
            # De-duplicate -- custom roles may appear in each subscription they are assignable in
            if (-not $seenCustomRoles.Add($role.Id)) { continue }

            $actions     = ($role.Actions    -join ';')
            $notActions  = ($role.NotActions -join ';')
            $dataActions = ''
            $daProp = $role.PSObject.Properties['DataActions']
            if ($daProp -and $daProp.Value) { $dataActions = (@($daProp.Value)) -join ';' }

            $assignableScopes = ($role.AssignableScopes -join ';')

            $allCustomRoles.Add([PSCustomObject]@{
                RoleId            = $role.Id
                RoleName          = $role.Name
                Description       = $role.Description
                Actions           = $actions
                NotActions        = $notActions
                DataActions       = $dataActions
                AssignableScopes  = $assignableScopes
            })
        }
    } catch {
        Write-Warn "  Could not read custom role definitions in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allAssignments; File = 'rbac-role-assignments.csv' }
    @{ Data = $allCustomRoles; File = 'rbac-custom-roles.csv' }
)

$outputFiles = @()

foreach ($exp in $exports) {
    $path = Join-Path $outputDir $exp.File
    if ($exp.Data.Count -gt 0) {
        $exp.Data | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
        Write-Info "Saved: $($exp.File) ($($exp.Data.Count) rows)"
        $outputFiles += [PSCustomObject]@{ File = $exp.File; Rows = $exp.Data.Count }
    } else {
        Write-Info "Skipped (0 rows): $($exp.File)"
        $outputFiles += [PSCustomObject]@{ File = $exp.File; Rows = 0 }
    }
}

# -- Disconnect ---------------------------------------------------------------

try { Disconnect-AzAccount | Out-Null } catch { <# ignore cleanup errors #> }

# -- Summary ------------------------------------------------------------------

# Pivot the assignments for a quick summary
$ownerCount       = (@($allAssignments | Where-Object { $_.RoleName -eq 'Owner' })).Count
$contributorCount = (@($allAssignments | Where-Object { $_.RoleName -eq 'Contributor' })).Count
$userCount        = (@($allAssignments | Where-Object { $_.ObjectType -eq 'User' } |
                        Select-Object -ExpandProperty ObjectId -Unique)).Count
$groupCount       = (@($allAssignments | Where-Object { $_.ObjectType -eq 'Group' } |
                        Select-Object -ExpandProperty ObjectId -Unique)).Count
$spCount          = (@($allAssignments | Where-Object { $_.ObjectType -eq 'ServicePrincipal' } |
                        Select-Object -ExpandProperty ObjectId -Unique)).Count

$fileList = ($outputFiles | ForEach-Object {
    "  {0,-45} {1,5} rows" -f $_.File, $_.Rows
}) -join "`n"

Write-Host @"

==============================================================
  Get-DstAzureRBAC complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  Total assignments  : $($allAssignments.Count)
    Owner            : $ownerCount
    Contributor      : $contributorCount
  Unique users       : $userCount
  Unique groups      : $groupCount
  Unique svc princ.  : $spCount
  Custom roles       : $($allCustomRoles.Count)

  File                                          Rows
  ---------------------------------------------  ----
$fileList
==============================================================
"@

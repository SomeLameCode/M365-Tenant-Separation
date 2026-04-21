#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of all storage accounts, file shares, and blob containers
    across all [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    For each subscription it collects storage account configuration, file shares
    (via ARM -- no storage key required), and blob containers (via OAuth context).
    Exports one CSV per resource type to a timestamped output folder. Every CSV
    includes a SubscriptionName column.

    Resource types collected:
      1.  storage-accounts.csv    -- Account inventory (kind, SKU, network rules,
                                     identity auth, TLS, public access)
      2.  storage-file-shares.csv -- File shares (quota, protocol, access tier,
                                     soft delete) -- ARM-based, no keys needed
      3.  storage-containers.csv  -- Blob containers (public access, lease state)
                                     -- uses OAuth context, falls back silently

    Requires Az.Accounts, Az.Storage (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID) of the [Client] tenant. Optional -- if omitted, Azure
    will sign you in to your default tenant.

.EXAMPLE
    .\Get-DstAzureStorage.ps1

.EXAMPLE
    .\Get-DstAzureStorage.ps1 -TenantId ""

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.Storage (script will offer to install if missing)
      - Reader role on each subscription
      - Storage Blob Data Reader (or higher) for blob container enumeration
        If this role is absent, containers are skipped with a warning and
        accounts + shares are still collected.

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
    Sign in as: admin2@[destination-tenant].onmicrosoft.com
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

# -- Step 1: Prerequisites ----------------------------------------------------

Write-Step "Checking prerequisites"

$requiredMods = @('Az.Accounts', 'Az.Storage')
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
$allAccounts    = [System.Collections.Generic.List[PSCustomObject]]::new()
$allShares      = [System.Collections.Generic.List[PSCustomObject]]::new()
$allContainers  = [System.Collections.Generic.List[PSCustomObject]]::new()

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

    # ---- 5.1 Storage Accounts -----------------------------------------------

    Write-Info "Reading storage accounts..."
    try {
        $storageAccounts = @(Get-AzStorageAccount -ErrorAction SilentlyContinue)

        if ($storageAccounts.Count -gt 0) {
            Write-Info "  Storage accounts found: $($storageAccounts.Count)"

            foreach ($sa in $storageAccounts) {

                # Network rules
                $netDefaultAction = ''
                $netBypass        = ''
                $netVnetRules     = ''
                $netIpRules       = ''
                if ($sa.NetworkRuleSet) {
                    $netDefaultAction = $sa.NetworkRuleSet.DefaultAction
                    $netBypass        = ($sa.NetworkRuleSet.Bypass -join ';')
                    $netVnetRules     = ($sa.NetworkRuleSet.VirtualNetworkRules |
                                            ForEach-Object { ($_.VirtualNetworkResourceId -split '/')[-1] }) -join ';'
                    $netIpRules       = ($sa.NetworkRuleSet.IpRules |
                                            ForEach-Object { $_.IPAddressOrRange }) -join ';'
                }

                # Identity-based auth (Entra Kerberos / AADDS / on-prem AD)
                $identityAuth  = ''
                $identityDomain = ''
                if ($sa.AzureFilesIdentityBasedAuth) {
                    $identityAuth   = $sa.AzureFilesIdentityBasedAuth.DirectoryServiceOptions
                    $adProps = $sa.AzureFilesIdentityBasedAuth.PSObject.Properties['ActiveDirectoryProperties']
                    if ($adProps -and $adProps.Value) {
                        $identityDomain = $adProps.Value.DomainName
                    }
                }

                # Routing preference
                $routeChoice = ''
                if ($sa.RoutingPreference) { $routeChoice = $sa.RoutingPreference.RoutingChoice }

                $allAccounts.Add([PSCustomObject]@{
                    SubscriptionName       = $subName
                    SubscriptionId         = $subId
                    ResourceGroupName      = $sa.ResourceGroupName
                    Name                   = $sa.StorageAccountName
                    Location               = $sa.PrimaryLocation
                    Kind                   = $sa.Kind
                    SkuName                = $sa.Sku.Name
                    AccessTier             = $sa.AccessTier
                    EnableHttpsOnly        = $sa.EnableHttpsTrafficOnly
                    MinimumTlsVersion      = $sa.MinimumTlsVersion
                    AllowBlobPublicAccess  = $sa.AllowBlobPublicAccess
                    AllowSharedKeyAccess   = $sa.AllowSharedKeyAccess
                    LargeFileSharesState   = $sa.LargeFileSharesState
                    IdentityAuth           = $identityAuth
                    IdentityDomain         = $identityDomain
                    NetworkDefaultAction   = $netDefaultAction
                    NetworkBypass          = $netBypass
                    NetworkVNetRules       = $netVnetRules
                    NetworkIpRules         = $netIpRules
                    PrimaryEndpointBlob    = $sa.PrimaryEndpoints.Blob
                    PrimaryEndpointFile    = $sa.PrimaryEndpoints.File
                    ProvisioningState      = $sa.ProvisioningState
                    CreationTime           = $sa.CreationTime
                })

                # ---- 5.2 File Shares (ARM -- no storage key needed) ----------

                try {
                    $shares = @(Get-AzRmStorageShare -StorageAccount $sa -ErrorAction SilentlyContinue)
                    if ($shares.Count -gt 0) {
                        Write-Info "    File shares in $($sa.StorageAccountName): $($shares.Count)"
                        foreach ($share in $shares) {
                            $sdEnabled = ''
                            $sdDays    = ''
                            $sdProp = $share.PSObject.Properties['DeletedTime']  # check if soft-deleted
                            $protProp = $share.PSObject.Properties['EnabledProtocols']
                            $protocol = if ($protProp -and $protProp.Value) { $protProp.Value } else { 'SMB' }

                            # Soft delete via share properties
                            $snapCount = 0
                            $snapProp  = $share.PSObject.Properties['SnapshotCount']
                            if ($snapProp -and $snapProp.Value) { $snapCount = $snapProp.Value }

                            $lastMod = ''
                            $lmProp  = $share.PSObject.Properties['LastModified']
                            if ($lmProp -and $lmProp.Value) { $lastMod = $lmProp.Value }

                            # -GetShareUsage requires -Name; fetch per-share
                            $usedGiB = ''
                            try {
                                $detail    = Get-AzRmStorageShare -StorageAccount $sa `
                                                 -Name $share.Name -GetShareUsage -ErrorAction Stop
                                $usageProp = $detail.PSObject.Properties['ShareUsageBytes']
                                if ($usageProp -and $null -ne $usageProp.Value) {
                                    $usedGiB = [math]::Round($usageProp.Value / 1GB, 2)
                                }
                            } catch {
                                # usage not available - leave empty
                            }

                            $allShares.Add([PSCustomObject]@{
                                SubscriptionName        = $subName
                                SubscriptionId          = $subId
                                StorageAccountRG        = $sa.ResourceGroupName
                                StorageAccountName      = $sa.StorageAccountName
                                ShareName               = $share.Name
                                QuotaGiB                = $share.QuotaGiB
                                UsedGiB                 = $usedGiB
                                Protocol                = $protocol
                                AccessTier              = $share.AccessTier
                                SnapshotCount           = $snapCount
                                LastModified            = $lastMod
                            })
                        }
                    }
                } catch {
                    Write-Warn "    Could not read file shares for $($sa.StorageAccountName): $($_.Exception.Message)"
                }

                # ---- 5.3 Blob Containers (OAuth data plane) ------------------

                try {
                    # Use OAuth (connected account) context -- no storage key needed
                    # Requires Storage Blob Data Reader or higher
                    $ctx = New-AzStorageContext -StorageAccountName $sa.StorageAccountName `
                               -UseConnectedAccount -ErrorAction SilentlyContinue

                    if ($ctx) {
                        $containers = @(Get-AzStorageContainer -Context $ctx -ErrorAction SilentlyContinue)
                        if ($containers.Count -gt 0) {
                            Write-Info "    Blob containers in $($sa.StorageAccountName): $($containers.Count)"
                            foreach ($c in $containers) {
                                $pubAccess = ''
                                $pubProp   = $c.PSObject.Properties['PublicAccess']
                                if ($pubProp -and $pubProp.Value) { $pubAccess = $pubProp.Value }

                                $allContainers.Add([PSCustomObject]@{
                                    SubscriptionName   = $subName
                                    SubscriptionId     = $subId
                                    StorageAccountRG   = $sa.ResourceGroupName
                                    StorageAccountName = $sa.StorageAccountName
                                    ContainerName      = $c.Name
                                    PublicAccess       = $pubAccess
                                    LastModified       = $c.LastModified
                                    LeaseStatus        = $c.BlobContainerProperties.LeaseStatus
                                    HasImmutabilityPolicy = $c.BlobContainerProperties.HasImmutabilityPolicy
                                })
                            }
                        } else {
                            Write-Info "    No blob containers in $($sa.StorageAccountName)"
                        }
                    }
                } catch {
                    Write-Warn "    Could not read blob containers for $($sa.StorageAccountName) (need Storage Blob Data Reader role): $($_.Exception.Message)"
                }
            }
        } else {
            Write-Info "  No storage accounts found in $subName"
        }
    } catch {
        Write-Warn "  Could not read storage accounts in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allAccounts;   File = 'storage-accounts.csv' }
    @{ Data = $allShares;     File = 'storage-file-shares.csv' }
    @{ Data = $allContainers; File = 'storage-containers.csv' }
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

$fileList = ($outputFiles | ForEach-Object {
    "  {0,-45} {1,5} rows" -f $_.File, $_.Rows
}) -join "`n"

Write-Host @"

==============================================================
  Get-DstAzureStorage complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  Storage accounts : $($allAccounts.Count)
  File shares      : $($allShares.Count)
  Blob containers  : $($allContainers.Count)

  File                                          Rows
  ---------------------------------------------  ----
$fileList

  NOTE: Blob container enumeration requires Storage Blob Data
  Reader (or higher) on the storage account. If containers show
  0 rows, check that the signed-in account has this role.
  File shares use ARM and only require Reader -- always works.
==============================================================
"@

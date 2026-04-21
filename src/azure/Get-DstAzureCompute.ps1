#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of all virtual machines and managed disks across all [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    For each subscription it collects VM configuration, power state, disk layout,
    NIC/IP details, extensions, availability sets, and standalone managed disks.
    Exports one CSV per resource type to a timestamped output folder. Every CSV
    includes a SubscriptionName column.

    Resource types collected:
      1.  compute-vms.csv              -- VM inventory (size, power state, OS, NIC count)
      2.  compute-nics.csv            -- NIC details per VM (private IP, public IP, subnet)
      3.  compute-disks.csv           -- Disk layout per VM (OS disk + data disks)
      4.  compute-extensions.csv      -- VM extensions (agents, monitoring, etc.)
      5.  compute-managed-disks.csv   -- All managed disks in subscription (incl. unattached)
      6.  compute-availability-sets.csv -- Availability sets and their member VMs

    Requires Az.Accounts, Az.Compute, Az.Network (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID) of the [Client] tenant. Optional -- if omitted, Azure will
    sign you in to your default tenant. Supply it to ensure you land in the correct tenant
    when the signed-in account has access to multiple tenancies.

.EXAMPLE
    # Sign in to default tenant
    .\Get-DstAzureCompute.ps1

.EXAMPLE
    # Sign in scoped to a specific tenant
    .\Get-DstAzureCompute.ps1 -TenantId "[destination-tenant-id]"

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.Compute, Az.Network (script will offer to install if missing)
      - Reader role on each subscription

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
    Sign in as: admin2@[destination-tenant].onmicrosoft.com

    NIC IP lookup makes one Graph/ARM call per NIC -- expect 1-2 seconds per VM.
    For ~10 VMs this adds roughly 10-20 seconds to the total run time.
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

$requiredMods = @('Az.Accounts', 'Az.Compute', 'Az.Network')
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
$allVms            = [System.Collections.Generic.List[PSCustomObject]]::new()
$allNics           = [System.Collections.Generic.List[PSCustomObject]]::new()
$allVmDisks        = [System.Collections.Generic.List[PSCustomObject]]::new()
$allExtensions     = [System.Collections.Generic.List[PSCustomObject]]::new()
$allManagedDisks   = [System.Collections.Generic.List[PSCustomObject]]::new()
$allAvailSets      = [System.Collections.Generic.List[PSCustomObject]]::new()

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

    # ---- 5.1 Virtual Machines (two-pass: config + per-VM instance view) -----
    # Get-AzVM -Status subscription-wide does not reliably populate .Statuses
    # under StrictMode. Fetch config for all VMs first, then get instance view
    # (power state) individually per VM with -Name -ResourceGroupName -Status.

    Write-Info "Reading virtual machines..."
    try {
        $vms = @(Get-AzVM -ErrorAction SilentlyContinue)

        if ($vms.Count -gt 0) {
            Write-Info "  VMs found: $($vms.Count)"

            foreach ($vm in $vms) {

                # Power state -- individual instance view call per VM
                $powerState = ''
                try {
                    $vmStatus = Get-AzVM -Name $vm.Name -ResourceGroupName $vm.ResourceGroupName -Status -ErrorAction SilentlyContinue
                    if ($vmStatus) {
                        $statusProp = $vmStatus.PSObject.Properties['Statuses']
                        if ($statusProp -and $statusProp.Value) {
                            $psStatus = @($statusProp.Value) | Where-Object { $_.Code -like 'PowerState/*' } | Select-Object -First 1
                            if ($psStatus) { $powerState = $psStatus.DisplayStatus }
                        }
                    }
                } catch {
                    $powerState = 'Unknown'
                }

                # OS disk
                $osDiskName = ''
                $osDiskSizeGB = 0
                if ($vm.StorageProfile -and $vm.StorageProfile.OsDisk) {
                    $osDiskName   = $vm.StorageProfile.OsDisk.Name
                    $osDiskSizeGB = $vm.StorageProfile.OsDisk.DiskSizeGB
                }

                # Data disks count
                $dataDiskCount = 0
                if ($vm.StorageProfile -and $vm.StorageProfile.DataDisks) {
                    $dataDiskCount = @($vm.StorageProfile.DataDisks).Count
                }

                # NIC count
                $nicCount = 0
                if ($vm.NetworkProfile -and $vm.NetworkProfile.NetworkInterfaces) {
                    $nicCount = @($vm.NetworkProfile.NetworkInterfaces).Count
                }

                # Availability set
                $availSetName = ''
                if ($vm.AvailabilitySetReference) {
                    $availSetName = ($vm.AvailabilitySetReference.Id -split '/')[-1]
                }

                # Zones
                $zones = ''
                if ($vm.Zones) { $zones = ($vm.Zones -join ';') }

                # OS type
                $osType = ''
                if ($vm.StorageProfile -and $vm.StorageProfile.OsDisk) {
                    $osType = $vm.StorageProfile.OsDisk.OsType
                }

                $allVms.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $vm.ResourceGroupName
                    Name                = $vm.Name
                    Location            = $vm.Location
                    VmSize              = $vm.HardwareProfile.VmSize
                    PowerState          = $powerState
                    OsType              = $osType
                    OsDiskName          = $osDiskName
                    OsDiskSizeGB        = $osDiskSizeGB
                    DataDiskCount       = $dataDiskCount
                    NicCount            = $nicCount
                    AvailabilitySetName = $availSetName
                    Zones               = $zones
                    ProvisioningState   = $vm.ProvisioningState
                    LicenseType         = $vm.LicenseType
                })

                # ---- 5.2 NICs (per VM) ---------------------------------------

                if ($vm.NetworkProfile -and $vm.NetworkProfile.NetworkInterfaces) {
                    foreach ($nicRef in @($vm.NetworkProfile.NetworkInterfaces)) {
                        try {
                            $nic = Get-AzNetworkInterface -ResourceId $nicRef.Id -ErrorAction SilentlyContinue
                            if ($nic) {
                                foreach ($ipConfig in @($nic.IpConfigurations)) {
                                    $privateIp = $ipConfig.PrivateIpAddress
                                    $subnetName = ''
                                    $vnetName   = ''
                                    if ($ipConfig.Subnet) {
                                        $subnetParts = $ipConfig.Subnet.Id -split '/'
                                        $subnetName  = $subnetParts[-1]
                                        # VNet name is two segments before 'subnets'
                                        $subnetIdx   = [array]::IndexOf($subnetParts, 'subnets')
                                        if ($subnetIdx -gt 0) { $vnetName = $subnetParts[$subnetIdx - 1] }
                                    }
                                    $publicIp = ''
                                    if ($ipConfig.PublicIpAddress) {
                                        $pip = Get-AzPublicIpAddress -ResourceId $ipConfig.PublicIpAddress.Id -ErrorAction SilentlyContinue
                                        if ($pip) { $publicIp = $pip.IpAddress }
                                    }
                                    $nsgName = ''
                                    if ($nic.NetworkSecurityGroup) {
                                        $nsgName = ($nic.NetworkSecurityGroup.Id -split '/')[-1]
                                    }

                                    $allNics.Add([PSCustomObject]@{
                                        SubscriptionName  = $subName
                                        SubscriptionId    = $subId
                                        ResourceGroupName = $vm.ResourceGroupName
                                        VmName            = $vm.Name
                                        NicName           = $nic.Name
                                        IpConfigName      = $ipConfig.Name
                                        PrivateIpAddress  = $privateIp
                                        PrivateIpAllocation = $ipConfig.PrivateIpAllocationMethod
                                        PublicIpAddress   = $publicIp
                                        VNetName          = $vnetName
                                        SubnetName        = $subnetName
                                        NsgName           = $nsgName
                                        Primary           = $nic.Primary
                                    })
                                }
                            }
                        } catch {
                            Write-Warn "    Could not read NIC for $($vm.Name): $($_.Exception.Message)"
                        }
                    }
                }

                # ---- 5.3 Disks (per VM) --------------------------------------

                # OS disk
                if ($vm.StorageProfile -and $vm.StorageProfile.OsDisk) {
                    $od = $vm.StorageProfile.OsDisk
                    $skuName = ''
                    if ($od.ManagedDisk -and $od.ManagedDisk.StorageAccountType) {
                        $skuName = $od.ManagedDisk.StorageAccountType
                    }
                    $allVmDisks.Add([PSCustomObject]@{
                        SubscriptionName    = $subName
                        SubscriptionId      = $subId
                        ResourceGroupName   = $vm.ResourceGroupName
                        VmName              = $vm.Name
                        DiskName            = $od.Name
                        DiskType            = 'OS'
                        Lun                 = ''
                        SizeGB              = $od.DiskSizeGB
                        StorageAccountType  = $skuName
                        Caching             = $od.Caching
                        WriteAccelerator    = $od.WriteAcceleratorEnabled
                        OsType              = $osType
                    })
                }

                # Data disks
                if ($vm.StorageProfile -and $vm.StorageProfile.DataDisks) {
                    foreach ($dd in @($vm.StorageProfile.DataDisks)) {
                        $skuName = ''
                        if ($dd.ManagedDisk -and $dd.ManagedDisk.StorageAccountType) {
                            $skuName = $dd.ManagedDisk.StorageAccountType
                        }
                        $allVmDisks.Add([PSCustomObject]@{
                            SubscriptionName    = $subName
                            SubscriptionId      = $subId
                            ResourceGroupName   = $vm.ResourceGroupName
                            VmName              = $vm.Name
                            DiskName            = $dd.Name
                            DiskType            = 'Data'
                            Lun                 = $dd.Lun
                            SizeGB              = $dd.DiskSizeGB
                            StorageAccountType  = $skuName
                            Caching             = $dd.Caching
                            WriteAccelerator    = $dd.WriteAcceleratorEnabled
                            OsType              = ''
                        })
                    }
                }

                # ---- 5.4 Extensions (per VM) ---------------------------------

                if ($vm.Extensions) {
                    foreach ($ext in @($vm.Extensions)) {
                        $allExtensions.Add([PSCustomObject]@{
                            SubscriptionName     = $subName
                            SubscriptionId       = $subId
                            ResourceGroupName    = $vm.ResourceGroupName
                            VmName               = $vm.Name
                            ExtensionName        = $ext.Name
                            Publisher            = $ext.Publisher
                            ExtensionType        = $ext.VirtualMachineExtensionType
                            TypeHandlerVersion   = $ext.TypeHandlerVersion
                            ProvisioningState    = $ext.ProvisioningState
                            AutoUpgradeMinor     = $ext.AutoUpgradeMinorVersion
                        })
                    }
                }
            }
        } else {
            Write-Info "  No VMs found in $subName"
        }
    } catch {
        Write-Warn "  Could not read VMs in $subName : $($_.Exception.Message)"
    }

    # ---- 5.5 Standalone managed disks (all, incl. unattached) ---------------

    Write-Info "Reading managed disks..."
    try {
        $disks = @(Get-AzDisk -ErrorAction SilentlyContinue)
        if ($disks.Count -gt 0) {
            Write-Info "  Managed disks found: $($disks.Count)"
            foreach ($disk in $disks) {
                $attachedVmId = ''
                if ($disk.ManagedBy) { $attachedVmId = ($disk.ManagedBy -split '/')[-1] }

                $allManagedDisks.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $disk.ResourceGroupName
                    Name                = $disk.Name
                    Location            = $disk.Location
                    DiskSizeGB          = $disk.DiskSizeGB
                    SkuName             = $disk.Sku.Name
                    DiskState           = $disk.DiskState
                    OsType              = $disk.OsType
                    AttachedVmName      = $attachedVmId
                    HyperVGeneration    = $disk.HyperVGeneration
                    TimeCreated         = $disk.TimeCreated
                })
            }
        } else {
            Write-Info "  No managed disks found in $subName"
        }
    } catch {
        Write-Warn "  Could not read managed disks in $subName : $($_.Exception.Message)"
    }

    # ---- 5.6 Availability Sets -----------------------------------------------

    Write-Info "Reading availability sets..."
    try {
        $availSets = @(Get-AzAvailabilitySet -ErrorAction SilentlyContinue)
        if ($availSets.Count -gt 0) {
            Write-Info "  Availability sets found: $($availSets.Count)"
            foreach ($as in $availSets) {
                $vmNames = ($as.VirtualMachinesReferences | ForEach-Object { ($_.Id -split '/')[-1] }) -join ';'
                $allAvailSets.Add([PSCustomObject]@{
                    SubscriptionName          = $subName
                    SubscriptionId            = $subId
                    ResourceGroupName         = $as.ResourceGroupName
                    Name                      = $as.Name
                    Location                  = $as.Location
                    PlatformFaultDomainCount  = $as.PlatformFaultDomainCount
                    PlatformUpdateDomainCount = $as.PlatformUpdateDomainCount
                    VmCount                   = @($as.VirtualMachinesReferences).Count
                    VmNames                   = $vmNames
                })
            }
        } else {
            Write-Info "  No availability sets found in $subName"
        }
    } catch {
        Write-Warn "  Could not read availability sets in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allVms;          File = 'compute-vms.csv' }
    @{ Data = $allNics;         File = 'compute-nics.csv' }
    @{ Data = $allVmDisks;      File = 'compute-disks.csv' }
    @{ Data = $allExtensions;   File = 'compute-extensions.csv' }
    @{ Data = $allManagedDisks; File = 'compute-managed-disks.csv' }
    @{ Data = $allAvailSets;    File = 'compute-availability-sets.csv' }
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

$totalVms   = $allVms.Count
$runningVms = @($allVms | Where-Object { $_.PowerState -eq 'VM running' }).Count
$stoppedVms = @($allVms | Where-Object { $_.PowerState -eq 'VM deallocated' }).Count

Write-Host @"

==============================================================
  Get-DstAzureCompute complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  VMs total     : $totalVms
  VM running    : $runningVms
  VM deallocated: $stoppedVms

  File                                          Rows
  ---------------------------------------------  ----
$fileList

  NOTE: If VMs show 0 rows for a subscription, the signed-in
  account may lack Reader access or no VMs are deployed there.
  NIC lookup makes one ARM call per NIC -- normal to be slow
  if many VMs are present.
==============================================================
"@

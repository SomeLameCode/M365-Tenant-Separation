#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of Recovery Services Vaults, backup policies, protected items,
    and recent jobs across all [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    For each subscription it collects Recovery Services Vault configuration, backup
    protection policies, protected VM items, protected Azure Files items, and the last
    7 days of backup jobs. Exports one CSV per resource type to a timestamped folder.

    Resource types collected:
      1. backup-vaults.csv                -- Vault inventory (SKU, soft delete, immutability)
      2. backup-policies.csv             -- Protection policies (schedule, retention counts)
      3. backup-protected-vms.csv        -- VM backup items (policy, state, last backup)
      4. backup-protected-fileshares.csv -- Azure Files backup items
      5. backup-recent-jobs.csv          -- Jobs from the last 7 days per vault

    Requires Az.Accounts, Az.RecoveryServices (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID). Optional -- if omitted, Azure uses your default tenant.

.EXAMPLE
    .\Get-DstAzureBackup.ps1

.EXAMPLE
    .\Get-DstAzureBackup.ps1 -TenantId "[destination-tenant-id]"

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.RecoveryServices (script will offer to install if missing)
      - Reader role on each subscription
      - Backup Reader (or higher) on each vault for protected items and job history
        If this role is absent, vault is listed but items/jobs will show 0 rows.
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

$requiredMods = @('Az.Accounts', 'Az.RecoveryServices')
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
$allVaults     = [System.Collections.Generic.List[PSCustomObject]]::new()
$allPolicies   = [System.Collections.Generic.List[PSCustomObject]]::new()
$allVmItems    = [System.Collections.Generic.List[PSCustomObject]]::new()
$allFileItems  = [System.Collections.Generic.List[PSCustomObject]]::new()
$allJobs       = [System.Collections.Generic.List[PSCustomObject]]::new()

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

$jobWindow = (Get-Date).AddDays(-7)

foreach ($sub in $subs) {
    $subName = $sub.Name
    $subId   = $sub.Id

    Write-Step "Subscription: $subName"
    Set-AzContext -SubscriptionId $subId -TenantId $context.Tenant.Id | Out-Null

    # ---- 5.1 Recovery Services Vaults ---------------------------------------

    Write-Info "Reading Recovery Services Vaults..."
    try {
        $vaults = @(Get-AzRecoveryServicesVault -ErrorAction SilentlyContinue)

        if ($vaults.Count -eq 0) {
            Write-Info "  No Recovery Services Vaults found in $subName"
            continue
        }

        Write-Info "  Vaults found: $($vaults.Count)"

        foreach ($vault in $vaults) {
            $vaultId = $vault.ID

            Write-Info "  Vault: $($vault.Name) ($($vault.Location))"

            # Vault properties (soft delete, immutability) via dedicated cmdlet
            $softDeleteState   = ''
            $immutabilityState = ''
            try {
                $vaultProps = Get-AzRecoveryServicesVaultProperty -VaultId $vaultId -ErrorAction SilentlyContinue
                if ($vaultProps) {
                    $sdProp  = $vaultProps.PSObject.Properties['SoftDeleteFeatureState']
                    $immProp = $vaultProps.PSObject.Properties['ImmutabilityState']
                    if ($sdProp)  { $softDeleteState   = $sdProp.Value  }
                    if ($immProp) { $immutabilityState = $immProp.Value }
                }
            } catch {
                Write-Warn "    Could not read vault properties for $($vault.Name): $($_.Exception.Message)"
            }

            $skuName = ''
            $skuProp = $vault.PSObject.Properties['Sku']
            if ($skuProp -and $skuProp.Value) { $skuName = $skuProp.Value.Name }

            $allVaults.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ResourceGroupName = $vault.ResourceGroupName
                VaultName         = $vault.Name
                Location          = $vault.Location
                SkuName           = $skuName
                SoftDeleteState   = $softDeleteState
                ImmutabilityState = $immutabilityState
            })

            # ---- 5.2 Backup Policies -----------------------------------------

            Write-Info "    Reading backup policies..."
            try {
                $policies = @(Get-AzRecoveryServicesBackupProtectionPolicy `
                    -VaultId $vaultId -ErrorAction SilentlyContinue)
                Write-Info "    Policies found: $($policies.Count)"

                foreach ($pol in $policies) {
                    $schedFreq     = ''
                    $schedTime     = ''
                    $retDaily      = ''
                    $retWeekly     = ''
                    $retMonthly    = ''
                    $retYearly     = ''
                    $workloadType  = ''

                    $wtProp = $pol.PSObject.Properties['WorkloadType']
                    if ($wtProp) { $workloadType = $wtProp.Value }

                    $schedProp = $pol.PSObject.Properties['SchedulePolicy']
                    if ($schedProp -and $schedProp.Value) {
                        $sched = $schedProp.Value
                        $freqProp = $sched.PSObject.Properties['ScheduleRunFrequency']
                        if ($freqProp) { $schedFreq = $freqProp.Value }
                        $timesProp = $sched.PSObject.Properties['ScheduleRunTimes']
                        if ($timesProp -and $timesProp.Value) {
                            $schedTime = (@($timesProp.Value) |
                                ForEach-Object {
                                    if ($_ -is [datetime]) { $_.ToString('HH:mm') } else { $_.ToString() }
                                }) -join ';'
                        }
                    }

                    $retProp = $pol.PSObject.Properties['RetentionPolicy']
                    if ($retProp -and $retProp.Value) {
                        $ret = $retProp.Value

                        $dProp = $ret.PSObject.Properties['DailySchedule']
                        if ($dProp -and $dProp.Value) {
                            $dcProp = $dProp.Value.PSObject.Properties['DurationCountInDays']
                            if ($dcProp) { $retDaily = $dcProp.Value }
                        }
                        $wProp = $ret.PSObject.Properties['WeeklySchedule']
                        if ($wProp -and $wProp.Value) {
                            $wcProp = $wProp.Value.PSObject.Properties['DurationCountInWeeks']
                            if ($wcProp) { $retWeekly = $wcProp.Value }
                        }
                        $mProp = $ret.PSObject.Properties['MonthlySchedule']
                        if ($mProp -and $mProp.Value) {
                            $mcProp = $mProp.Value.PSObject.Properties['DurationCountInMonths']
                            if ($mcProp) { $retMonthly = $mcProp.Value }
                        }
                        $yProp = $ret.PSObject.Properties['YearlySchedule']
                        if ($yProp -and $yProp.Value) {
                            $ycProp = $yProp.Value.PSObject.Properties['DurationCountInYears']
                            if ($ycProp) { $retYearly = $ycProp.Value }
                        }
                    }

                    $allPolicies.Add([PSCustomObject]@{
                        SubscriptionName       = $subName
                        SubscriptionId         = $subId
                        VaultName              = $vault.Name
                        PolicyName             = $pol.Name
                        WorkloadType           = $workloadType
                        ScheduleFrequency      = $schedFreq
                        ScheduleRunTime        = $schedTime
                        RetentionDailyDays     = $retDaily
                        RetentionWeeklyWeeks   = $retWeekly
                        RetentionMonthlyMonths = $retMonthly
                        RetentionYearlyYears   = $retYearly
                    })
                }
            } catch {
                Write-Warn "    Could not read policies for $($vault.Name): $($_.Exception.Message)"
            }

            # ---- 5.3 Protected VM Items --------------------------------------

            Write-Info "    Reading protected VM backup items..."
            try {
                $vmContainers = @(Get-AzRecoveryServicesBackupContainer `
                    -ContainerType AzureVM -VaultId $vaultId `
                    -ErrorAction SilentlyContinue)

                Write-Info "    VM containers registered: $($vmContainers.Count)"

                foreach ($ctr in $vmContainers) {
                    $items = @(Get-AzRecoveryServicesBackupItem `
                        -Container $ctr -WorkloadType AzureVM -VaultId $vaultId `
                        -ErrorAction SilentlyContinue)

                    foreach ($item in $items) {
                        $lastBackupTime = ''
                        $lbtProp = $item.PSObject.Properties['LastBackupTime']
                        if ($lbtProp -and $lbtProp.Value) { $lastBackupTime = $lbtProp.Value }

                        $policyName = ''
                        $pnProp = $item.PSObject.Properties['ProtectionPolicyName']
                        if ($pnProp) { $policyName = $pnProp.Value }

                        $lastBackupStatus = ''
                        $lbsProp = $item.PSObject.Properties['LastBackupStatus']
                        if ($lbsProp) { $lastBackupStatus = $lbsProp.Value }

                        $healthStatus = ''
                        $hsProp = $item.PSObject.Properties['HealthStatus']
                        if ($hsProp) { $healthStatus = $hsProp.Value }

                        $allVmItems.Add([PSCustomObject]@{
                            SubscriptionName = $subName
                            SubscriptionId   = $subId
                            VaultName        = $vault.Name
                            VMName           = $item.Name
                            ContainerName    = $ctr.FriendlyName
                            PolicyName       = $policyName
                            ProtectionState  = $item.ProtectionState
                            ProtectionStatus = $item.ProtectionStatus
                            LastBackupStatus = $lastBackupStatus
                            LastBackupTime   = $lastBackupTime
                            HealthStatus     = $healthStatus
                        })
                    }
                }
            } catch {
                Write-Warn "    Could not read VM backup items for $($vault.Name): $($_.Exception.Message)"
            }

            # ---- 5.4 Protected Azure Files Items ----------------------------

            Write-Info "    Reading protected Azure Files backup items..."
            try {
                $saContainers = @(Get-AzRecoveryServicesBackupContainer `
                    -ContainerType AzureStorage -VaultId $vaultId `
                    -ErrorAction SilentlyContinue)

                Write-Info "    Storage containers registered: $($saContainers.Count)"

                foreach ($ctr in $saContainers) {
                    $items = @(Get-AzRecoveryServicesBackupItem `
                        -Container $ctr -WorkloadType AzureFiles -VaultId $vaultId `
                        -ErrorAction SilentlyContinue)

                    foreach ($item in $items) {
                        $lastBackupTime = ''
                        $lbtProp = $item.PSObject.Properties['LastBackupTime']
                        if ($lbtProp -and $lbtProp.Value) { $lastBackupTime = $lbtProp.Value }

                        $policyName = ''
                        $pnProp = $item.PSObject.Properties['ProtectionPolicyName']
                        if ($pnProp) { $policyName = $pnProp.Value }

                        $lastBackupStatus = ''
                        $lbsProp = $item.PSObject.Properties['LastBackupStatus']
                        if ($lbsProp) { $lastBackupStatus = $lbsProp.Value }

                        $shareName = ''
                        $snProp = $item.PSObject.Properties['FriendlyName']
                        if ($snProp) { $shareName = $snProp.Value }

                        $allFileItems.Add([PSCustomObject]@{
                            SubscriptionName   = $subName
                            SubscriptionId     = $subId
                            VaultName          = $vault.Name
                            StorageAccountName = $ctr.FriendlyName
                            ShareName          = $shareName
                            PolicyName         = $policyName
                            ProtectionState    = $item.ProtectionState
                            LastBackupStatus   = $lastBackupStatus
                            LastBackupTime     = $lastBackupTime
                        })
                    }
                }
            } catch {
                Write-Warn "    Could not read Azure Files backup items for $($vault.Name): $($_.Exception.Message)"
            }

            # ---- 5.5 Recent Backup Jobs (last 7 days) -----------------------

            Write-Info "    Reading recent backup jobs (last 7 days)..."
            try {
                $jobs = @(Get-AzRecoveryServicesBackupJob -VaultId $vaultId `
                    -From $jobWindow -ErrorAction SilentlyContinue)

                Write-Info "    Jobs found: $($jobs.Count)"

                foreach ($job in $jobs) {
                    $endTime  = ''
                    $duration = ''
                    $etProp  = $job.PSObject.Properties['EndTime']
                    $durProp = $job.PSObject.Properties['Duration']
                    if ($etProp  -and $etProp.Value)  { $endTime  = $etProp.Value  }
                    if ($durProp -and $durProp.Value)  { $duration = $durProp.Value }

                    $allJobs.Add([PSCustomObject]@{
                        SubscriptionName = $subName
                        SubscriptionId   = $subId
                        VaultName        = $vault.Name
                        JobId            = $job.JobId
                        Operation        = $job.Operation
                        Status           = $job.Status
                        WorkloadName     = $job.WorkloadName
                        StartTime        = $job.StartTime
                        EndTime          = $endTime
                        Duration         = $duration
                    })
                }
            } catch {
                Write-Warn "    Could not read backup jobs for $($vault.Name): $($_.Exception.Message)"
            }
        }
    } catch {
        Write-Warn "  Could not read Recovery Services Vaults in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allVaults;    File = 'backup-vaults.csv' }
    @{ Data = $allPolicies;  File = 'backup-policies.csv' }
    @{ Data = $allVmItems;   File = 'backup-protected-vms.csv' }
    @{ Data = $allFileItems; File = 'backup-protected-fileshares.csv' }
    @{ Data = $allJobs;      File = 'backup-recent-jobs.csv' }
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
  Get-DstAzureBackup complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  Recovery Services Vaults : $($allVaults.Count)
  Backup policies          : $($allPolicies.Count)
  Protected VMs            : $($allVmItems.Count)
  Protected file shares    : $($allFileItems.Count)
  Recent jobs (7 days)     : $($allJobs.Count)

  File                                          Rows
  ---------------------------------------------  ----
$fileList

  NOTE: Backup Reader role (or higher) is required on each vault
  to enumerate protected items and job history. If protected items
  or jobs show 0 rows with vaults present, check RBAC on the vault.
  Recovery Services Vaults are skipped with 'continue' if absent
  in a subscription -- only subscriptions with vaults are processed.
==============================================================
"@

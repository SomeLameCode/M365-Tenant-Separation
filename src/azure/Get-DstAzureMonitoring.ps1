#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of monitoring, alerting, and automation resources across all
    [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    Collects Log Analytics workspaces, VM extensions (resolves the blank-extension gap
    from Get-DstAzureCompute.ps1), data collection rules, alert rules (metric + log),
    action groups, and Automation accounts with their runbooks.

    Resource types collected:
      1. monitoring-workspaces.csv         -- Log Analytics workspace inventory
      2. monitoring-vm-extensions.csv      -- Extensions installed per VM (all subs)
      3. monitoring-data-collection-rules.csv -- DCRs (AMA data collection config)
      4. monitoring-alert-rules.csv        -- Metric alerts + scheduled query rules
      5. monitoring-action-groups.csv      -- Action group email/webhook targets
      6. monitoring-automation-accounts.csv -- Automation account inventory
      7. monitoring-automation-runbooks.csv -- Runbooks per automation account

    Requires Az.Accounts, Az.OperationalInsights, Az.Monitor, Az.Compute, Az.Automation
    (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID). Optional.

.EXAMPLE
    .\Get-DstAzureMonitoring.ps1

.EXAMPLE
    .\Get-DstAzureMonitoring.ps1 -TenantId "[destination-tenant-id]"

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.OperationalInsights, Az.Monitor, Az.Compute, Az.Automation
      - Reader role on each subscription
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

$requiredMods = @('Az.Accounts', 'Az.OperationalInsights', 'Az.Monitor', 'Az.Compute', 'Az.Automation')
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
$allWorkspaces   = [System.Collections.Generic.List[PSCustomObject]]::new()
$allExtensions   = [System.Collections.Generic.List[PSCustomObject]]::new()
$allDcrs         = [System.Collections.Generic.List[PSCustomObject]]::new()
$allAlerts       = [System.Collections.Generic.List[PSCustomObject]]::new()
$allActionGroups = [System.Collections.Generic.List[PSCustomObject]]::new()
$allAutomation   = [System.Collections.Generic.List[PSCustomObject]]::new()
$allRunbooks     = [System.Collections.Generic.List[PSCustomObject]]::new()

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

    # ---- 5.1 Log Analytics Workspaces ---------------------------------------

    Write-Info "Reading Log Analytics workspaces..."
    try {
        $workspaces = @(Get-AzOperationalInsightsWorkspace -ErrorAction SilentlyContinue)
        Write-Info "  Workspaces found: $($workspaces.Count)"

        foreach ($ws in $workspaces) {
            $retDays  = ''
            $skuName  = ''
            $wsId     = ''

            $skuProp = $ws.PSObject.Properties['Sku']
            if ($skuProp -and $skuProp.Value) {
                $skuNameProp = $skuProp.Value.PSObject.Properties['Name']
                if ($skuNameProp) { $skuName = $skuNameProp.Value }
            }

            $retProp = $ws.PSObject.Properties['RetentionInDays']
            if ($retProp) { $retDays = $retProp.Value }

            $wsIdProp = $ws.PSObject.Properties['CustomerId']
            if ($wsIdProp) { $wsId = $wsIdProp.Value }

            $allWorkspaces.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ResourceGroupName = $ws.ResourceGroupName
                WorkspaceName     = $ws.Name
                Location          = $ws.Location
                SkuName           = $skuName
                RetentionDays     = $retDays
                WorkspaceId       = $wsId
            })
        }
    } catch {
        Write-Warn "  Could not read Log Analytics workspaces in $subName : $($_.Exception.Message)"
    }

    # ---- 5.2 VM Extensions --------------------------------------------------

    Write-Info "Reading VM extensions..."
    try {
        $vms = @(Get-AzVM -ErrorAction SilentlyContinue)
        Write-Info "  VMs found: $($vms.Count)"

        foreach ($vm in $vms) {
            try {
                $exts = @(Get-AzVMExtension -VMName $vm.Name `
                    -ResourceGroupName $vm.ResourceGroupName `
                    -ErrorAction SilentlyContinue)

                if ($exts.Count -eq 0) {
                    # Record VMs with no extensions so they appear in the CSV
                    $allExtensions.Add([PSCustomObject]@{
                        SubscriptionName  = $subName
                        SubscriptionId    = $subId
                        ResourceGroupName = $vm.ResourceGroupName
                        VMName            = $vm.Name
                        ExtensionName     = '(none)'
                        Publisher         = ''
                        ExtensionType     = ''
                        TypeHandlerVersion = ''
                        ProvisioningState = ''
                        AutoUpgradeMinorVersion = ''
                    })
                } else {
                    foreach ($ext in $exts) {
                        $autoUpgrade = ''
                        $auProp = $ext.PSObject.Properties['AutoUpgradeMinorVersion']
                        if ($auProp) { $autoUpgrade = $auProp.Value }

                        $typeVersion = ''
                        $tvProp = $ext.PSObject.Properties['TypeHandlerVersion']
                        if ($tvProp) { $typeVersion = $tvProp.Value }

                        $allExtensions.Add([PSCustomObject]@{
                            SubscriptionName        = $subName
                            SubscriptionId          = $subId
                            ResourceGroupName       = $vm.ResourceGroupName
                            VMName                  = $vm.Name
                            ExtensionName           = $ext.Name
                            Publisher               = $ext.Publisher
                            ExtensionType           = $ext.ExtensionType
                            TypeHandlerVersion      = $typeVersion
                            ProvisioningState       = $ext.ProvisioningState
                            AutoUpgradeMinorVersion = $autoUpgrade
                        })
                    }
                }
            } catch {
                Write-Warn "    Could not read extensions for $($vm.Name): $($_.Exception.Message)"
            }
        }
    } catch {
        Write-Warn "  Could not read VMs in $subName : $($_.Exception.Message)"
    }

    # ---- 5.3 Data Collection Rules ------------------------------------------

    Write-Info "Reading data collection rules..."
    try {
        $dcrs = @(Get-AzDataCollectionRule -ErrorAction SilentlyContinue)
        Write-Info "  Data collection rules found: $($dcrs.Count)"

        foreach ($dcr in $dcrs) {
            $dataFlows    = ''
            $destinations = ''

            $dfProp = $dcr.PSObject.Properties['DataFlow']
            if ($dfProp -and $dfProp.Value) {
                $dataFlows = (@($dfProp.Value) | ForEach-Object {
                    $streams = ''
                    $sProp = $_.PSObject.Properties['Stream']
                    if ($sProp -and $sProp.Value) { $streams = (@($sProp.Value)) -join ',' }
                    $streams
                }) -join ';'
            }

            $destProp = $dcr.PSObject.Properties['Destination']
            if ($destProp -and $destProp.Value) {
                $laProp = $destProp.Value.PSObject.Properties['LogAnalytic']
                if ($laProp -and $laProp.Value) {
                    $destinations = (@($laProp.Value) | ForEach-Object { $_.Name }) -join ';'
                }
            }

            $allDcrs.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ResourceGroupName = $dcr.ResourceGroupName
                RuleName          = $dcr.Name
                Location          = $dcr.Location
                DataFlowStreams    = $dataFlows
                Destinations      = $destinations
            })
        }
    } catch {
        Write-Warn "  Could not read data collection rules in $subName : $($_.Exception.Message)"
    }

    # ---- 5.4 Alert Rules (metric + scheduled query) -------------------------

    Write-Info "Reading alert rules..."

    # Metric alerts
    try {
        $metricAlerts = @(Get-AzMetricAlertRuleV2 -ErrorAction SilentlyContinue)
        Write-Info "  Metric alert rules found: $($metricAlerts.Count)"

        foreach ($alert in $metricAlerts) {
            $severity   = ''
            $frequency  = ''
            $windowSize = ''
            $criteria   = ''
            $actionGrps = ''
            $enabled    = ''

            $sevProp = $alert.PSObject.Properties['Severity']
            if ($sevProp) { $severity = $sevProp.Value }

            $enProp = $alert.PSObject.Properties['Enabled']
            if ($enProp) { $enabled = $enProp.Value }

            $freqProp = $alert.PSObject.Properties['EvaluationFrequency']
            if ($freqProp) { $frequency = $freqProp.Value }

            $winProp = $alert.PSObject.Properties['WindowSize']
            if ($winProp) { $windowSize = $winProp.Value }

            $critProp = $alert.PSObject.Properties['Criteria']
            if ($critProp -and $critProp.Value) {
                $allOfProp = $critProp.Value.PSObject.Properties['AllOf']
                if ($allOfProp -and $allOfProp.Value) {
                    $criteria = (@($allOfProp.Value) | ForEach-Object {
                        "$($_.MetricName) $($_.Operator) $($_.Threshold)"
                    }) -join ';'
                }
            }

            $agProp = $alert.PSObject.Properties['ActionGroup']
            if ($agProp -and $agProp.Value) {
                $actionGrps = (@($agProp.Value) | ForEach-Object {
                    ($_.ActionGroupId -split '/')[-1]
                }) -join ';'
            }

            # ResourceGroupName is not always a direct property on metric alert objects
            $alertRg = ''
            $alertRgProp = $alert.PSObject.Properties['ResourceGroupName']
            if ($alertRgProp) {
                $alertRg = $alertRgProp.Value
            } else {
                $alertIdProp = $alert.PSObject.Properties['Id']
                if ($alertIdProp -and $alertIdProp.Value) {
                    $parts = $alertIdProp.Value -split '/'
                    $rgIdx = [Array]::IndexOf($parts, 'resourceGroups')
                    if ($rgIdx -ge 0 -and ($rgIdx + 1) -lt $parts.Count) {
                        $alertRg = $parts[$rgIdx + 1]
                    }
                }
            }

            $alertName = ''
            $alertNameProp = $alert.PSObject.Properties['Name']
            if ($alertNameProp) { $alertName = $alertNameProp.Value }

            $allAlerts.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ResourceGroupName = $alertRg
                AlertName         = $alertName
                AlertType         = 'Metric'
                Enabled           = $enabled
                Severity          = $severity
                EvalFrequency     = $frequency
                WindowSize        = $windowSize
                Criteria          = $criteria
                ActionGroups      = $actionGrps
            })
        }
    } catch {
        Write-Warn "  Could not read metric alert rules in $subName : $($_.Exception.Message)"
    }

    # Scheduled query (log) alerts
    try {
        $queryAlerts = @(Get-AzScheduledQueryRule -ErrorAction SilentlyContinue)
        Write-Info "  Scheduled query alert rules found: $($queryAlerts.Count)"

        foreach ($alert in $queryAlerts) {
            $severity   = ''
            $frequency  = ''
            $windowSize = ''
            $criteria   = ''
            $actionGrps = ''
            $enabled    = ''

            $sevProp = $alert.PSObject.Properties['Severity']
            if ($sevProp) { $severity = $sevProp.Value }

            $enProp = $alert.PSObject.Properties['Enabled']
            if ($enProp) { $enabled = $enProp.Value }

            $freqProp = $alert.PSObject.Properties['EvaluationFrequency']
            if ($freqProp) { $frequency = $freqProp.Value }

            $winProp = $alert.PSObject.Properties['WindowSize']
            if ($winProp) { $windowSize = $winProp.Value }

            $critProp = $alert.PSObject.Properties['Criteria']
            if ($critProp -and $critProp.Value) {
                $allOfProp = $critProp.Value.PSObject.Properties['AllOf']
                if ($allOfProp -and $allOfProp.Value) {
                    $criteria = (@($allOfProp.Value) | ForEach-Object {
                        $qProp = $_.PSObject.Properties['Query']
                        if ($qProp) { $qProp.Value.Substring(0, [Math]::Min(80, $qProp.Value.Length)) } else { '' }
                    }) -join ';'
                }
            }

            $agProp = $alert.PSObject.Properties['ActionGroup']
            if ($agProp -and $agProp.Value) {
                $actionGrps = (@($agProp.Value) | ForEach-Object {
                    ($_ -split '/')[-1]
                }) -join ';'
            }

            $allAlerts.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ResourceGroupName = $alert.ResourceGroupName
                AlertName         = $alert.Name
                AlertType         = 'ScheduledQuery'
                Enabled           = $enabled
                Severity          = $severity
                EvalFrequency     = $frequency
                WindowSize        = $windowSize
                Criteria          = $criteria
                ActionGroups      = $actionGrps
            })
        }
    } catch {
        Write-Warn "  Could not read scheduled query alert rules in $subName : $($_.Exception.Message)"
    }

    # ---- 5.5 Action Groups --------------------------------------------------

    Write-Info "Reading action groups..."
    try {
        $actionGroups = @(Get-AzActionGroup -ErrorAction SilentlyContinue)
        Write-Info "  Action groups found: $($actionGroups.Count)"

        foreach ($ag in $actionGroups) {
            $emailReceivers   = ''
            $smsReceivers     = ''
            $webhookReceivers = ''

            $emProp = $ag.PSObject.Properties['EmailReceiver']
            if ($emProp -and $emProp.Value) {
                $emailReceivers = (@($emProp.Value) | ForEach-Object {
                    "$($_.Name):$($_.EmailAddress)"
                }) -join ';'
            }

            $smsProp = $ag.PSObject.Properties['SmsReceiver']
            if ($smsProp -and $smsProp.Value) {
                $smsReceivers = (@($smsProp.Value) | ForEach-Object {
                    "$($_.Name):+$($_.CountryCode)$($_.PhoneNumber)"
                }) -join ';'
            }

            $whProp = $ag.PSObject.Properties['WebhookReceiver']
            if ($whProp -and $whProp.Value) {
                $webhookReceivers = (@($whProp.Value) | ForEach-Object { $_.Name }) -join ';'
            }

            $allActionGroups.Add([PSCustomObject]@{
                SubscriptionName  = $subName
                SubscriptionId    = $subId
                ResourceGroupName = $ag.ResourceGroupName
                ActionGroupName   = $ag.Name
                ShortName         = $ag.GroupShortName
                EmailReceivers    = $emailReceivers
                SmsReceivers      = $smsReceivers
                WebhookReceivers  = $webhookReceivers
            })
        }
    } catch {
        Write-Warn "  Could not read action groups in $subName : $($_.Exception.Message)"
    }

    # ---- 5.6 Automation Accounts --------------------------------------------

    Write-Info "Reading Automation accounts..."
    try {
        $aaAccounts = @(Get-AzAutomationAccount -ErrorAction SilentlyContinue)
        Write-Info "  Automation accounts found: $($aaAccounts.Count)"

        foreach ($aa in $aaAccounts) {
            $state = ''
            $stProp = $aa.PSObject.Properties['State']
            if ($stProp) { $state = $stProp.Value }

            $allAutomation.Add([PSCustomObject]@{
                SubscriptionName      = $subName
                SubscriptionId        = $subId
                ResourceGroupName     = $aa.ResourceGroupName
                AutomationAccountName = $aa.AutomationAccountName
                Location              = $aa.Location
                State                 = $state
            })

            # Runbooks
            try {
                $runbooks = @(Get-AzAutomationRunbook `
                    -AutomationAccountName $aa.AutomationAccountName `
                    -ResourceGroupName $aa.ResourceGroupName `
                    -ErrorAction SilentlyContinue)
                Write-Info "    Runbooks in $($aa.AutomationAccountName): $($runbooks.Count)"

                foreach ($rb in $runbooks) {
                    $rbState = ''
                    $rbsProp = $rb.PSObject.Properties['State']
                    if ($rbsProp) { $rbState = $rbsProp.Value }

                    $logProgress = ''
                    $lpProp = $rb.PSObject.Properties['LogProgress']
                    if ($lpProp) { $logProgress = $lpProp.Value }

                    $allRunbooks.Add([PSCustomObject]@{
                        SubscriptionName      = $subName
                        SubscriptionId        = $subId
                        AutomationAccountName = $aa.AutomationAccountName
                        RunbookName           = $rb.Name
                        RunbookType           = $rb.RunbookType
                        State                 = $rbState
                        LastModified          = $rb.LastModifiedTime
                    })
                }
            } catch {
                Write-Warn "    Could not read runbooks for $($aa.AutomationAccountName): $($_.Exception.Message)"
            }
        }
    } catch {
        Write-Warn "  Could not read Automation accounts in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allWorkspaces;   File = 'monitoring-workspaces.csv' }
    @{ Data = $allExtensions;   File = 'monitoring-vm-extensions.csv' }
    @{ Data = $allDcrs;         File = 'monitoring-data-collection-rules.csv' }
    @{ Data = $allAlerts;       File = 'monitoring-alert-rules.csv' }
    @{ Data = $allActionGroups; File = 'monitoring-action-groups.csv' }
    @{ Data = $allAutomation;   File = 'monitoring-automation-accounts.csv' }
    @{ Data = $allRunbooks;     File = 'monitoring-automation-runbooks.csv' }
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
    "  {0,-50} {1,5} rows" -f $_.File, $_.Rows
}) -join "`n"

Write-Host @"

==============================================================
  Get-DstAzureMonitoring complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  Log Analytics workspaces : $($allWorkspaces.Count)
  VM extensions            : $($allExtensions.Count)
  Data collection rules    : $($allDcrs.Count)
  Alert rules              : $($allAlerts.Count)
  Action groups            : $($allActionGroups.Count)
  Automation accounts      : $($allAutomation.Count)
  Runbooks                 : $($allRunbooks.Count)

  File                                               Rows
  --------------------------------------------------  ----
$fileList
==============================================================
"@

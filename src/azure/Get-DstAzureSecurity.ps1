#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of Defender for Cloud plans, Key Vaults, JIT policies, secure
    scores, and security contacts across all [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    Collects Defender for Cloud pricing plans, security contacts, secure scores, JIT
    VM access policies, Key Vault inventory (names only -- no secret values), and
    Key Vault secret/key/certificate names.

    Resource types collected:
      1. security-defender-plans.csv    -- Defender for Cloud plan per resource type
      2. security-contacts.csv          -- Security contact email/phone per subscription
      3. security-secure-scores.csv     -- Secure score per subscription
      4. security-jit-policies.csv      -- JIT VM access policy port rules
      5. security-keyvaults.csv         -- Key Vault inventory (SKU, access model, soft delete)
      6. security-keyvault-secrets.csv  -- Secret names only (no values)
      7. security-keyvault-keys.csv     -- Key names only
      8. security-keyvault-certs.csv    -- Certificate names only

    Requires Az.Accounts, Az.Security, Az.KeyVault (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID). Optional.

.EXAMPLE
    .\Get-DstAzureSecurity.ps1

.EXAMPLE
    .\Get-DstAzureSecurity.ps1 -TenantId ""

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.Security, Az.KeyVault
      - Reader role on each subscription
      - Security Reader for Defender plans, JIT, and secure scores
      - Key Vault Reader (RBAC) or List access policy for secret/key/cert names
        If Key Vault access is denied, vault inventory is still captured.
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

$requiredMods = @('Az.Accounts', 'Az.Security', 'Az.KeyVault')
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
$allDefenderPlans  = [System.Collections.Generic.List[PSCustomObject]]::new()
$allContacts       = [System.Collections.Generic.List[PSCustomObject]]::new()
$allSecureScores   = [System.Collections.Generic.List[PSCustomObject]]::new()
$allJitPolicies    = [System.Collections.Generic.List[PSCustomObject]]::new()
$allKeyVaults      = [System.Collections.Generic.List[PSCustomObject]]::new()
$allSecrets        = [System.Collections.Generic.List[PSCustomObject]]::new()
$allKeys           = [System.Collections.Generic.List[PSCustomObject]]::new()
$allCerts          = [System.Collections.Generic.List[PSCustomObject]]::new()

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

    # ---- 5.1 Defender for Cloud Plans ---------------------------------------

    Write-Info "Reading Defender for Cloud plans..."
    try {
        $plans = @(Get-AzSecurityPricing -ErrorAction SilentlyContinue)
        Write-Info "  Plans found: $($plans.Count)"

        foreach ($plan in $plans) {
            $subPlan = ''
            $spProp = $plan.PSObject.Properties['SubPlan']
            if ($spProp -and $spProp.Value) { $subPlan = $spProp.Value }

            $freeTrialRemainingTime = ''
            $ftProp = $plan.PSObject.Properties['FreeTrialRemainingTime']
            if ($ftProp -and $ftProp.Value) { $freeTrialRemainingTime = $ftProp.Value }

            $allDefenderPlans.Add([PSCustomObject]@{
                SubscriptionName          = $subName
                SubscriptionId            = $subId
                ResourceType              = $plan.Name
                PricingTier               = $plan.PricingTier
                SubPlan                   = $subPlan
                FreeTrialRemainingTime    = $freeTrialRemainingTime
            })
        }
    } catch {
        Write-Warn "  Could not read Defender plans in $subName : $($_.Exception.Message)"
    }

    # ---- 5.2 Security Contacts ----------------------------------------------

    Write-Info "Reading security contacts..."
    try {
        $contacts = @(Get-AzSecurityContact -ErrorAction SilentlyContinue)
        Write-Info "  Contacts found: $($contacts.Count)"

        foreach ($contact in $contacts) {
            $email            = ''
            $phone            = ''
            $alertNotify      = ''
            $alertsToAdmins   = ''

            $eProp  = $contact.PSObject.Properties['Email']
            $phProp = $contact.PSObject.Properties['Phone']
            $anProp = $contact.PSObject.Properties['AlertNotifications']
            $aaProp = $contact.PSObject.Properties['AlertsToAdmins']

            if ($eProp)  { $email          = $eProp.Value  }
            if ($phProp) { $phone          = $phProp.Value }
            if ($anProp) { $alertNotify    = $anProp.Value }
            if ($aaProp) { $alertsToAdmins = $aaProp.Value }

            $allContacts.Add([PSCustomObject]@{
                SubscriptionName    = $subName
                SubscriptionId      = $subId
                ContactName         = $contact.Name
                Email               = $email
                Phone               = $phone
                AlertNotifications  = $alertNotify
                AlertsToAdmins      = $alertsToAdmins
            })
        }
    } catch {
        Write-Warn "  Could not read security contacts in $subName : $($_.Exception.Message)"
    }

    # ---- 5.3 Secure Score ---------------------------------------------------

    Write-Info "Reading secure score..."
    try {
        $scores = @(Get-AzSecuritySecureScore -ErrorAction SilentlyContinue)
        Write-Info "  Secure scores found: $($scores.Count)"

        foreach ($score in $scores) {
            $current    = ''
            $max        = ''
            $percentage = ''

            $curProp  = $score.PSObject.Properties['CurrentScore']
            $maxProp  = $score.PSObject.Properties['MaxScore']
            $pctProp  = $score.PSObject.Properties['Percentage']

            if ($curProp)  { $current    = $curProp.Value  }
            if ($maxProp)  { $max        = $maxProp.Value  }
            if ($pctProp)  { $percentage = $pctProp.Value  }

            $allSecureScores.Add([PSCustomObject]@{
                SubscriptionName = $subName
                SubscriptionId   = $subId
                ScoreName        = $score.Name
                CurrentScore     = $current
                MaxScore         = $max
                Percentage       = $percentage
            })
        }
    } catch {
        Write-Warn "  Could not read secure score in $subName : $($_.Exception.Message)"
    }

    # ---- 5.4 JIT VM Access Policies -----------------------------------------

    Write-Info "Reading JIT VM access policies..."
    try {
        $jitPolicies = @(Get-AzJitNetworkAccessPolicy -ErrorAction SilentlyContinue)
        Write-Info "  JIT policies found: $($jitPolicies.Count)"

        foreach ($jit in $jitPolicies) {
            $provState = ''
            $psProp = $jit.PSObject.Properties['ProvisioningState']
            if ($psProp) { $provState = $psProp.Value }

            $vmsProp = $jit.PSObject.Properties['VirtualMachines']
            if ($vmsProp -and $vmsProp.Value) {
                foreach ($vmRule in @($vmsProp.Value)) {
                    $vmName = ($vmRule.Id -split '/')[-1]
                    $portsProp = $vmRule.PSObject.Properties['Ports']
                    if ($portsProp -and $portsProp.Value) {
                        foreach ($portRule in @($portsProp.Value)) {
                            $allowedSrc = ''
                            $srcProp = $portRule.PSObject.Properties['AllowedSourceAddressPrefix']
                            if ($srcProp) { $allowedSrc = $srcProp.Value }

                            $maxDuration = ''
                            $mdProp = $portRule.PSObject.Properties['MaxRequestAccessDuration']
                            if ($mdProp) { $maxDuration = $mdProp.Value }

                            $allJitPolicies.Add([PSCustomObject]@{
                                SubscriptionName      = $subName
                                SubscriptionId        = $subId
                                ResourceGroupName     = $jit.ResourceGroupName
                                PolicyName            = $jit.Name
                                ProvisioningState     = $provState
                                VMName                = $vmName
                                Port                  = $portRule.Number
                                Protocol              = $portRule.Protocol
                                AllowedSourcePrefix   = $allowedSrc
                                MaxRequestDuration    = $maxDuration
                            })
                        }
                    }
                }
            }
        }
    } catch {
        Write-Warn "  Could not read JIT policies in $subName : $($_.Exception.Message)"
    }

    # ---- 5.5 Key Vaults -----------------------------------------------------

    Write-Info "Reading Key Vaults..."
    try {
        $vaultList = @(Get-AzKeyVault -ErrorAction SilentlyContinue)
        Write-Info "  Key Vaults found: $($vaultList.Count)"

        foreach ($kvBasic in $vaultList) {
            # Fetch full vault details for access model, network rules, etc.
            $kv = $null
            try {
                $kv = Get-AzKeyVault -VaultName $kvBasic.VaultName `
                    -ResourceGroupName $kvBasic.ResourceGroupName `
                    -ErrorAction SilentlyContinue
            } catch {
                Write-Warn "    Could not get details for $($kvBasic.VaultName): $($_.Exception.Message)"
            }

            if (-not $kv) { $kv = $kvBasic }

            $skuName             = ''
            $enableRbac          = ''
            $enableSoftDelete    = ''
            $softDeleteDays      = ''
            $enablePurgeProtect  = ''
            $networkDefaultAction = ''
            $publicNetworkAccess = ''

            $skuProp = $kv.PSObject.Properties['Sku']
            if ($skuProp -and $skuProp.Value) {
                $snProp = $skuProp.Value.PSObject.Properties['Name']
                if ($snProp) { $skuName = $snProp.Value }
            }

            $rbacProp = $kv.PSObject.Properties['EnableRbacAuthorization']
            if ($rbacProp) { $enableRbac = $rbacProp.Value }

            $sdProp = $kv.PSObject.Properties['EnableSoftDelete']
            if ($sdProp) { $enableSoftDelete = $sdProp.Value }

            $sddProp = $kv.PSObject.Properties['SoftDeleteRetentionInDays']
            if ($sddProp) { $softDeleteDays = $sddProp.Value }

            $ppProp = $kv.PSObject.Properties['EnablePurgeProtection']
            if ($ppProp) { $enablePurgeProtect = $ppProp.Value }

            $naclProp = $kv.PSObject.Properties['NetworkAcls']
            if ($naclProp -and $naclProp.Value) {
                $daProp = $naclProp.Value.PSObject.Properties['DefaultAction']
                if ($daProp) { $networkDefaultAction = $daProp.Value }
            }

            $pnaProp = $kv.PSObject.Properties['PublicNetworkAccess']
            if ($pnaProp) { $publicNetworkAccess = $pnaProp.Value }

            $allKeyVaults.Add([PSCustomObject]@{
                SubscriptionName      = $subName
                SubscriptionId        = $subId
                ResourceGroupName     = $kv.ResourceGroupName
                VaultName             = $kv.VaultName
                Location              = $kv.Location
                SkuName               = $skuName
                EnableRbacAuth        = $enableRbac
                EnableSoftDelete      = $enableSoftDelete
                SoftDeleteRetainDays  = $softDeleteDays
                EnablePurgeProtection = $enablePurgeProtect
                NetworkDefaultAction  = $networkDefaultAction
                PublicNetworkAccess   = $publicNetworkAccess
            })

            Write-Info "  Vault: $($kv.VaultName)"

            # Secret names (no values)
            try {
                $secrets = @(Get-AzKeyVaultSecret -VaultName $kv.VaultName `
                    -ErrorAction SilentlyContinue)
                Write-Info "    Secrets: $($secrets.Count)"
                foreach ($secret in $secrets) {
                    $enabled = ''
                    $exp     = ''
                    $enProp  = $secret.PSObject.Properties['Enabled']
                    $expProp = $secret.PSObject.Properties['Expires']
                    if ($enProp)  { $enabled = $enProp.Value  }
                    if ($expProp) { $exp     = $expProp.Value }

                    $allSecrets.Add([PSCustomObject]@{
                        SubscriptionName  = $subName
                        SubscriptionId    = $subId
                        VaultName         = $kv.VaultName
                        SecretName        = $secret.Name
                        Enabled           = $enabled
                        Expires           = $exp
                    })
                }
            } catch {
                Write-Warn "    Could not list secrets in $($kv.VaultName) (need Key Vault Secrets List): $($_.Exception.Message)"
            }

            # Key names (no key material)
            try {
                $keys = @(Get-AzKeyVaultKey -VaultName $kv.VaultName `
                    -ErrorAction SilentlyContinue)
                Write-Info "    Keys: $($keys.Count)"
                foreach ($key in $keys) {
                    $enabled = ''
                    $exp     = ''
                    $keyType = ''
                    $enProp  = $key.PSObject.Properties['Enabled']
                    $expProp = $key.PSObject.Properties['Expires']
                    $ktProp  = $key.PSObject.Properties['KeyType']
                    if ($enProp)  { $enabled = $enProp.Value  }
                    if ($expProp) { $exp     = $expProp.Value }
                    if ($ktProp)  { $keyType = $ktProp.Value  }

                    $allKeys.Add([PSCustomObject]@{
                        SubscriptionName  = $subName
                        SubscriptionId    = $subId
                        VaultName         = $kv.VaultName
                        KeyName           = $key.Name
                        KeyType           = $keyType
                        Enabled           = $enabled
                        Expires           = $exp
                    })
                }
            } catch {
                Write-Warn "    Could not list keys in $($kv.VaultName): $($_.Exception.Message)"
            }

            # Certificate names (no cert data)
            try {
                $certs = @(Get-AzKeyVaultCertificate -VaultName $kv.VaultName `
                    -ErrorAction SilentlyContinue)
                Write-Info "    Certificates: $($certs.Count)"
                foreach ($cert in $certs) {
                    $enabled = ''
                    $exp     = ''
                    $enProp  = $cert.PSObject.Properties['Enabled']
                    $expProp = $cert.PSObject.Properties['Expires']
                    if ($enProp)  { $enabled = $enProp.Value  }
                    if ($expProp) { $exp     = $expProp.Value }

                    $allCerts.Add([PSCustomObject]@{
                        SubscriptionName  = $subName
                        SubscriptionId    = $subId
                        VaultName         = $kv.VaultName
                        CertName          = $cert.Name
                        Enabled           = $enabled
                        Expires           = $exp
                    })
                }
            } catch {
                Write-Warn "    Could not list certificates in $($kv.VaultName): $($_.Exception.Message)"
            }
        }
    } catch {
        Write-Warn "  Could not read Key Vaults in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allDefenderPlans; File = 'security-defender-plans.csv' }
    @{ Data = $allContacts;      File = 'security-contacts.csv' }
    @{ Data = $allSecureScores;  File = 'security-secure-scores.csv' }
    @{ Data = $allJitPolicies;   File = 'security-jit-policies.csv' }
    @{ Data = $allKeyVaults;     File = 'security-keyvaults.csv' }
    @{ Data = $allSecrets;       File = 'security-keyvault-secrets.csv' }
    @{ Data = $allKeys;          File = 'security-keyvault-keys.csv' }
    @{ Data = $allCerts;         File = 'security-keyvault-certs.csv' }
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
  Get-DstAzureSecurity complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  Defender plans    : $($allDefenderPlans.Count)
  Security contacts : $($allContacts.Count)
  Secure scores     : $($allSecureScores.Count)
  JIT policies      : $($allJitPolicies.Count)
  Key Vaults        : $($allKeyVaults.Count)
  Secrets (names)   : $($allSecrets.Count)
  Keys (names)      : $($allKeys.Count)
  Certificates      : $($allCerts.Count)

  File                                          Rows
  ---------------------------------------------  ----
$fileList

  NOTE: Defender plans are scoped per subscription -- run shows all
  enabled plans and their tier (Free vs Standard). Key Vault secret
  and key names require Key Vault Reader or List access policy.
  No secret values are collected -- names only.
==============================================================
"@

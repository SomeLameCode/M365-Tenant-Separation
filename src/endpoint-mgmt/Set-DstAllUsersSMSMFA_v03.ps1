#Requires -Version 7.0

<#
.SYNOPSIS
    Configures SMS/voice MFA, registration campaign, and Conditional Access enforcement
    for all users in the [Client] Microsoft 365 tenant.

.DESCRIPTION
    MAKES CHANGES to the [Client] tenant. Run with care.

    Uses Microsoft Graph only. Performs four actions:

      1. Enables the SMS/text-message authentication method at tenant level.
      2. Enables the Voice/phone-call authentication method at tenant level.
      3. Configures the MFA Registration Campaign — forces users to register a second
         factor at their first sign-in (zero-snooze, mandatory).
      4. Creates a Conditional Access policy "Require MFA — All Users" in REPORT-ONLY
         mode by default. This enforces MFA at every sign-in once switched to 'enabled'.

    Exports an informational user list to .\output\<timestamp>\mfa-policy-users.csv.
    No per-user changes are made.

    REPORT-ONLY MODE (default)
    --------------------------
    Step 4 creates the CA policy in 'enabledForReportingButNotEnforced' state.
    In this mode the policy runs in simulation — it logs who would be blocked without
    actually blocking anyone. Review the CA Insights report in Entra portal before
    switching to 'enabled'.

    SWITCHING TO ENFORCED
    ---------------------
    Change $CAPolicyState = 'enabled' and re-run, OR update the policy state directly
    in Entra portal → Security → Conditional Access once all users have registered MFA.
    WARNING: switching to 'enabled' before users have registered will lock them out.

    BEHAVIOUR FOR DISABLED ACCOUNTS
    --------------------------------
    Users created as disabled are not prompted until accounts are enabled at migration.
    The Registration Campaign fires at sign-in; disabled accounts do not sign in.
    Flow: enable account → user signs in → MFA registration required → CA enforced.

    KNOWN LIMITATIONS
    -----------------
    - The Registration Campaign API's targetedAuthenticationMethod only accepts
      'microsoftAuthenticator' or 'softwareOath'. Users can still register SMS or
      Voice — all enabled methods appear in the combined registration experience.
    - If a CA policy named "Require MFA — All Users" already exists the POST will fail.
      Use $CAPolicyState to update existing policy state, or manage it in the portal.
    - Security Defaults are NOT enabled. Security Defaults and Conditional Access
      are mutually exclusive — enabling them would disable all CA policies.

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph module  (Install-Module Microsoft.Graph -Scope CurrentUser)
      - Global Administrator or the combination of:
          Authentication Policy Administrator  (Steps 1–3)
          Conditional Access Administrator      (Step 4)

    Graph scopes required:
      - Policy.ReadWrite.AuthenticationMethod   (Steps 1–3)
      - Policy.ReadWrite.ConditionalAccess      (Step 4)
      - User.Read.All                           (Step 5 — user list export)

    Run as:
      .\Set-DstAllUsersSMSMFA_v03.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    Supersedes: Set-DstAllUsersSMSMFA_v02.ps1 (v02 — no CA policy)
    See:        Set-DstAllUsersSMSMFA-README.md for full version history and guidance.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running
# ---------------------------------------------------------------------------
$AdminUPN      = 'admin@[client-domain]'

$CAPolicyState = 'enabledForReportingButNotEnforced'
# Options:
#   'enabledForReportingButNotEnforced'  → report-only (safe default — run first)
#   'enabled'                            → enforced    (only after all users have registered MFA)
#   'disabled'                           → policy created but inactive

# ---------------------------------------------------------------------------
# Ensure required modules are available
# ---------------------------------------------------------------------------
foreach ($mod in @('Microsoft.Graph.Authentication', 'Microsoft.Graph.Identity.SignIns',
                   'Microsoft.Graph.Identity.Governance', 'Microsoft.Graph.Users')) {
    if (-not (Get-Module $mod -ListAvailable)) {
        Write-Host "Installing Microsoft.Graph module (required for $mod)..."
        Install-Module Microsoft.Graph -Scope CurrentUser -Force -AllowClobber
        break
    }
}
Import-Module Microsoft.Graph.Authentication
Import-Module Microsoft.Graph.Identity.SignIns
Import-Module Microsoft.Graph.Users

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$outputCsv = Join-Path $outputDir 'mfa-policy-users.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Connect to Microsoft Graph ([Client] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Graph — a URL and code will be displayed for sign-in..."
Connect-MgGraph `
    -Scopes 'Policy.ReadWrite.AuthenticationMethod', 'Policy.ReadWrite.ConditionalAccess', 'User.Read.All' `
    -NoWelcome -UseDeviceAuthentication

$mgContext = Get-MgContext
if (-not $mgContext -or -not $mgContext.Account) {
    throw "Microsoft Graph authentication failed or was not completed. Re-run the script and sign in when prompted."
}
Write-Host "Connected as: $($mgContext.Account)`n"

# ---------------------------------------------------------------------------
# Step 1 — Enable SMS authentication method (tenant-wide)
# ---------------------------------------------------------------------------
Write-Host "Step 1: Enabling SMS authentication method for all users..."

$smsBody = @{
    '@odata.type'  = '#microsoft.graph.smsAuthenticationMethodConfiguration'
    id             = 'Sms'
    state          = 'enabled'
    includeTargets = @(
        @{
            '@odata.type'          = '#microsoft.graph.authenticationMethodTarget'
            targetType             = 'group'
            id                     = 'all_users'
            isRegistrationRequired = $false
        }
    )
} | ConvertTo-Json -Depth 5

Invoke-MgGraphRequest `
    -Method PATCH `
    -Uri 'https://graph.microsoft.com/v1.0/policies/authenticationMethodsPolicy/authenticationMethodConfigurations/Sms' `
    -Body $smsBody `
    -ContentType 'application/json'

Write-Host "  -> SMS method enabled.`n"

# ---------------------------------------------------------------------------
# Step 2 — Enable Voice (phone call) authentication method (tenant-wide)
# ---------------------------------------------------------------------------
Write-Host "Step 2: Enabling Voice (phone call) authentication method for all users..."

$voiceBody = @{
    '@odata.type'        = '#microsoft.graph.voiceAuthenticationMethodConfiguration'
    id                   = 'Voice'
    state                = 'enabled'
    isOfficePhoneAllowed = $false    # mobile numbers only
    includeTargets       = @(
        @{
            '@odata.type'          = '#microsoft.graph.authenticationMethodTarget'
            targetType             = 'group'
            id                     = 'all_users'
            isRegistrationRequired = $false
        }
    )
} | ConvertTo-Json -Depth 5

Invoke-MgGraphRequest `
    -Method PATCH `
    -Uri 'https://graph.microsoft.com/v1.0/policies/authenticationMethodsPolicy/authenticationMethodConfigurations/Voice' `
    -Body $voiceBody `
    -ContentType 'application/json'

Write-Host "  -> Voice method enabled (mobile only; office phone excluded).`n"

# ---------------------------------------------------------------------------
# Step 3 — Configure MFA Registration Campaign
# ---------------------------------------------------------------------------
Write-Host "Step 3: Configuring MFA Registration Campaign (mandatory, zero snooze)..."

# targetedAuthenticationMethod accepts only 'microsoftAuthenticator' or 'softwareOath'.
# Users may still register SMS or Voice during the combined registration experience.

$campaignBody = @{
    registrationEnforcement = @{
        authenticationMethodsRegistrationCampaign = @{
            state                = 'enabled'
            snoozeDurationInDays = 0
            includeTargets       = @(
                @{
                    '@odata.type'                = '#microsoft.graph.registrationEnforcementPolicy'
                    targetType                   = 'group'
                    id                           = 'all_users'
                    targetedAuthenticationMethod = 'microsoftAuthenticator'
                }
            )
        }
    }
} | ConvertTo-Json -Depth 6

Invoke-MgGraphRequest `
    -Method PATCH `
    -Uri 'https://graph.microsoft.com/v1.0/policies/authenticationMethodsPolicy' `
    -Body $campaignBody `
    -ContentType 'application/json'

Write-Host "  -> Registration Campaign enabled (mandatory at first sign-in, no snooze).`n"

# ---------------------------------------------------------------------------
# Step 4 — Create Conditional Access policy (report-only by default)
# ---------------------------------------------------------------------------
Write-Host "Step 4: Creating Conditional Access policy 'Require MFA — All Users' ($CAPolicyState)..."

$caBody = @{
    displayName    = 'Require MFA — All Users'
    state          = $CAPolicyState
    conditions     = @{
        users        = @{
            includeUsers = @('All')
            # Add break-glass account UPNs to excludeUsers if needed:
            # excludeUsers = @('breakglass@[client-domain]')
        }
        applications = @{
            includeApplications = @('All')
        }
    }
    grantControls  = @{
        operator         = 'OR'
        builtInControls  = @('mfa')
    }
} | ConvertTo-Json -Depth 6

$caPolicy = Invoke-MgGraphRequest `
    -Method POST `
    -Uri 'https://graph.microsoft.com/v1.0/identity/conditionalAccess/policies' `
    -Body $caBody `
    -ContentType 'application/json'

Write-Host "  -> CA policy created (ID: $($caPolicy.id)).`n"

# ---------------------------------------------------------------------------
# Step 5 — Export member user list (informational)
# ---------------------------------------------------------------------------
Write-Host "Step 5: Exporting user list to CSV (informational — no per-user changes made)..."

$graphUsers = Get-MgUser -All `
    -Filter "userType eq 'Member'" `
    -Property 'DisplayName,UserPrincipalName,AccountEnabled,AssignedLicenses' |
    Sort-Object UserPrincipalName

$userRows = [System.Collections.Generic.List[PSCustomObject]]::new()
foreach ($u in $graphUsers) {
    $userRows.Add([PSCustomObject]@{
        DisplayName       = $u.DisplayName
        UserPrincipalName = $u.UserPrincipalName
        AccountEnabled    = $u.AccountEnabled
        Licensed          = ($u.AssignedLicenses.Count -gt 0)
        MFAPolicyScope    = 'all_users (SMS + Voice + Campaign + CA)'
    })
}

$userRows | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8
Write-Host "  -> $($userRows.Count) users written to mfa-policy-users.csv`n"

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

$caStateLabel = switch ($CAPolicyState) {
    'enabledForReportingButNotEnforced' { 'Report-only (simulation — no users blocked)' }
    'enabled'                           { 'ENFORCED — users without MFA will be blocked' }
    'disabled'                          { 'Disabled (inactive)' }
    default                             { $CAPolicyState }
}

Write-Host @"

==============================================================
  MFA configuration complete — $timestamp
==============================================================
  SMS method          : Enabled  (all users)
  Voice/phone method  : Enabled  (all users, mobile only)
  Registration Campaign: Enabled (mandatory, 0-day snooze)
  CA policy           : $caStateLabel
    Policy ID         : $($caPolicy.id)

  Users in scope      : $($userRows.Count)
    Enabled accounts  : $(@($userRows | Where-Object { $_.AccountEnabled }).Count)
    Disabled accounts : $(@($userRows | Where-Object { -not $_.AccountEnabled }).Count)
    (Disabled users will be prompted at first sign-in after account is enabled at migration.)

  Output folder: $outputDir

  Next steps:
    1. Verify in Entra portal → Security → Conditional Access:
       CA policy "Require MFA — All Users" is visible in $CAPolicyState state.
    2. Review CA Insights after users begin signing in to confirm expected scope.
    3. Once all users have registered MFA, switch CA policy to 'enabled':
         - Option A: Re-run this script with: `$CAPolicyState = 'enabled'`
         - Option B: Update state directly in Entra portal.
    CAUTION: Do NOT enable the CA policy until users have registered MFA methods,
    or they will be locked out at sign-in.
==============================================================
"@

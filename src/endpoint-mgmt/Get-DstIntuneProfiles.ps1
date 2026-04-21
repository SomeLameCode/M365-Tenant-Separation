#Requires -Version 7.0

<#
.SYNOPSIS
    Bulk export of all Intune policy and profile types from the [Client] tenant to JSON.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenant.

    Connects to Microsoft Graph and exports every policy/profile category visible
    to the signed-in account. Each profile is saved as its own JSON file under a
    timestamped output folder, grouped by category. An _index.csv is written to
    the output root for quick reference.

    Categories exported (11 total):
      1.  Device Configuration Profiles   -- traditional template-based configs
      2.  Settings Catalog Policies       -- modern OMA-URI / settings catalog (incl. settings payload)
      3.  Compliance Policies             -- device compliance rules
      4.  Security Baseline Intents       -- Endpoint Security baselines (incl. settings)
      5.  Administrative Templates (ADMX) -- Group Policy / ADMX-backed configs (incl. definition values)
      6.  PowerShell Scripts              -- scripts deployed via Intune
      7.  Remediation Scripts             -- device health / proactive remediation scripts
      8.  Autopilot Deployment Profiles   -- Windows Autopilot OOBE profiles
      9.  Enrollment Configurations       -- Enrollment Status Page, device restrictions
      10. Feature Update Profiles         -- Windows feature update rings
      11. Quality Update Profiles         -- Windows quality update rings

    Assignments are included inline for all categories that support $expand=assignments.
    For categories that do not (security baselines), assignments are fetched separately
    and embedded under an 'assignments' key.

    Settings Catalog policies include the full /settings child payload.
    Security Baseline intents include the full /settings child payload.
    ADMX templates include /definitionValues?$expand=definition for each config.

    OUTPUT
    ------
    .\output\intune-profiles-YYYYMMDD-HHmmss\
      device-configurations\       <displayName>.json
      settings-catalog\            <displayName>.json
      compliance-policies\         <displayName>.json
      security-baselines\          <displayName>.json
      admx-templates\              <displayName>.json
      powershell-scripts\          <displayName>.json
      remediation-scripts\         <displayName>.json
      autopilot-profiles\          <displayName>.json
      enrollment-configurations\   <displayName>.json
      feature-update-profiles\     <displayName>.json
      quality-update-profiles\     <displayName>.json
      _index.csv                   (Category, ProfileName, ProfileId, FileName)

.PARAMETER TenantId
    Entra tenant ID or domain name of the [Client] tenant. Defaults to
    [destination-tenant].onmicrosoft.com. Supply a GUID or domain to
    override if needed.

.EXAMPLE
    # Run from src\endpoint-mgmt\ -- output lands in src\endpoint-mgmt\output\
    .\Get-DstIntuneProfiles.ps1

.EXAMPLE
    # Override tenant (e.g. for testing against a different tenant)
    .\Get-DstIntuneProfiles.ps1 -TenantId 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx'

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph.Authentication module
          Install-Module Microsoft.Graph.Authentication -Scope CurrentUser -Force
      - Intune admin account with:
          DeviceManagementConfiguration.Read.All
          DeviceManagementServiceConfig.Read.All

    Auth: Browser-based interactive sign-in (handles token renewal correctly in loops).
    Device code flow is NOT used -- a known Graph SDK bug causes silent token renewal
    failures on the first call inside a foreach when using DeviceCodeCredential.

    Graph endpoint: /beta throughout. The /beta Intune surface is stable and exposes
    all profile types. /v1.0 does not expose security baselines (intents) or
    remediation scripts.

    Re-importing: Before POSTing any exported JSON back to Graph, remove the
    read-only fields: id, createdDateTime, lastModifiedDateTime, version.
#>

[CmdletBinding()]
param(
    [string] $TenantId = '[destination-tenant].onmicrosoft.com'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# -- Helpers ------------------------------------------------------------------

function Write-Step ([string]$Msg) { Write-Host "`n==> $Msg" -ForegroundColor Cyan }
function Write-Info ([string]$Msg) { Write-Host "    $Msg" }
function Write-Warn ([string]$Msg) { Write-Warning "    $Msg" }

function Get-GraphAll {
    <#
    .SYNOPSIS
        GET a Graph endpoint and follow @odata.nextLink pages. Returns all items.
        Returns an empty array on 403/404 rather than aborting the script.
    #>
    param([string]$Uri)
    # Invoke-MgGraphRequest returns a Hashtable. Use bracket notation ['key'] throughout
    # so Set-StrictMode does not throw when a key is absent (dot-notation throws on missing keys).
    $items = [System.Collections.Generic.List[object]]::new()
    $next  = $Uri
    try {
        do {
            $response = Invoke-MgGraphRequest -Method GET -Uri $next
            $page = $response['value']
            if ($page) { $items.AddRange([object[]]$page) }
            $next = $response['@odata.nextLink']
        } while ($next)
    }
    catch {
        Write-Warn "Skipped ($(($_.Exception.Message -split '\n')[0])): $Uri"
    }
    return $items.ToArray()
}

function ConvertTo-SafeFilename {
    param([string]$Name)
    $safe = $Name -replace '[\\/:*?"<>|]', '-'
    $safe = ($safe -replace '\s+', ' ').Trim()
    if ($safe.Length -gt 180) { $safe = $safe.Substring(0, 180) }
    if (-not $safe) { $safe = 'unnamed' }
    return $safe
}

# -- Prerequisites ------------------------------------------------------------

Write-Step 'Checking prerequisites'

if (-not (Get-Module Microsoft.Graph.Authentication -ListAvailable)) {
    Write-Info 'Microsoft.Graph.Authentication not found -- installing...'
    Install-Module Microsoft.Graph.Authentication -Scope CurrentUser -Force -AllowClobber
}
Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
Write-Info 'Microsoft.Graph.Authentication : OK'

# -- Output folder ------------------------------------------------------------

$timestamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputRoot = Join-Path (Get-Location) "output\intune-profiles-$timestamp"
New-Item -ItemType Directory -Path $outputRoot -Force | Out-Null
Write-Info "Output folder: $outputRoot"

$index = [System.Collections.Generic.List[PSCustomObject]]::new()

function Export-ProfileSet {
    param(
        [string]   $Category,
        [string]   $SubFolder,
        [object[]] $Profiles
    )
    if (-not $Profiles -or $Profiles.Count -eq 0) {
        Write-Info "[$Category] No profiles found."
        return
    }
    $dir = Join-Path $outputRoot $SubFolder
    New-Item -ItemType Directory -Path $dir -Force | Out-Null

    foreach ($p in $Profiles) {
        # After ConvertFrom-Json, $p is a PSCustomObject. Use PSObject.Properties to
        # safely check for a property before accessing it -- Set-StrictMode throws on
        # missing properties with dot-notation.
        $props    = $p.PSObject.Properties
        $name     = $props['displayName']?.Value ?? $props['name']?.Value ?? $props['id']?.Value ?? 'unnamed'
        $id       = $props['id']?.Value ?? 'no-id'

        $safeName = ConvertTo-SafeFilename -Name $name
        $file     = Join-Path $dir "$safeName.json"

        # Handle duplicate filenames (same display name)
        if (Test-Path $file) {
            $safeName = "$safeName-$($id.Substring(0, [Math]::Min(8, $id.Length)))"
            $file     = Join-Path $dir "$safeName.json"
        }

        $p | ConvertTo-Json -Depth 20 | Set-Content -Path $file -Encoding utf8

        $index.Add([PSCustomObject]@{
            Category    = $Category
            ProfileName = $name
            ProfileId   = $id
            FileName    = "$SubFolder\$safeName.json"
        })
    }
    Write-Info "[$Category] $($Profiles.Count) profile(s) exported."
}

# -- Connect ------------------------------------------------------------------

Write-Step "Connecting to Microsoft Graph"
Write-Info "Tenant : $TenantId"
Write-Info "A browser window will open for interactive sign-in."

Connect-MgGraph `
    -Scopes @('DeviceManagementConfiguration.Read.All', 'DeviceManagementServiceConfig.Read.All') `
    -NoWelcome `
    -TenantId $TenantId

Write-Info 'Connected.'

# =============================================================================
# 1. Device Configuration Profiles (traditional / template-based)
# =============================================================================
Write-Step '[1/11] Device Configuration Profiles'
$configs = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations?$expand=assignments'
Export-ProfileSet -Category 'Device Configuration' -SubFolder 'device-configurations' -Profiles $configs

# =============================================================================
# 2. Settings Catalog Policies (modern)
#    Fetch /settings child for each policy -- this is the actual configured payload.
# =============================================================================
Write-Step '[2/11] Settings Catalog Policies'
$catalogPolicies = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/configurationPolicies?$expand=assignments'

$catalogFull = foreach ($policy in $catalogPolicies) {
    $settings = Get-GraphAll "https://graph.microsoft.com/beta/deviceManagement/configurationPolicies/$($policy.id)/settings"
    # Attach settings as a property on the policy object (convert to hashtable first for Add-Member)
    $obj = $policy | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $obj | Add-Member -NotePropertyName 'settingsPayload' -NotePropertyValue $settings -Force -PassThru
}
Export-ProfileSet -Category 'Settings Catalog' -SubFolder 'settings-catalog' -Profiles $catalogFull

# =============================================================================
# 3. Compliance Policies
# =============================================================================
Write-Step '[3/11] Compliance Policies'
$compliance = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/deviceCompliancePolicies?$expand=assignments'
Export-ProfileSet -Category 'Compliance Policy' -SubFolder 'compliance-policies' -Profiles $compliance

# =============================================================================
# 4. Security Baseline Intents (Endpoint Security)
#    /intents does not support $expand=assignments; fetch separately.
#    /settings gives the full configured values for each baseline instance.
# =============================================================================
Write-Step '[4/11] Security Baseline Intents'
$intents = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/intents'

$intentsFull = foreach ($intent in $intents) {
    $settings    = Get-GraphAll "https://graph.microsoft.com/beta/deviceManagement/intents/$($intent.id)/settings"
    $assignments = Get-GraphAll "https://graph.microsoft.com/beta/deviceManagement/intents/$($intent.id)/assignments"
    $obj = $intent | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $obj | Add-Member -NotePropertyName 'settingsPayload' -NotePropertyValue $settings    -Force
    $obj | Add-Member -NotePropertyName 'assignments'     -NotePropertyValue $assignments -Force
    $obj
}
Export-ProfileSet -Category 'Security Baseline' -SubFolder 'security-baselines' -Profiles $intentsFull

# =============================================================================
# 5. Administrative Templates (ADMX / Group Policy Configurations)
#    /definitionValues gives the actual configured settings per ADMX template.
# =============================================================================
Write-Step '[5/11] Administrative Templates (ADMX)'
$admxConfigs = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/groupPolicyConfigurations?$expand=assignments'

$admxFull = foreach ($config in $admxConfigs) {
    $defValues = Get-GraphAll "https://graph.microsoft.com/beta/deviceManagement/groupPolicyConfigurations/$($config.id)/definitionValues?`$expand=definition"
    $obj = $config | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $obj | Add-Member -NotePropertyName 'definitionValues' -NotePropertyValue $defValues -Force -PassThru
}
Export-ProfileSet -Category 'ADMX Template' -SubFolder 'admx-templates' -Profiles $admxFull

# =============================================================================
# 6. PowerShell Scripts
# =============================================================================
Write-Step '[6/11] PowerShell Scripts'
$psScripts = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/deviceManagementScripts?$expand=assignments'
Export-ProfileSet -Category 'PowerShell Script' -SubFolder 'powershell-scripts' -Profiles $psScripts

# =============================================================================
# 7. Remediation (Device Health) Scripts
# =============================================================================
Write-Step '[7/11] Remediation Scripts'
$healthScripts = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/deviceHealthScripts?$expand=assignments'
Export-ProfileSet -Category 'Remediation Script' -SubFolder 'remediation-scripts' -Profiles $healthScripts

# =============================================================================
# 8. Windows Autopilot Deployment Profiles
# =============================================================================
Write-Step '[8/11] Autopilot Deployment Profiles'
$autopilot = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/windowsAutopilotDeploymentProfiles?$expand=assignments'
Export-ProfileSet -Category 'Autopilot Profile' -SubFolder 'autopilot-profiles' -Profiles $autopilot

# =============================================================================
# 9. Enrollment Configurations (Enrollment Status Page, platform restrictions, etc.)
# =============================================================================
Write-Step '[9/11] Enrollment Configurations'
$enrollment = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/deviceEnrollmentConfigurations?$expand=assignments'
Export-ProfileSet -Category 'Enrollment Config' -SubFolder 'enrollment-configurations' -Profiles $enrollment

# =============================================================================
# 10. Feature Update Profiles
# =============================================================================
Write-Step '[10/11] Feature Update Profiles'
$featureUpdates = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/windowsFeatureUpdateProfiles?$expand=assignments'
Export-ProfileSet -Category 'Feature Update' -SubFolder 'feature-update-profiles' -Profiles $featureUpdates

# =============================================================================
# 11. Quality Update Profiles
# =============================================================================
Write-Step '[11/11] Quality Update Profiles'
$qualityUpdates = Get-GraphAll 'https://graph.microsoft.com/beta/deviceManagement/windowsQualityUpdateProfiles?$expand=assignments'
Export-ProfileSet -Category 'Quality Update' -SubFolder 'quality-update-profiles' -Profiles $qualityUpdates

# -- Index --------------------------------------------------------------------

Write-Step 'Writing index'
$indexPath = Join-Path $outputRoot '_index.csv'
$index | Export-Csv -Path $indexPath -NoTypeInformation -Encoding utf8
Write-Info "Total profiles exported : $($index.Count)"
Write-Info "Index                   : $indexPath"
Write-Info "Output root             : $outputRoot"

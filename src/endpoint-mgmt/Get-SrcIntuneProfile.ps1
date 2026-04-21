#Requires -Version 7.0

<#
.SYNOPSIS
    Exports a named Intune configuration profile from the [Source Tenant] tenant as a JSON artifact.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Searches both Intune profile endpoints for a profile with the given display name:
      - Legacy device configurations  (/beta/deviceManagement/deviceConfigurations)
      - Settings Catalog policies      (/beta/deviceManagement/configurationPolicies)

    Whichever endpoint(s) match are exported as JSON to .\output\<timestamp>\.
    Settings Catalog policies include the full settings payload from the /settings child endpoint.

    The exported JSON is self-describing and contains an exportMeta block with the
    exporting admin, tenant, timestamp, and endpoint used — suitable for use as a
    migration artefact or for re-importing via Graph API.

    OUTPUT
    ------
    JSON : .\output\<timestamp>\intune-profile-<ProfileName>-catalog.json  (Settings Catalog)
           .\output\<timestamp>\intune-profile-<ProfileName>-legacy.json   (Legacy)

.PARAMETER ProfileName
    Display name of the Intune configuration profile to export.
    Default: 'OneDrive'

.PARAMETER TenantId
    Entra tenant ID (GUID) of the [Source Tenant] source tenant. Optional — if omitted,
    Connect-MgGraph uses the default tenant for the signed-in account. Supply it
    when the admin account has access to multiple tenancies to ensure the correct
    tenant is targeted.

.EXAMPLE
    # Export the OneDrive profile (default)
    .\Get-SrcIntuneProfile.ps1

.EXAMPLE
    # Export a different profile by name
    .\Get-SrcIntuneProfile.ps1 -ProfileName 'Windows Update Ring - Standard'

.EXAMPLE
    # Scope sign-in to a specific [Source Tenant] tenant
    .\Get-SrcIntuneProfile.ps1 -TenantId "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph.Authentication module  (Install-Module Microsoft.Graph -Scope CurrentUser -Force)
      - DeviceManagementConfiguration.Read.All permission

    Uses the /beta Graph endpoint — stable for Intune operations but not under the
    same SLA as /v1.0. Re-import of exported JSON requires removing read-only fields
    (id, createdDateTime, lastModifiedDateTime, version) before POSTing back to Graph.

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
    Run this script from the src\ folder so output lands in src\output\.
#>

[CmdletBinding()]
param(
    [string] $ProfileName = 'OneDrive',
    [string] $TenantId    = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Helpers ───────────────────────────────────────────────────────────────────

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ── Step 1: Prerequisites ─────────────────────────────────────────────────────

Write-Step "Checking prerequisites"

if (-not (Get-Module Microsoft.Graph.Authentication -ListAvailable)) {
    Write-Info "Installing Microsoft.Graph module (this may take a moment)..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force -AllowClobber
}

Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
Write-Info "Microsoft.Graph.Authentication : OK"

# ── Step 2: Output folder ─────────────────────────────────────────────────────

Write-Step "Creating output folder"

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# ── Step 3: Connect to Microsoft Graph ([Source Tenant] source tenant) ───────────────────

Write-Step "Connecting to Microsoft Graph"
Write-Info "A URL and code will be displayed -- open the URL in any browser and enter the code."

$connectParams = @{
    Scopes                = 'DeviceManagementConfiguration.Read.All'
    NoWelcome             = $true
    UseDeviceAuthentication = $true
}
if (-not [string]::IsNullOrWhiteSpace($TenantId)) {
    $connectParams['TenantId'] = $TenantId
    Write-Info "Scoping sign-in to TenantId: $TenantId"
}

Connect-MgGraph @connectParams

$mgContext = Get-MgContext
if (-not $mgContext -or -not $mgContext.Account) {
    throw "Authentication failed or was not completed. Please re-run the script and sign in when prompted."
}
Write-Info "Connected as : $($mgContext.Account)"
Write-Info "Tenant       : $($mgContext.TenantId)"

# ── Step 4: Search legacy device configurations endpoint ──────────────────────

Write-Step "Searching Legacy device configurations endpoint for '$ProfileName'"

# OData single-quote escape: a single quote in the value becomes ''
$safeProfileName = $ProfileName -replace "'", "''"

$legacyUri  = "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations" +
              "?`$filter=displayName eq '$safeProfileName'"
$legacyResp = Invoke-MgGraphRequest -Method GET -Uri $legacyUri
$legacyHits = $legacyResp.value

if ($legacyHits -and $legacyHits.Count -gt 0) {
    Write-Info "Match(es) found in deviceConfigurations: $($legacyHits.Count)"
    if ($legacyResp.ContainsKey('@odata.nextLink') -and $legacyResp['@odata.nextLink']) {
        Write-Warn "Paging detected — only the first page of results will be exported."
    }
} else {
    Write-Info "No match found in deviceConfigurations."
    $legacyHits = @()
}

# ── Step 5: Search Settings Catalog policies endpoint ─────────────────────────

Write-Step "Searching Settings Catalog policies endpoint for '$ProfileName'"

$catalogUri  = "https://graph.microsoft.com/beta/deviceManagement/configurationPolicies" +
               "?`$filter=name eq '$safeProfileName'"
$catalogResp = Invoke-MgGraphRequest -Method GET -Uri $catalogUri
$catalogHits = $catalogResp.value

if ($catalogHits -and $catalogHits.Count -gt 0) {
    Write-Info "Match(es) found in configurationPolicies: $($catalogHits.Count)"
    if ($catalogResp.ContainsKey('@odata.nextLink') -and $catalogResp['@odata.nextLink']) {
        Write-Warn "Paging detected — only the first page of results will be exported."
    }
} else {
    Write-Info "No match found in configurationPolicies."
    $catalogHits = @()
}

# ── Step 6: Evaluate results ──────────────────────────────────────────────────

$foundLegacy  = ($legacyHits.Count  -gt 0)
$foundCatalog = ($catalogHits.Count -gt 0)

if (-not $foundLegacy -and -not $foundCatalog) {
    Write-Warning ""
    Write-Warning "No Intune profile named '$ProfileName' was found in either endpoint."
    Write-Warning "Check that:"
    Write-Warning "  - The name is exact (it is matched case-insensitively by Graph)"
    Write-Warning "  - The signed-in account has DeviceManagementConfiguration.Read.All"
    Write-Warning "  - You are signed in to the correct tenant"
    try { Disconnect-MgGraph | Out-Null } catch { <# ignore #> }
    exit 0
}

if ($foundLegacy -and $foundCatalog) {
    Write-Warn "Profile '$ProfileName' found in BOTH endpoints — exporting both."
}

# ── Step 7 & 8: Fetch settings (Catalog) and export JSON ──────────────────────

Write-Step "Exporting JSON artifact(s)"

$exportedFiles = [System.Collections.Generic.List[string]]::new()

# -- Legacy device configurations
$legacyIndex = 0
foreach ($profile in $legacyHits) {
    $legacyIndex++
    $suffix   = if ($legacyHits.Count -gt 1) { "-legacy-$legacyIndex" } else { '-legacy' }
    $fileName = "intune-profile-$ProfileName$suffix.json"
    $filePath = Join-Path $outputDir $fileName

    $exportObj = [ordered]@{
        exportMeta = [ordered]@{
            exportedAt    = (Get-Date -Format 'o')
            exportedBy    = $mgContext.Account
            tenantId      = $mgContext.TenantId
            profileName   = $ProfileName
            endpoint      = 'deviceConfigurations'
            profileId     = $profile.id
            scriptVersion = '1.0'
        }
        profile  = $profile
        settings = $null   # legacy profiles embed settings inline in the profile object
    }

    $exportObj | ConvertTo-Json -Depth 10 | Out-File -FilePath $filePath -Encoding UTF8
    Write-Info "-> Exported legacy profile to: $fileName"
    $exportedFiles.Add($fileName)
}

# -- Settings Catalog policies
$catalogIndex = 0
foreach ($policy in $catalogHits) {
    $catalogIndex++

    # Fetch settings (child collection — separate API call)
    Write-Info "Fetching settings for Settings Catalog policy: $($policy.name) ($($policy.settingCount) settings)..."
    $settingsUri  = "https://graph.microsoft.com/beta/deviceManagement/configurationPolicies/$($policy.id)/settings"
    $settingsResp = Invoke-MgGraphRequest -Method GET -Uri $settingsUri
    $settings     = $settingsResp.value
    Write-Info "-> $($settings.Count) settings retrieved."

    $suffix   = if ($catalogHits.Count -gt 1) { "-catalog-$catalogIndex" } else { '-catalog' }
    $fileName = "intune-profile-$ProfileName$suffix.json"
    $filePath = Join-Path $outputDir $fileName

    $exportObj = [ordered]@{
        exportMeta = [ordered]@{
            exportedAt    = (Get-Date -Format 'o')
            exportedBy    = $mgContext.Account
            tenantId      = $mgContext.TenantId
            profileName   = $ProfileName
            endpoint      = 'configurationPolicies'
            profileId     = $policy.id
            settingCount  = $settings.Count
            scriptVersion = '1.0'
        }
        profile  = $policy
        settings = $settings
    }

    $exportObj | ConvertTo-Json -Depth 10 | Out-File -FilePath $filePath -Encoding UTF8
    Write-Info "-> Exported Settings Catalog policy to: $fileName"
    $exportedFiles.Add($fileName)
}

# ── Disconnect ────────────────────────────────────────────────────────────────

try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

# ── Summary ───────────────────────────────────────────────────────────────────

$fileList = ($exportedFiles | ForEach-Object { "    $_" }) -join "`n"

Write-Host @"

==============================================================
  Get-SrcIntuneProfile complete — $timestamp
==============================================================
  Profile name        : $ProfileName
  Connected as        : $($mgContext.Account)
  Tenant              : $($mgContext.TenantId)

  Legacy profile      : $(if ($foundLegacy)  { "Found ($($legacyHits.Count) match(es))"  } else { 'Not found' })
  Settings Catalog    : $(if ($foundCatalog) { "Found ($($catalogHits.Count) match(es))" } else { 'Not found' })

  Files exported      : $($exportedFiles.Count)
$fileList

  Output folder       : $outputDir

  NOTE: To re-import this profile via Graph API, remove read-only fields
  (id, createdDateTime, lastModifiedDateTime, version) from the profile
  object before POSTing to the target endpoint.
==============================================================
"@

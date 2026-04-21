#Requires -Version 5.1

<#
.SYNOPSIS
    Creates SharePoint Team site collections in the [Client] destination tenant.

.DESCRIPTION
    Reads .\input\SharepointSitesToMigrate.csv, filters to Team site template only
    (Communication sites are deferred), and creates a matching site collection in the
    [Client] SPO tenant for each one.

    For each site the script:
      - Creates a modern team site (STS#3 -- no M365 group, no Teams connection)
      - Grants the supplied owner account Site Collection Administrator rights
      - Skips gracefully if the site already exists

    On completion, writes two files to .\output\<timestamp>\:
      - dst-sp-sites-created.csv     -- creation log (Status, name, source/dest URLs)
      - migrationwiz-line-items.csv   -- ready-to-use Source Item / Destination Item paths
                                         for MigrationWiz Quick Add (one row per site,
                                         covering the default Shared Documents library)

    This satisfies the minimum destination requirements for a BitTitan MigrationWiz
    Document Project:
      * Site collection exists at the destination URL
      * Migration account is Site Collection Administrator on each site

    Site type note:
      STS#3 (modern team site, no group) is used instead of the source's M365 Group-connected
      team site because MigrationWiz migrates document library content only -- it does not
      migrate Teams channels, group membership, or site-level configuration. The document
      libraries created automatically on an STS#3 site are identical to those on a group-
      connected site and are fully compatible with MigrationWiz.

.PARAMETER OwnerUpn
    UPN of the [Client] admin account that will own the created sites and serve as the
    migration account in MigrationWiz. Must hold Global Admin or SharePoint Admin in the
    [Client] tenant.
    Example: admin@[destination-tenant].onmicrosoft.com

.PARAMETER ListOnly
    Prints the sites that would be created without connecting or making any changes.

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1  (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
          Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
      - Global Admin or SharePoint Admin credentials for the [Client] tenant

    Run (dry-run first):
      powershell.exe -ExecutionPolicy Bypass -File .\New-DstSharePointSites.ps1 `
          -OwnerUpn admin@[destination-tenant].onmicrosoft.com -ListOnly

    Run (for real):
      powershell.exe -ExecutionPolicy Bypass -File .\New-DstSharePointSites.ps1 `
          -OwnerUpn admin@[destination-tenant].onmicrosoft.com

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the script directory.
#>

param(
    [Parameter(Mandatory)]
    [string]$OwnerUpn,

    [switch]$ListOnly
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$adminUrl      = 'https://[destination-tenant]-admin.sharepoint.com'
$destTenantUrl = 'https://[destination-tenant].sharepoint.com'
$srcTenantUrl  = 'https://[source-tenant].sharepoint.com'
$inputCsv      = Join-Path $PSScriptRoot 'input\SharepointSitesToMigrate.csv'
$storageQuotaMB = 25600   # 25 GB - matches source site quota
$defaultLibrary = 'Shared Documents'

# ---------------------------------------------------------------------------
# Ensure Microsoft.Online.SharePoint.PowerShell module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Online.SharePoint.PowerShell -ListAvailable)) {
    Write-Host "Installing Microsoft.Online.SharePoint.PowerShell module..."
    Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
}
Import-Module Microsoft.Online.SharePoint.PowerShell -WarningAction SilentlyContinue

# ---------------------------------------------------------------------------
# Load and filter source CSV
# Strip UTF-8 BOM from the first column header if present (common in SharePoint exports).
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    Write-Error "Input CSV not found: $inputCsv"
}

$rawContent = (Get-Content -Path $inputCsv -Raw -Encoding UTF8).TrimStart([char]0xFEFF)
$allSites   = $rawContent | ConvertFrom-Csv
$sitesInScope = @($allSites | Where-Object { $_.Template -eq 'Team site' -or $_.Template -eq 'Communication site' })

Write-Host ""
Write-Host "Input: $inputCsv"
Write-Host "  Total sites in CSV  : $($allSites.Count)"
Write-Host "  Sites in scope      : $($sitesInScope.Count)  ($(@($sitesInScope | Where-Object { $_.Template -eq 'Team site' }).Count) Team, $(@($sitesInScope | Where-Object { $_.Template -eq 'Communication site' }).Count) Communication)"
Write-Host ""

# ---------------------------------------------------------------------------
# ListOnly - preview and exit
# ---------------------------------------------------------------------------
if ($ListOnly) {
    Write-Host "LISTONLY - sites that would be created (no changes made):"
    Write-Host ""
    $n = 0
    foreach ($site in $sitesInScope) {
        $n++
        $slug    = $site.URL.Split('/')[-1]
        $destUrl = "$destTenantUrl/sites/$slug"
        Write-Host ("  [{0,2}] {1}" -f $n, $site.Site_name)
        Write-Host ("       Source : {0}" -f $site.URL)
        Write-Host ("       Dest   : {0}" -f $destUrl)
        Write-Host ("       Type   : {0}  |  Size: {1} GB" -f $site.Template, $site.'Storage used (GB)')
        Write-Host ""
    }
    Write-Host "Re-run without -ListOnly to create these sites."
    return
}

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path $PSScriptRoot "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "Output directory: $outputDir"
Write-Host ""

# ---------------------------------------------------------------------------
# Connect to [Client] SPO
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Client] SharePoint Online - a browser window will open for sign-in..."
Connect-SPOService -Url $adminUrl
Write-Host ""

# ---------------------------------------------------------------------------
# Create sites and grant Site Collection Administrator
# ---------------------------------------------------------------------------
$results = [System.Collections.Generic.List[PSCustomObject]]::new()
$errors  = [System.Collections.Generic.List[PSCustomObject]]::new()
$i       = 0
$total   = $sitesInScope.Count

foreach ($site in $sitesInScope) {
    $i++
    $slug    = $site.URL.Split('/')[-1]
    $destUrl = "$destTenantUrl/sites/$slug"
    $title   = $site.Site_name

    Write-Host "[$i/$total] $title"
    Write-Host "         -> $destUrl"

    # Check if site already exists - Get-SPOSite throws if not found
    $existing = $null
    try {
        $existing = Get-SPOSite -Identity $destUrl -ErrorAction Stop
    }
    catch {
        # Site does not exist - this is the expected path for new sites
        $existing = $null
    }

    if ($existing) {
        Write-Host "         SKIP - site already exists (no change made)"
        $results.Add([PSCustomObject]@{
            Status         = 'AlreadyExists'
            SiteName       = $title
            SourceUrl      = $site.URL
            DestinationUrl = $destUrl
            StorageUsedGB  = $site.'Storage used (GB)'
        })
        continue
    }

    try {
        # Derive SPO template from source site type.
        # STS#3 = modern team site (no M365 group); SITEPAGEPUBLISHING#0 = Communication site.
        $spoTemplate = if ($site.Template -eq 'Communication site') { 'SITEPAGEPUBLISHING#0' } else { 'STS#3' }

        # Create site. This is synchronous by default -- the cmdlet blocks until provisioning completes.
        New-SPOSite `
            -Url          $destUrl `
            -Title        $title `
            -Owner        $OwnerUpn `
            -Template     $spoTemplate `
            -StorageQuota $storageQuotaMB

        # Explicitly grant Site Collection Administrator rights to the migration account.
        # New-SPOSite sets the Owner as SC Admin, but Set-SPOUser ensures it is recorded
        # as a named SC Admin entry visible in the SharePoint Admin Center membership panel.
        Set-SPOUser -Site $destUrl -LoginName $OwnerUpn -IsSiteCollectionAdmin $true | Out-Null

        Write-Host "         Created OK"

        $results.Add([PSCustomObject]@{
            Status         = 'Created'
            SiteName       = $title
            SourceUrl      = $site.URL
            DestinationUrl = $destUrl
            StorageUsedGB  = $site.'Storage used (GB)'
        })
    }
    catch {
        Write-Warning "  ERROR: $_"
        $errors.Add([PSCustomObject]@{
            SiteName     = $title
            DestUrl      = $destUrl
            ErrorMessage = $_.Exception.Message
        })
    }

    Write-Host ""
}

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Export: creation log
# ---------------------------------------------------------------------------
$resultOut = "$outputDir\dst-sp-sites-created.csv"
$errorOut  = "$outputDir\dst-sp-sites-errors.csv"
$mwizOut   = "$outputDir\migrationwiz-line-items.csv"

$results | Export-Csv -Path $resultOut -NoTypeInformation -Encoding UTF8
$errors  | Export-Csv -Path $errorOut  -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Export: MigrationWiz line items
# Paths are relative to the endpoint root URL (e.g. sites/[SP-Site-1]/Shared Documents)
# matching the format required in MigrationWiz Quick Add Source Item / Destination Item fields.
# ---------------------------------------------------------------------------
$mwizRows = foreach ($row in $results) {
    $srcSlug  = $row.SourceUrl.Split('/')[-1]
    $destSlug = $row.DestinationUrl.Split('/')[-1]
    [PSCustomObject]@{
        SiteName        = $row.SiteName
        SourceItem      = "sites/$srcSlug/$defaultLibrary"
        DestinationItem = "sites/$destSlug/$defaultLibrary"
        StorageUsedGB   = $row.StorageUsedGB
        Notes           = if ($row.Status -eq 'AlreadyExists') { 'Site pre-existing' } else { '' }
    }
}
$mwizRows | Export-Csv -Path $mwizOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$created  = @($results | Where-Object { $_.Status -eq 'Created' }).Count
$skipped  = @($results | Where-Object { $_.Status -eq 'AlreadyExists' }).Count
$errCount = $errors.Count

Write-Host ""
Write-Host "=============================================================="
Write-Host "  New-DstSharePointSites complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Team sites in scope  : $total"
Write-Host "  Created              : $created"
Write-Host "  Already existed      : $skipped  (no change made)"
Write-Host "  Errors               : $errCount"
Write-Host ""
Write-Host "  Output folder: $outputDir"
Write-Host "    dst-sp-sites-created.csv    - creation log"
if ($errCount -gt 0) {
Write-Host "    dst-sp-sites-errors.csv     - sites that failed (investigate and re-run)"
}
Write-Host "    migrationwiz-line-items.csv  - Source Item / Destination Item paths for"
Write-Host "                                   MigrationWiz Quick Add"
Write-Host "=============================================================="
Write-Host ""
Write-Host "  NEXT STEPS:"
Write-Host "  1. Open [Client] SharePoint Admin Center and confirm the sites are visible:"
Write-Host "     https://[destination-tenant]-admin.sharepoint.com"
Write-Host "  2. In MigrationWiz, create a Document Project for each site (or one project"
Write-Host "     per site). Use migrationwiz-line-items.csv to populate Quick Add line items."
Write-Host "  3. Set source and destination endpoints:"
Write-Host "     Source    : https://[source-tenant].sharepoint.com  (Delegated, [Source Tenant] Tenant ID)"
Write-Host "     Destination: https://[destination-tenant].sharepoint.com"
Write-Host "                  (Delegated, [Client] Tenant ID, Region: Australia)"
Write-Host "  4. Run Verify Credentials before starting any migration pass."
Write-Host "  5. If any source library is NOT named 'Shared Documents', update the"
Write-Host "     SourceItem path in migrationwiz-line-items.csv before Quick Add."
Write-Host "=============================================================="

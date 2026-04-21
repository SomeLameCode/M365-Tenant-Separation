#Requires -Version 7.0

<#
.SYNOPSIS
    Enumerates document libraries on all sites in migration scope ([Source Tenant] source tenant).

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Reads .\input\SharepointSitesToMigrate.csv, filters to Team sites and Communication
    sites, then queries the [Source Tenant] tenant via Microsoft Graph to list every non-hidden
    document library on each site.

    This confirms the exact URL path name of each library before entering line items into
    BitTitan MigrationWiz. The display name you see in the SharePoint browser (e.g. "Documents")
    is NOT always the URL path name that MigrationWiz requires (e.g. "Shared Documents").
    This script shows both so you can use the correct value.

    Exports two files to .\output\<timestamp>\:
      - sharepoint-libraries.csv       full detail: site, library display name, URL path, flags
      - migrationwiz-source-items.csv  confirmed SourceItem paths ready for MigrationWiz Quick Add

.PARAMETER ListOnly
    Prints the sites that would be queried without connecting or making any Graph calls.

.NOTES
    Prerequisites:
      - PowerShell 7  (run as: pwsh, NOT powershell.exe)
      - Microsoft.Graph module
          Install-Module Microsoft.Graph -Scope CurrentUser -Force
      - [Source Tenant] Global Admin or SharePoint Admin credentials (delegated, interactive)

    Run (dry-run first):
      pwsh -ExecutionPolicy Bypass -File .\Get-SrcSharePointLibraries.ps1 -ListOnly

    Run (for real):
      pwsh -ExecutionPolicy Bypass -File .\Get-SrcSharePointLibraries.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the script directory.

    Reading the output:
      - LibraryDisplayName  : the name shown in the SharePoint UI (e.g. "Documents")
      - LibraryUrlPath      : the URL segment used in MigrationWiz (e.g. "Shared Documents")
      - MigrationWizSourceItem : ready-to-use path, e.g. sites/[SP-Site-1]/Shared Documents
      - MultipleLibraries   : TRUE if the site has more than one non-hidden document library;
                              review those sites manually before configuring MigrationWiz
#>

param(
    [switch]$ListOnly
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$srcHostname = '[source-tenant].sharepoint.com'
$srcRoot     = "https://$srcHostname"
$inputCsv     = Join-Path $PSScriptRoot 'input\SharepointSitesToMigrate.csv'

# System library display names to exclude even if Graph does not flag them as hidden.
# These appear on some sites and are not content libraries.
$systemLibraryNames = @(
    'Style Library',
    'Site Assets',
    'Form Templates',
    'Site Pages',
    'Preservation Hold Library'
)

# ---------------------------------------------------------------------------
# Ensure Microsoft.Graph module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Graph.Authentication -ListAvailable)) {
    Write-Host "Installing Microsoft.Graph module (this may take a few minutes)..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force
}

# ---------------------------------------------------------------------------
# Load and filter source CSV
# Strip UTF-8 BOM from first column header if present (common in SharePoint exports).
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    Write-Error "Input CSV not found: $inputCsv"
}

$rawContent   = (Get-Content -Path $inputCsv -Raw -Encoding UTF8).TrimStart([char]0xFEFF)
$allSites     = $rawContent | ConvertFrom-Csv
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
    Write-Host "LISTONLY - sites that would be queried (no sign-in, no changes):"
    Write-Host ""
    $n = 0
    foreach ($site in $sitesInScope) {
        $n++
        $slug = $site.URL.Split('/')[-1]
        Write-Host ("  [{0,2}] {1}" -f $n, $site.Site_name)
        Write-Host ("       Source : {0}" -f $site.URL)
        Write-Host ("       Type   : {0}" -f $site.Template)
        Write-Host ""
    }
    Write-Host "Re-run without -ListOnly to query these sites."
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
# Connect to Microsoft Graph - [Source Tenant] tenant (read-only)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Graph ([Source Tenant] tenant) - a URL and code will be displayed for sign-in..."
Write-Host "Sign in with your [Source Tenant] admin account."
Write-Host ""
Connect-MgGraph -Scopes 'Sites.Read.All' -NoWelcome -UseDeviceAuthentication

# ---------------------------------------------------------------------------
# Preflight: verify the Graph token is valid before entering the loop.
# If the user cancels the sign-in prompt, Connect-MgGraph returns without
# error but leaves no valid token. The first Invoke-MgGraphRequest then hangs
# indefinitely trying to silently re-authenticate. Fail fast here instead.
# ---------------------------------------------------------------------------
try {
    Invoke-MgGraphRequest -Method GET -Uri 'https://graph.microsoft.com/v1.0/me' `
        -ErrorAction Stop | Out-Null
    Write-Host "Graph connection verified OK."
    Write-Host ""
}
catch {
    Write-Error "Graph connection failed - did you complete the sign-in prompt?`n$_"
}

# ---------------------------------------------------------------------------
# Query each site for document libraries
# ---------------------------------------------------------------------------
$libRows   = [System.Collections.Generic.List[PSCustomObject]]::new()
$errorRows = [System.Collections.Generic.List[PSCustomObject]]::new()
$i         = 0
$total     = $sitesInScope.Count

foreach ($site in $sitesInScope) {
    $i++
    $slug     = $site.URL.Split('/')[-1]
    $siteName = $site.Site_name

    Write-Host "[$i/$total] $siteName  ($slug)"

    try {
        # -- Get Graph site object -------------------------------------------
        $graphSite = Invoke-MgGraphRequest -Method GET `
            -Uri "https://graph.microsoft.com/v1.0/sites/${srcHostname}:/sites/${slug}" `
            -ErrorAction Stop

        $siteId = $graphSite.id

        # -- Get all lists on the site ---------------------------------------
        $listsUri = "https://graph.microsoft.com/v1.0/sites/$siteId/lists" +
                    '?$select=displayName,name,webUrl,list'
        $listsResp = Invoke-MgGraphRequest -Method GET -Uri $listsUri -ErrorAction Stop
        $allLists  = $listsResp.value

        # -- Filter to non-hidden document libraries -------------------------
        $docLibs = $allLists | Where-Object {
            $_.list.template -eq 'documentLibrary' -and
            $_.list.hidden   -ne $true             -and
            $_.displayName   -notin $systemLibraryNames
        }

        $multipleLibs = @($docLibs).Count -gt 1

        foreach ($lib in $docLibs) {
            # webUrl: https://[source-tenant].sharepoint.com/sites/[SP-Site-1]/Shared%20Documents
            # Strip tenant root and URL-decode to get: sites/[SP-Site-1]/Shared Documents
            $relPath = [System.Uri]::UnescapeDataString(
                ($lib.webUrl -replace [regex]::Escape($srcRoot), '').TrimStart('/')
            )

            $mwizSource = $relPath  # e.g. sites/[SP-Site-1]/Shared Documents

            $libRows.Add([PSCustomObject]@{
                SiteName              = $siteName
                SiteSlug              = $slug
                LibraryDisplayName    = $lib.displayName
                LibraryUrlPath        = $relPath.Split('/')[-1]   # just the library segment
                MigrationWizSourceItem = $mwizSource
                MultipleLibraries     = $multipleLibs
            })

            $flag = if ($multipleLibs) { '  *** MULTIPLE LIBRARIES - review manually ***' } else { '' }
            Write-Host ("         Library: '{0}'  ->  MigrationWiz path: {1}{2}" -f `
                $lib.displayName, $mwizSource, $flag)
        }

        if (@($docLibs).Count -eq 0) {
            Write-Warning "  No non-hidden document libraries found on this site."
            $libRows.Add([PSCustomObject]@{
                SiteName               = $siteName
                SiteSlug               = $slug
                LibraryDisplayName     = '(none found)'
                LibraryUrlPath         = ''
                MigrationWizSourceItem = ''
                MultipleLibraries      = $false
            })
        }
    }
    catch {
        Write-Warning "  ERROR: $_"
        $errorRows.Add([PSCustomObject]@{
            SiteName     = $siteName
            SiteSlug     = $slug
            ErrorMessage = $_.Exception.Message
        })
    }

    Write-Host ""
}

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$libOut   = "$outputDir\sharepoint-libraries.csv"
$errorOut = "$outputDir\sharepoint-libraries-errors.csv"
$mwizOut  = "$outputDir\migrationwiz-source-items.csv"

$libRows   | Export-Csv -Path $libOut   -NoTypeInformation -Encoding UTF8
$errorRows | Export-Csv -Path $errorOut -NoTypeInformation -Encoding UTF8

# MigrationWiz source items - one row per library, only rows with a valid path
$libRows |
    Where-Object { $_.MigrationWizSourceItem -ne '' } |
    Select-Object SiteName, MigrationWizSourceItem |
    Export-Csv -Path $mwizOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$multiSites = @($libRows | Where-Object { $_.MultipleLibraries -eq $true } |
                Select-Object -ExpandProperty SiteName -Unique).Count
$errCount   = $errorRows.Count

Write-Host "=============================================================="
Write-Host "  Get-SrcSharePointLibraries complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Sites queried        : $total"
Write-Host "  Libraries found      : $($libRows.Count)"
Write-Host "  Sites with multiple  : $multiSites  (review manually if > 0)"
Write-Host "  Errors               : $errCount"
Write-Host ""
Write-Host "  Output folder: $outputDir"
Write-Host "    sharepoint-libraries.csv        full library detail"
if ($errCount -gt 0) {
Write-Host "    sharepoint-libraries-errors.csv sites that could not be queried"
}
Write-Host "    migrationwiz-source-items.csv   SourceItem paths for MigrationWiz Quick Add"
Write-Host "=============================================================="
Write-Host ""
Write-Host "  HOW TO READ THE OUTPUT:"
Write-Host "  - LibraryDisplayName  : name shown in the SharePoint UI (e.g. 'Documents')"
Write-Host "  - LibraryUrlPath      : URL segment MigrationWiz needs (e.g. 'Shared Documents')"
Write-Host "  - MigrationWizSourceItem : paste this directly into the Source Item field"
Write-Host "    in MigrationWiz Quick Add, e.g.: sites/[SP-Site-1]/Shared Documents"
Write-Host ""
Write-Host "  If MultipleLibraries = TRUE for any site, that site has more than one"
Write-Host "  document library. Decide which libraries to include before configuring"
Write-Host "  MigrationWiz - each library is a separate line item."
Write-Host "=============================================================="

#Requires -Version 5.1

<#
.SYNOPSIS
    Applies site-level permissions to the [Client] SharePoint destination sites.

.DESCRIPTION
    Phase 2 of the SharePoint permissions migration workflow.

    MAKES CHANGES to the [Client] SharePoint Online tenant. Run with -ListOnly first.

    Reads input\dst-sp-permissions-applied.csv (or a path supplied via -PermissionsCsv).
    Expected columns: SiteUrl, GroupName, GroupRole, SourceMember, DestMember, Status.
    Rows where DestMember is empty are skipped ([Source Tenant]-only or service accounts).
    SiteUrl and DestMember are used as-is -- no UPN mapping or URL remapping is performed.

    Per permission row:
      - Site Collection Administrators  : Set-SPOUser -IsSiteCollectionAdmin $true
      - Default SP groups (Owners/Members/Visitors) : Add-SPOUser -Group <name>
      - Custom groups : New-SPOSiteGroup if missing (Edit permission level), then Add-SPOUser

    The script is idempotent for Add-SPOUser -- adding an existing member does not fail.
    Set-SPOUser -IsSiteCollectionAdmin $true is also idempotent.

.PARAMETER PermissionsCsv
    Path to the permissions CSV. Defaults to input\dst-sp-permissions-applied.csv
    relative to the script directory.

.PARAMETER OwnerUpn
    [Client] admin UPN. Must hold Global Admin or SharePoint Admin in the [Client]
    tenant. Used to verify admin rights are retained after the run.
    Example: admin@[destination-tenant].onmicrosoft.com

.PARAMETER ListOnly
    Dry-run: print what would be applied without connecting or making any changes.

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell
          Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
      - SharePoint Admin or Global Admin credentials for the [Client] destination tenant

    Run (dry-run first):
      powershell.exe -ExecutionPolicy Bypass -File .\Set-DstSharePointPermissions.ps1 ``
          -OwnerUpn admin@[destination-tenant].onmicrosoft.com -ListOnly

    Run (for real):
      powershell.exe -ExecutionPolicy Bypass -File .\Set-DstSharePointPermissions.ps1 ``
          -OwnerUpn admin@[destination-tenant].onmicrosoft.com

    Override input CSV:
      powershell.exe -ExecutionPolicy Bypass -File .\Set-DstSharePointPermissions.ps1 ``
          -PermissionsCsv ".\path\to\other.csv" ``
          -OwnerUpn admin@[destination-tenant].onmicrosoft.com

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the script directory.
#>

param(
    [string]$PermissionsCsv = '',

    [Parameter(Mandatory)]
    [string]$OwnerUpn,

    [switch]$ListOnly
)

$ErrorActionPreference = 'Stop'

if (-not $PermissionsCsv) {
    $PermissionsCsv = Join-Path $PSScriptRoot 'input\dst-sp-permissions-applied.csv'
}

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$destAdminUrl  = 'https://[destination-tenant]-admin.sharepoint.com'

# ---------------------------------------------------------------------------
# Ensure Microsoft.Online.SharePoint.PowerShell is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Online.SharePoint.PowerShell -ListAvailable)) {
    Write-Host "Installing Microsoft.Online.SharePoint.PowerShell module..."
    Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
}
Import-Module Microsoft.Online.SharePoint.PowerShell -WarningAction SilentlyContinue

# ---------------------------------------------------------------------------
# Load and validate input CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $PermissionsCsv)) {
    Write-Error "Permissions CSV not found: $PermissionsCsv"
}
$rawContent = (Get-Content -Path $PermissionsCsv -Raw -Encoding UTF8).TrimStart([char]0xFEFF)
$permRows   = $rawContent | ConvertFrom-Csv

Write-Host ""
Write-Host "Input       : $PermissionsCsv"
Write-Host "Rows        : $($permRows.Count)"
Write-Host "Mode        : $(if ($ListOnly) { 'LISTONLY (no changes will be made)' } else { 'APPLY' })"
Write-Host ""

# ---------------------------------------------------------------------------
# Output folder (created even in ListOnly so the preview log is saved)
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path $PSScriptRoot "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "Output      : $outputDir"
Write-Host ""

# ---------------------------------------------------------------------------
# Connect to [Client] SPO (skip if ListOnly)
# ---------------------------------------------------------------------------
if (-not $ListOnly) {
    Write-Host "Connecting to [Client] SharePoint Online - a browser window will open for sign-in..."
    Connect-SPOService -Url $destAdminUrl
    Write-Host "SPO connected."
    Write-Host ""
}

# ---------------------------------------------------------------------------
# Helper: check whether a named SP group already exists on a site.
# ---------------------------------------------------------------------------
function Test-SPOGroupExists {
    param([string]$Site, [string]$GroupTitle)
    try {
        $found = Get-SPOSiteGroup -Site $Site -ErrorAction Stop |
                 Where-Object { $_.Title -ieq $GroupTitle }
        return ($null -ne $found)
    }
    catch { return $false }
}

# ---------------------------------------------------------------------------
# Process permission rows
# ---------------------------------------------------------------------------
$applyLog       = [System.Collections.Generic.List[PSCustomObject]]::new()
$seenSites      = [System.Collections.Generic.List[string]]::new()
$appliedCount   = 0
$skippedCount   = 0
$errorCount     = 0

$seenGroups = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

foreach ($row in $permRows) {
    $destUrl    = $row.SiteUrl
    $destMember = $row.DestMember

    # Section header per site (printed once per unique site)
    if (-not $seenSites.Contains($destUrl)) {
        $seenSites.Add($destUrl) | Out-Null
        Write-Host ""
        Write-Host "Site: $destUrl"
    }

    # Skip rows with no destination member ([Source Tenant]-only, service accounts, GUIDs)
    if ([string]::IsNullOrWhiteSpace($destMember)) {
        Write-Host "  [SKIP] $($row.GroupName) -- no [Client] destination user"
        $applyLog.Add([PSCustomObject]@{
            SiteUrl      = $destUrl
            GroupName    = $row.GroupName
            GroupRole    = $row.GroupRole
            SourceMember = $row.SourceMember
            DestMember   = ''
            Status       = 'Skipped-NoDstUsers'
        })
        $skippedCount++
        continue
    }

    Write-Host "  $($row.GroupName) ($($row.GroupRole)) -- $destMember"

    # ------------------------------------------------------------------
    # Site Collection Administrators
    # ------------------------------------------------------------------
    if ($row.GroupRole -eq 'Admin') {
        Write-Host "    SC Admin : $destMember"
        if ($ListOnly) {
            $applyLog.Add([PSCustomObject]@{
                SiteUrl      = $destUrl
                GroupName    = $row.GroupName
                GroupRole    = $row.GroupRole
                SourceMember = $row.SourceMember
                DestMember   = $destMember
                Status       = 'Skipped-ListOnly'
            })
            $skippedCount++
            continue
        }
        try {
            Set-SPOUser -Site $destUrl -LoginName $destMember -IsSiteCollectionAdmin $true | Out-Null
            $applyLog.Add([PSCustomObject]@{
                SiteUrl      = $destUrl
                GroupName    = $row.GroupName
                GroupRole    = $row.GroupRole
                SourceMember = $row.SourceMember
                DestMember   = $destMember
                Status       = 'Applied'
            })
            $appliedCount++
        }
        catch {
            Write-Warning "    ERROR setting SC Admin $destMember : $_"
            $applyLog.Add([PSCustomObject]@{
                SiteUrl      = $destUrl
                GroupName    = $row.GroupName
                GroupRole    = $row.GroupRole
                SourceMember = $row.SourceMember
                DestMember   = $destMember
                Status       = "Error: $($_.Exception.Message)"
            })
            $errorCount++
        }
        continue
    }

    # ------------------------------------------------------------------
    # SP group membership (default groups and custom groups)
    # ------------------------------------------------------------------
    $isDefaultGroup = $row.GroupName -imatch '(Owners|Members|Visitors)$'
    $groupKey       = "$destUrl|$($row.GroupName)"

    # Create custom group once per site+group combination
    if (-not $isDefaultGroup -and -not $seenGroups.Contains($groupKey)) {
        $seenGroups.Add($groupKey) | Out-Null
        if (-not $ListOnly) {
            if (-not (Test-SPOGroupExists -Site $destUrl -GroupTitle $row.GroupName)) {
                $permLevel = switch ($row.GroupRole) {
                    'Owner'   { 'Full Control' }
                    'Visitor' { 'Read'         }
                    default   { 'Edit'         }
                }
                try {
                    Write-Host "    Creating group '$($row.GroupName)' ($permLevel)"
                    New-SPOSiteGroup -Site $destUrl -Group $row.GroupName -PermissionLevels $permLevel | Out-Null
                }
                catch {
                    Write-Warning "    ERROR creating group '$($row.GroupName)' : $_"
                    # Log and continue -- Add-SPOUser will fail too but the error is captured there
                }
            }
        } else {
            if (-not (Test-SPOGroupExists -Site $destUrl -GroupTitle $row.GroupName)) {
                Write-Host "    Would create group '$($row.GroupName)'"
            }
        }
    }

    Write-Host "    Add '$destMember' -> $($row.GroupName)"
    if ($ListOnly) {
        $applyLog.Add([PSCustomObject]@{
            SiteUrl      = $destUrl
            GroupName    = $row.GroupName
            GroupRole    = $row.GroupRole
            SourceMember = $row.SourceMember
            DestMember   = $destMember
            Status       = 'Skipped-ListOnly'
        })
        $skippedCount++
        continue
    }
    try {
        Add-SPOUser -Site $destUrl -Group $row.GroupName -LoginName $destMember | Out-Null
        $applyLog.Add([PSCustomObject]@{
            SiteUrl      = $destUrl
            GroupName    = $row.GroupName
            GroupRole    = $row.GroupRole
            SourceMember = $row.SourceMember
            DestMember   = $destMember
            Status       = 'Applied'
        })
        $appliedCount++
    }
    catch {
        Write-Warning "    ERROR adding $destMember to '$($row.GroupName)' : $_"
        $applyLog.Add([PSCustomObject]@{
            SiteUrl      = $destUrl
            GroupName    = $row.GroupName
            GroupRole    = $row.GroupRole
            SourceMember = $row.SourceMember
            DestMember   = $destMember
            Status       = "Error: $($_.Exception.Message)"
        })
        $errorCount++
    }
}

# ---------------------------------------------------------------------------
# Disconnect (skip if ListOnly)
# ---------------------------------------------------------------------------
if (-not $ListOnly) {
    try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }
}

# ---------------------------------------------------------------------------
# Export apply log
# ---------------------------------------------------------------------------
$logOut = Join-Path $outputDir 'dst-sp-permissions-applied.csv'
$applyLog | Export-Csv -Path $logOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "=============================================================="
Write-Host "  Set-DstSharePointPermissions complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Sites processed  : $($seenSites.Count)"
Write-Host "  Permission rows  : $($permRows.Count)"
Write-Host ""
if ($ListOnly) {
Write-Host "  Mode             : LISTONLY -- no changes made"
Write-Host "  Entries previewed: $($applyLog.Count)"
} else {
Write-Host "  Applied          : $appliedCount"
Write-Host "  Skipped          : $skippedCount  ([Source Tenant]-only staff, no [Client] users in group)"
Write-Host "  Errors           : $errorCount"
}
Write-Host ""
Write-Host "  Output: $outputDir"
Write-Host "    dst-sp-permissions-applied.csv  -- full apply log (Status column)"
Write-Host ""
if (-not $ListOnly -and $errorCount -gt 0) {
Write-Host "  ACTION REQUIRED: $errorCount error(s) -- review dst-sp-permissions-applied.csv"
Write-Host "  Filter Status column for 'Error:' rows, investigate, and re-apply manually."
Write-Host ""
}
if (-not $ListOnly) {
Write-Host "  VERIFICATION:"
Write-Host "  1. Open [Client] SharePoint Admin Center:"
Write-Host "     https://[destination-tenant]-admin.sharepoint.com"
Write-Host "  2. For each site: Active sites -> select site -> Membership panel"
Write-Host "     Confirm Owners and Members are populated."
Write-Host "  3. Confirm $OwnerUpn remains Site Collection Admin:"
Write-Host "     Active sites -> select site -> Membership -> Site admins"
}
Write-Host "=============================================================="
Write-Host ""

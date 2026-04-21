#Requires -Version 7.0

<#
.SYNOPSIS
    Exports site-level permissions for the 13 [Client] in-scope SharePoint sites from the
    [Source Tenant] source tenant.

.DESCRIPTION
    Phase 1 of the SharePoint permissions migration workflow.

    READ-ONLY. Makes no changes to the source tenant.

    Reads ..\input\SharepointSitesToMigrate.csv (the confirmed in-scope site list) and
    for each site:
      - Exports Site Collection Administrators via SPO cmdlets
      - For M365 Group-connected (Teams) sites: resolves group owner/member lists to
        individual UPNs via Microsoft Graph. SPO-only enumeration returns Azure AD group
        GUIDs for Teams-connected sites -- Graph is required to resolve them to real users.
      - For Communication sites (no M365 group): enumerates SharePoint groups via SPO.

    Output: dst-site-permissions.csv
    Schema: SiteTitle, SiteUrl, GroupName, GroupRole, IsAdmin, DstMembers
            DstMembers is pipe-delimited "DisplayName (LoginName)" with individual UPNs.
            No GUIDs or group objects -- all entries are real user accounts.

    This output is the input for Set-DstSharePointPermissions.ps1 (Phase 2).

.NOTES
    Prerequisites:
      - PowerShell 7 (pwsh) -- required for Microsoft.Graph
      - Microsoft.Online.SharePoint.PowerShell
          Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
      - Microsoft.Graph modules (Groups + Users)
          Install-Module Microsoft.Graph -Scope CurrentUser -Force
      - SharePoint Admin or Global Admin credentials for the [Source Tenant] source tenant

    Run as (PowerShell 7 only):
      pwsh -ExecutionPolicy Bypass -File .\Get-SrcStarSitePermissions.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the script directory.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$adminUrl = 'https://[source-tenant]-admin.sharepoint.com'
$inputCsv = Join-Path $PSScriptRoot '..\input\SharepointSitesToMigrate.csv'

# SharePoint internal pseudo-groups to exclude (consistent with Get-SrcSharePointPermissions_v02.ps1)
$excludedGroupPatterns = @(
    'SharingLinks*',
    'Limited Access System Group*',
    'Style Resource Readers',
    'SharePointHome OrgLinks*'
)

function Test-GroupExcluded {
    param([string]$Name)
    foreach ($pattern in $excludedGroupPatterns) {
        if ($Name -ilike $pattern) { return $true }
    }
    return $false
}

# ---------------------------------------------------------------------------
# Ensure required modules are available
# ---------------------------------------------------------------------------
foreach ($mod in @('Microsoft.Online.SharePoint.PowerShell', 'Microsoft.Graph.Groups', 'Microsoft.Graph.Users')) {
    if (-not (Get-Module $mod -ListAvailable)) {
        # Microsoft.Graph.Groups and Microsoft.Graph.Users are submodules of Microsoft.Graph
        $installName = if ($mod -like 'Microsoft.Graph.*') { 'Microsoft.Graph' } else { $mod }
        Write-Host "Installing $installName ..."
        Install-Module $installName -Scope CurrentUser -Force
    }
}
# -UseWindowsPowerShell loads the SPO module via PS 5.1 compatibility layer.
# Required in PS 7 -- Connect-SPOService returns (400) Bad Request without it.
Import-Module Microsoft.Online.SharePoint.PowerShell -UseWindowsPowerShell -WarningAction SilentlyContinue
Import-Module Microsoft.Graph.Groups -WarningAction SilentlyContinue
Import-Module Microsoft.Graph.Users  -WarningAction SilentlyContinue

# ---------------------------------------------------------------------------
# Load and validate input CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    Write-Error "Input CSV not found: $inputCsv"
}
$rawContent = (Get-Content -Path $inputCsv -Raw -Encoding UTF8).TrimStart([char]0xFEFF)
$sites      = $rawContent | ConvertFrom-Csv

Write-Host ""
Write-Host "Input  : $inputCsv"
Write-Host "Sites  : $($sites.Count)"
Write-Host ""

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path $PSScriptRoot "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "Output : $outputDir"
Write-Host ""

# ---------------------------------------------------------------------------
# Connect to [Source Tenant] SPO and Microsoft Graph
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Source Tenant] SharePoint Online - a browser window will open for sign-in..."
Connect-SPOService -Url $adminUrl
Write-Host "SPO connected."
Write-Host ""

Write-Host "Connecting to Microsoft Graph - a URL and code will be displayed for sign-in..."
Connect-MgGraph -Scopes 'Group.Read.All', 'User.Read.All' -NoWelcome -UseDeviceAuthentication
Write-Host "Graph connected."
Write-Host ""

# ---------------------------------------------------------------------------
# Helper: resolve a directory object ID to "DisplayName (UPN)"
# Returns $null if the object is not a user (service principal, security group, etc.)
# ---------------------------------------------------------------------------
function Resolve-UserString {
    param([string]$ObjectId)
    try {
        $u = Get-MgUser -UserId $ObjectId `
                        -Property 'displayName,userPrincipalName' `
                        -ErrorAction Stop
        return "$($u.DisplayName) ($($u.UserPrincipalName))"
    }
    catch {
        return $null   # not a user object -- service principal or nested group
    }
}

# ---------------------------------------------------------------------------
# Enumerate permissions for each in-scope site
# ---------------------------------------------------------------------------
$results   = [System.Collections.Generic.List[PSCustomObject]]::new()
$errorRows = [System.Collections.Generic.List[PSCustomObject]]::new()
$i         = 0
$total     = $sites.Count

foreach ($site in $sites) {
    $i++
    $siteUrl   = $site.URL
    $siteTitle = $site.Site_name
    $hasGroup  = ($site.'Microsoft 365 group' -eq 'TRUE')

    Write-Host "[$i/$total] $siteTitle"
    Write-Host "           $siteUrl"

    try {
        # ------------------------------------------------------------------
        # Site Collection Administrators -- SPO, applies to all site types
        # ------------------------------------------------------------------
        $admins = Get-SPOUser -Site $siteUrl -ErrorAction Stop |
                  Where-Object { $_.IsSiteAdmin -eq $true }

        if ($admins) {
            $adminStrings = foreach ($u in $admins) {
                "$($u.DisplayName) ($($u.LoginName))"
            }
            $results.Add([PSCustomObject]@{
                SiteTitle   = $siteTitle
                SiteUrl     = $siteUrl
                GroupName   = 'Site Collection Administrators'
                GroupRole   = 'Admin'
                IsAdmin     = $true
                DstMembers = ($adminStrings -join ' | ')
            })
            Write-Host "           SC Admins : $($admins.Count)"
        }

        # ------------------------------------------------------------------
        # M365 Group-connected site (Teams) -- resolve members via Graph
        # ------------------------------------------------------------------
        if ($hasGroup) {
            # Derive the M365 Group via Graph using the URL slug as mailNickname.
            # Avoids Get-SPOSite -Detailed which hangs in the PS7 compatibility layer.
            $urlSlug    = ($siteUrl -split '/sites/', 2)[-1].TrimEnd('/')
            $foundGroup = Get-MgGroup -Filter "mailNickname eq '$urlSlug'" -ErrorAction SilentlyContinue
            $groupId    = if ($foundGroup) { $foundGroup.Id } else { $null }

            if (-not $groupId) {
                Write-Warning "  Could not locate M365 Group for slug '$urlSlug' -- falling back to SPO group enumeration"
                $hasGroup = $false   # fall through to SPO path below
            }
            else {
                # Owners
                $ownerObjs   = Get-MgGroupOwner  -GroupId $groupId -All -ErrorAction Stop
                $ownerStrings = @(foreach ($o in $ownerObjs) {
                    $s = Resolve-UserString -ObjectId $o.Id
                    if ($s) { $s }
                    else { Write-Host "           (skipping non-user owner object $($o.Id))" }
                })

                if ($ownerStrings.Count -gt 0) {
                    $results.Add([PSCustomObject]@{
                        SiteTitle   = $siteTitle
                        SiteUrl     = $siteUrl
                        GroupName   = "$siteTitle Owners"
                        GroupRole   = 'Owner'
                        IsAdmin     = $false
                        DstMembers = ($ownerStrings -join ' | ')
                    })
                    Write-Host "           Owners  : $($ownerStrings.Count)"
                }

                # Members (direct only -- nested groups not expanded)
                $memberObjs   = Get-MgGroupMember -GroupId $groupId -All -ErrorAction Stop
                $memberStrings = @(foreach ($m in $memberObjs) {
                    $s = Resolve-UserString -ObjectId $m.Id
                    if ($s) { $s }
                    else { Write-Host "           (skipping non-user member object $($m.Id))" }
                })

                if ($memberStrings.Count -gt 0) {
                    $results.Add([PSCustomObject]@{
                        SiteTitle   = $siteTitle
                        SiteUrl     = $siteUrl
                        GroupName   = "$siteTitle Members"
                        GroupRole   = 'Member'
                        IsAdmin     = $false
                        DstMembers = ($memberStrings -join ' | ')
                    })
                    Write-Host "           Members : $($memberStrings.Count)"
                }
            }
        }

        # ------------------------------------------------------------------
        # Communication site (no M365 group) -- enumerate SP groups via SPO
        # Re-used if $hasGroup was flipped to $false above due to empty GroupId.
        # ------------------------------------------------------------------
        if (-not $hasGroup) {
            $groups = Get-SPOSiteGroup -Site $siteUrl -ErrorAction Stop
            $groupCount = 0

            foreach ($group in $groups) {
                if (Test-GroupExcluded -Name $group.Title) { continue }

                $role = switch -Wildcard ($group.Title) {
                    '*Owner*'   { 'Owner'   }
                    '*Member*'  { 'Member'  }
                    '*Visitor*' { 'Visitor' }
                    default     { 'Custom'  }
                }

                $members = Get-SPOUser -Site $siteUrl -Group $group.Title -ErrorAction Stop

                if ($members) {
                    $memberStrings = foreach ($u in $members) {
                        "$($u.DisplayName) ($($u.LoginName))"
                    }
                    $results.Add([PSCustomObject]@{
                        SiteTitle   = $siteTitle
                        SiteUrl     = $siteUrl
                        GroupName   = $group.Title
                        GroupRole   = $role
                        IsAdmin     = $false
                        DstMembers = ($memberStrings -join ' | ')
                    })
                    $groupCount++
                }
            }
            Write-Host "           SP groups with members: $groupCount"
        }
    }
    catch {
        Write-Warning "  ERROR on $siteUrl : $_"
        $errorRows.Add([PSCustomObject]@{
            SiteTitle    = $siteTitle
            SiteUrl      = $siteUrl
            ErrorMessage = $_.Exception.Message
        })
    }

    Write-Host ""
}

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }
try { Disconnect-MgGraph    } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------
$permOut  = Join-Path $outputDir 'dst-site-permissions.csv'
$errorOut = Join-Path $outputDir 'dst-site-permissions-errors.csv'

$results   | Export-Csv -Path $permOut  -NoTypeInformation -Encoding UTF8
$errorRows | Export-Csv -Path $errorOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$processed = $total - $errorRows.Count

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Get-SrcStarSitePermissions complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Sites in scope  : $total"
Write-Host "  Sites processed : $processed"
Write-Host "  Sites errored   : $($errorRows.Count)"
Write-Host "  Permission rows : $($results.Count)  -> dst-site-permissions.csv"
Write-Host ""
Write-Host "  Output folder: $outputDir"
Write-Host "    dst-site-permissions.csv         -- input for Set-DstSharePointPermissions.ps1"
if ($errorRows.Count -gt 0) {
Write-Host "    dst-site-permissions-errors.csv  -- investigate and re-run failed sites"
}
Write-Host ""
Write-Host "  NEXT STEPS:"
Write-Host "  1. Review dst-site-permissions.csv -- confirm users listed are real [Client] accounts."
Write-Host "     [Client] users will have @[client-domain] UPNs in the source tenant."
Write-Host "  2. Run Set-DstSharePointPermissions.ps1 with -ListOnly to preview the apply run:"
Write-Host "     powershell.exe -File .\Set-DstSharePointPermissions.ps1 ``"
Write-Host "         -PermissionsCsv '.\output\$timestamp\dst-site-permissions.csv' ``"
Write-Host "         -OwnerUpn <dst-admin-upn> -ListOnly"
Write-Host "=============================================================="
Write-Host ""

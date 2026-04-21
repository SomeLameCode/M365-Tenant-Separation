#Requires -Version 7.0

<#
.SYNOPSIS
    READ ONLY - Exports all [Source Tenant] distribution groups and their
    full membership to CSV for recreation in [Client].

.DESCRIPTION
    Read-only export from the [Source Tenant] Exchange Online tenant.
    Produces two CSV files:

      [source-tenant]-distribution-groups-<timestamp>.csv
        One row per group. Captures all properties needed to recreate
        the group in [Client]: display name, alias, primary SMTP address,
        description, join/depart restrictions, external sender setting,
        GAL visibility, and owner.

      [source-tenant]-distribution-group-members-<timestamp>.csv
        One row per group/member combination (flat table). Captures
        member display name, primary SMTP address, and recipient type
        so that members can be mapped to their [Client] equivalents.

    These files are the input for Import-DstDistributionGroups.ps1.

.NOTES
    Prerequisites:
      - PowerShell 7+ (run as: pwsh)
      - ExchangeOnlineManagement module
        (Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force)
      - Global Admin or Exchange Admin role in [Source Tenant] tenant

    Run as (PowerShell 7, from repo root):
      pwsh -ExecutionPolicy Bypass -File .\src\m365\Get-SrcDistributionGroups.ps1
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$srcTenantId = '[source-tenant-domain]'

# ---------------------------------------------------------------------------
# Ensure ExchangeOnlineManagement module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module ExchangeOnlineManagement -ListAvailable)) {
    Write-Host "Installing ExchangeOnlineManagement module..."
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force -AllowClobber
}
Import-Module ExchangeOnlineManagement -ErrorAction Stop

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "src\output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Connect to [Source Tenant] Exchange Online - device code flow
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Source Tenant] Exchange Online..."
Write-Host "Sign in with your [Source Tenant] Global Admin or Exchange Admin account.`n"
Connect-ExchangeOnline -Device -ShowBanner:$false -DelegatedOrganization $srcTenantId

# ---------------------------------------------------------------------------
# Export distribution groups
# ---------------------------------------------------------------------------
Write-Host "Retrieving distribution groups..."
$groups = Get-DistributionGroup -ResultSize Unlimited | Sort-Object DisplayName
Write-Host "Found $($groups.Count) distribution groups.`n"

$groupRows  = [System.Collections.Generic.List[PSCustomObject]]::new()
$memberRows = [System.Collections.Generic.List[PSCustomObject]]::new()
$i = 0

foreach ($grp in $groups) {
    $i++
    Write-Host "[$i/$($groups.Count)] $($grp.DisplayName)" -NoNewline

    # Flatten ManagedBy to a semicolon-delimited string
    $managedBy = ($grp.ManagedBy | ForEach-Object { $_.ToString() }) -join ';'

    $groupRows.Add([PSCustomObject]@{
        DisplayName                    = $grp.DisplayName
        Alias                          = $grp.Alias
        PrimarySmtpAddress             = $grp.PrimarySmtpAddress
        Description                    = $grp.Description
        MemberJoinRestriction          = $grp.MemberJoinRestriction
        MemberDepartRestriction        = $grp.MemberDepartRestriction
        RequireSenderAuthentication    = $grp.RequireSenderAuthenticationEnabled
        HiddenFromAddressListsEnabled  = $grp.HiddenFromAddressListsEnabled
        ManagedBy                      = $managedBy
    })

    # Retrieve members
    try {
        $members = Get-DistributionGroupMember -Identity $grp.Alias -ResultSize Unlimited -ErrorAction Stop

        foreach ($mbr in $members) {
            $memberRows.Add([PSCustomObject]@{
                GroupAlias             = $grp.Alias
                GroupPrimarySmtp       = $grp.PrimarySmtpAddress
                MemberDisplayName      = $mbr.DisplayName
                MemberPrimarySmtp      = $mbr.PrimarySmtpAddress
                MemberRecipientType    = $mbr.RecipientType
            })
        }
        Write-Host " - $($members.Count) member(s)" -ForegroundColor Green
    }
    catch {
        Write-Host " - WARNING: could not retrieve members" -ForegroundColor Yellow
        Write-Warning "  $($_.Exception.Message)"
    }
}

# ---------------------------------------------------------------------------
# Export to CSV
# ---------------------------------------------------------------------------
$groupsCsv  = "$outputDir\[source-tenant]-distribution-groups-$timestamp.csv"
$membersCsv = "$outputDir\[source-tenant]-distribution-group-members-$timestamp.csv"

$groupRows  | Export-Csv -Path $groupsCsv  -NoTypeInformation -Encoding UTF8
$memberRows | Export-Csv -Path $membersCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch { }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Get-SrcDistributionGroups complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Groups exported  : $($groupRows.Count)"
Write-Host "  Members exported : $($memberRows.Count)"
Write-Host "  Groups CSV       : $groupsCsv"
Write-Host "  Members CSV      : $membersCsv"
Write-Host ""
Write-Host "  Next step: run Import-DstDistributionGroups.ps1"
Write-Host "  Pass both CSV paths as input parameters."
Write-Host "=============================================================="

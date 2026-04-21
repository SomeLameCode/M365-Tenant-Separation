#Requires -Version 7.0

<#
.SYNOPSIS
    MAKES CHANGES - Recreates [Source Tenant] distribution groups in the
    [Client] Exchange Online tenant.

.DESCRIPTION
    MAKES CHANGES to the [Client] tenant. Run with care.

    Reads the two CSV files produced by Get-SrcDistributionGroups.ps1 and
    for each distribution group:
      1. Creates the group in [Client] with a @[client-domain]
         primary SMTP address (same alias, domain substituted).
      2. Adds each member whose primary SMTP address can be resolved in
         [Client]. Members not found ([Source Tenant]-only accounts) are logged
         as skipped -- they cannot be added to a [Client] group.

    Idempotent: groups that already exist are skipped (not overwritten).
    Safe to re-run after partial failures.

    Member address mapping:
      @[source-tenant-domain]         ->  @[client-domain]
      @[source-tenant].onmicrosoft.com ->  @[client-domain]
      All other domains             ->  used as-is (external contacts)

    Output files written to .\src\output\<timestamp>\:
      dst-distribution-groups-results-<timestamp>.csv  (one row per group)
      dst-distribution-group-members-results-<timestamp>.csv (one row per member attempt)

.PARAMETER GroupsCsv
    Path to [source-tenant]-distribution-groups-<timestamp>.csv produced by
    Get-SrcDistributionGroups.ps1.

.PARAMETER MembersCsv
    Path to [source-tenant]-distribution-group-members-<timestamp>.csv produced by
    Get-SrcDistributionGroups.ps1.

.EXAMPLE
    pwsh -ExecutionPolicy Bypass -File .\src\m365\Import-DstDistributionGroups.ps1 `
         -GroupsCsv  .\src\output\20260402-120000\[source-tenant]-distribution-groups-20260402-120000.csv `
         -MembersCsv .\src\output\20260402-120000\[source-tenant]-distribution-group-members-20260402-120000.csv

.NOTES
    Prerequisites:
      - PowerShell 7+ (run as: pwsh)
      - ExchangeOnlineManagement module
        (Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force)
      - Global Admin or Exchange Admin role in [Client] tenant

    Run Get-SrcDistributionGroups.ps1 first to produce the input CSVs.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string] $GroupsCsv,

    [Parameter(Mandatory)]
    [string] $MembersCsv
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$dstTenantId  = '[destination-tenant].onmicrosoft.com'
$dstDomain    = '[client-domain]'
$srcWomsDomain = '[source-tenant].onmicrosoft.com'
$srcDomain    = '[source-tenant-domain]'

# ---------------------------------------------------------------------------
# Helper: map a [Source Tenant] SMTP address to its [Client] equivalent
# ---------------------------------------------------------------------------
function ConvertTo-DstAddress {
    param ([string] $SrcAddress)
    if ($SrcAddress -match "@$srcDomain$" -or $SrcAddress -match "@$srcWomsDomain$") {
        $alias = $SrcAddress.Split('@')[0]
        return "$alias@$dstDomain"
    }
    # External address or already a [Client] address - use as-is
    return $SrcAddress
}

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
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Load input CSVs
# ---------------------------------------------------------------------------
foreach ($path in @($GroupsCsv, $MembersCsv)) {
    if (-not (Test-Path $path)) {
        Write-Error "Input file not found: $path"
    }
}

$groups  = Import-Csv $GroupsCsv
$members = Import-Csv $MembersCsv

# Index members by GroupAlias for fast lookup
$memberIndex = @{}
foreach ($mbr in $members) {
    if (-not $memberIndex.ContainsKey($mbr.GroupAlias)) {
        $memberIndex[$mbr.GroupAlias] = [System.Collections.Generic.List[PSCustomObject]]::new()
    }
    $memberIndex[$mbr.GroupAlias].Add($mbr)
}

Write-Host "Loaded $($groups.Count) groups and $($members.Count) member rows.`n"

# ---------------------------------------------------------------------------
# Connect to [Client] Exchange Online - device code flow
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Client] Exchange Online..."
Write-Host "Sign in with your [Client] Global Admin or Exchange Admin account.`n"
Connect-ExchangeOnline -Device -ShowBanner:$false -DelegatedOrganization $dstTenantId

# ---------------------------------------------------------------------------
# Create groups and add members
# ---------------------------------------------------------------------------
$groupResults  = [System.Collections.Generic.List[PSCustomObject]]::new()
$memberResults = [System.Collections.Generic.List[PSCustomObject]]::new()

$countCreated  = 0
$countSkipped  = 0
$countError    = 0
$total         = $groups.Count
$i             = 0

foreach ($grp in $groups) {
    $i++
    $dstAlias  = $grp.Alias
    $dstSmtp   = "$dstAlias@$dstDomain"
    $groupAction = ''
    $groupError  = ''

    Write-Host "[$i/$total] $($grp.DisplayName) -> $dstSmtp" -NoNewline

    try {
        # Check if group already exists
        $existing = Get-DistributionGroup -Identity $dstSmtp -ErrorAction SilentlyContinue

        if ($existing) {
            Write-Host " - Already exists (skipped)" -ForegroundColor Cyan
            $groupAction = 'Skipped'
            $countSkipped++
        }
        else {
            # Build New-DistributionGroup parameters
            $newParams = @{
                Name                              = $grp.DisplayName
                Alias                             = $dstAlias
                PrimarySmtpAddress                = $dstSmtp
                MemberJoinRestriction             = $grp.MemberJoinRestriction
                MemberDepartRestriction           = $grp.MemberDepartRestriction
                RequireSenderAuthenticationEnabled = [bool]::Parse($grp.RequireSenderAuthentication)
                ErrorAction                       = 'Stop'
            }

            if ($grp.Description) {
                $newParams['Notes'] = $grp.Description
            }

            New-DistributionGroup @newParams | Out-Null

            # HiddenFromAddressListsEnabled is not a New-DistributionGroup parameter -- apply via Set
            Set-DistributionGroup -Identity $dstSmtp `
                -HiddenFromAddressListsEnabled ([bool]::Parse($grp.HiddenFromAddressListsEnabled)) `
                -ErrorAction Stop

            Write-Host " - Created" -ForegroundColor Green
            $groupAction = 'Created'
            $countCreated++
        }
    }
    catch {
        Write-Host " - ERROR" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $groupAction = 'Error'
        $groupError  = $_.Exception.Message
        $countError++

        $groupResults.Add([PSCustomObject]@{
            DisplayName        = $grp.DisplayName
            Alias              = $dstAlias
            DstSmtpAddress    = $dstSmtp
            Action             = $groupAction
            Error              = $groupError
        })
        continue
    }

    $groupResults.Add([PSCustomObject]@{
        DisplayName        = $grp.DisplayName
        Alias              = $dstAlias
        DstSmtpAddress    = $dstSmtp
        Action             = $groupAction
        Error              = $groupError
    })

    # Add members (only for newly created groups or always if already existed)
    $grpMembers = if ($memberIndex.ContainsKey($grp.Alias)) { $memberIndex[$grp.Alias] } else { @() }

    foreach ($mbr in $grpMembers) {
        $dstMemberAddr = ConvertTo-DstAddress -SrcAddress $mbr.MemberPrimarySmtp
        $memberAction   = ''
        $memberError    = ''

        try {
            # Verify recipient exists in [Client] before adding
            $recipient = Get-Recipient -Identity $dstMemberAddr -ErrorAction SilentlyContinue

            if (-not $recipient) {
                $memberAction = 'Skipped-NotFound'
                Write-Host "    SKIP $($mbr.MemberDisplayName) ($dstMemberAddr) - not found in [Client]" -ForegroundColor Yellow
            }
            else {
                Add-DistributionGroupMember -Identity $dstSmtp -Member $dstMemberAddr -ErrorAction Stop
                $memberAction = 'Added'
            }
        }
        catch {
            # MemberAlreadyExists is safe to ignore on re-runs
            if ($_.Exception.Message -match 'already a member') {
                $memberAction = 'AlreadyMember'
            }
            else {
                $memberAction = 'Error'
                $memberError  = $_.Exception.Message
                Write-Warning "    ERROR adding $dstMemberAddr : $memberError"
            }
        }

        $memberResults.Add([PSCustomObject]@{
            GroupAlias          = $dstAlias
            GroupSmtpAddress    = $dstSmtp
            SrcMemberSmtp      = $mbr.MemberPrimarySmtp
            DstMemberSmtp      = $dstMemberAddr
            MemberDisplayName   = $mbr.MemberDisplayName
            MemberRecipientType = $mbr.MemberRecipientType
            Action              = $memberAction
            Error               = $memberError
        })
    }
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$groupResultsCsv  = "$outputDir\dst-distribution-groups-results-$timestamp.csv"
$memberResultsCsv = "$outputDir\dst-distribution-group-members-results-$timestamp.csv"

$groupResults  | Export-Csv -Path $groupResultsCsv  -NoTypeInformation -Encoding UTF8
$memberResults | Export-Csv -Path $memberResultsCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch { }

$membersAdded   = ($memberResults | Where-Object { $_.Action -eq 'Added' }).Count
$membersSkipped = ($memberResults | Where-Object { $_.Action -eq 'Skipped-NotFound' }).Count
$membersError   = ($memberResults | Where-Object { $_.Action -eq 'Error' }).Count

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Import-DstDistributionGroups complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Groups processed  : $total"
Write-Host "    Created         : $countCreated" -ForegroundColor Green
Write-Host "    Already existed : $countSkipped" -ForegroundColor Cyan
if ($countError -gt 0) {
    Write-Host "    Errors          : $countError" -ForegroundColor Red
} else {
    Write-Host "    Errors          : 0"
}
Write-Host ""
Write-Host "  Members"
Write-Host "    Added           : $membersAdded" -ForegroundColor Green
Write-Host "    Not in [Client]     : $membersSkipped" -ForegroundColor Yellow
if ($membersError -gt 0) {
    Write-Host "    Errors          : $membersError" -ForegroundColor Red
} else {
    Write-Host "    Errors          : 0"
}
Write-Host ""
if ($membersSkipped -gt 0) {
    Write-Host "  NOTE: $membersSkipped member(s) skipped -- not found in [Client]." -ForegroundColor Yellow
    Write-Host "  These are [Source Tenant]-only accounts that were not migrated." -ForegroundColor Yellow
    Write-Host "  Review the members results CSV to determine if any action is needed." -ForegroundColor Yellow
    Write-Host ""
}
Write-Host "  Group results CSV  : $groupResultsCsv"
Write-Host "  Member results CSV : $memberResultsCsv"
Write-Host "=============================================================="

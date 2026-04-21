<#
.SYNOPSIS
    MAKES CHANGES - Hides migrated [Client] users from the [Source Tenant] GAL and sets
    forwarding to their new [client-domain] addresses via Active Directory.

.DESCRIPTION
    MAKES CHANGES to [Source Tenant] Active Directory. Run with care.

    [Source Tenant] uses AD Connect (hybrid). Exchange Online rejects direct Set-Mailbox
    calls on synced objects. Changes must be made in on-premises AD and
    replicate to Exchange Online via the next AD Connect sync cycle (~30 min).

    For each user in the input file the script:
      1. Sets msExchHideFromAddressLists = $true
         so the old @[source-tenant-domain] address no longer appears in the
         [Source Tenant] Global Address List after the next AD Connect sync.
      2. Sets msExchGenericForwardingAddress to SMTP:<alias>@[client-domain]
         and deliverAndRedirect = $false so mail is forwarded to the user's
         new [Client] address and NOT kept in the [Source Tenant] mailbox.

    Only the users listed in the input file are modified.

    Identity used for each AD user: the alias (left of @) from the input UPN,
    matched against sAMAccountName.

    Output files written to .\src\output\<timestamp>\:
      [source-tenant]-gal-hide-forward-<timestamp>.csv

.NOTES
    Prerequisites:
      - Run on a domain-joined machine in the [Source Tenant] domain
      - Active Directory module (RSAT):
        Add-WindowsCapability -Online -Name Rsat.ActiveDirectory.DS-LDS.Tools~~~~[IP-REDACTED]
      - Account with permission to write Exchange attributes in AD
        (Domain Admin or delegated Exchange attribute write rights)

    Input file:
      .\input\users-hide-gal.txt
      One [Source Tenant] UPN per line (e.g. user@[source-tenant].onmicrosoft.com).
      Blank lines and lines starting with # are skipped.

    After running:
      Wait for the next AD Connect sync cycle (~30 min) or trigger manually:
      Start-ADSyncSyncCycle -PolicyType Delta  (run on the AD Connect server)

    Run as (Windows PowerShell 5.1 or PowerShell 7):
      powershell -ExecutionPolicy Bypass -File .\src\m365\Set-SrcGalHideAndForward.ps1
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$inputFile  = '.\input\users-hide-gal.txt'
$dstDomain = '[client-domain]'

# ---------------------------------------------------------------------------
# Ensure ActiveDirectory module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module ActiveDirectory -ListAvailable)) {
    Write-Error "ActiveDirectory module not found.`nInstall RSAT: Add-WindowsCapability -Online -Name Rsat.ActiveDirectory.DS-LDS.Tools~~~~[IP-REDACTED]"
}
Import-Module ActiveDirectory -ErrorAction Stop

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "src\output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Load input file
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputFile)) {
    Write-Error "Input file not found: $inputFile`nVerify the path and re-run."
}
# Read lines; skip blank lines and comment lines (starting with #)
$upnList = Get-Content $inputFile | Where-Object { $_ -notmatch '^\s*$' -and $_ -notmatch '^\s*#' }
Write-Host "Loaded $($upnList.Count) users from $inputFile`n"
Write-Host "NOTE: Changes replicate to Exchange Online after the next AD Connect sync (~30 min).`n"

# ---------------------------------------------------------------------------
# Apply hide-from-GAL and forwarding to each in-scope AD user
# ---------------------------------------------------------------------------
$results         = [System.Collections.Generic.List[PSCustomObject]]::new()
$countApplied    = 0
$countAlready    = 0
$countError      = 0
$total           = $upnList.Count
$i               = 0

foreach ($srcUpn in $upnList) {
    $i++
    $alias       = $srcUpn.Split('@')[0]
    $dstAddress = "SMTP:$alias@$dstDomain"

    $hiddenBefore  = ''
    $forwardBefore = ''
    $action        = ''
    $errorMsg      = ''

    Write-Host "[$i/$total] $alias ($srcUpn)" -NoNewline

    try {
        $adUser = Get-ADUser -Identity $alias `
            -Properties msExchHideFromAddressLists, msExchGenericForwardingAddress, deliverAndRedirect `
            -ErrorAction Stop

        $hiddenBefore  = if ($null -ne $adUser.msExchHideFromAddressLists) { $adUser.msExchHideFromAddressLists.ToString() } else { '(not set)' }
        $forwardBefore = if ($adUser.msExchGenericForwardingAddress) { $adUser.msExchGenericForwardingAddress } else { '(none)' }

        $alreadyHidden    = $adUser.msExchHideFromAddressLists -eq $true
        $alreadyForwarded = $adUser.msExchGenericForwardingAddress -eq $dstAddress

        if ($alreadyHidden -and $alreadyForwarded) {
            Write-Host " - Already configured" -ForegroundColor Cyan
            $action = 'AlreadyConfigured'
            $countAlready++
        }
        else {
            Set-ADUser -Identity $alias -Replace @{
                msExchHideFromAddressLists     = $true
                msExchGenericForwardingAddress = $dstAddress
                deliverAndRedirect             = $false
            } -ErrorAction Stop

            Write-Host " - Applied  (hidden=$hiddenBefore, forward=$forwardBefore)" -ForegroundColor Green
            $action = 'Applied'
            $countApplied++
        }
    }
    catch {
        Write-Host " - ERROR" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $action   = 'Error'
        $errorMsg = $_.Exception.Message
        $countError++
    }

    $results.Add([PSCustomObject]@{
        SrcUPN               = $srcUpn
        Alias                 = $alias
        DstForwardAddress    = "$alias@$dstDomain"
        HiddenFromGALBefore   = $hiddenBefore
        ForwardingBefore      = $forwardBefore
        Action                = $action
        Error                 = $errorMsg
    })
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\[source-tenant]-gal-hide-forward-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Summarise
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "=============================================================="
Write-Host "  Set-SrcGalHideAndForward complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Users processed       : $total"
Write-Host "    Applied             : $countApplied" -ForegroundColor Green
Write-Host "    Already configured  : $countAlready" -ForegroundColor Cyan
if ($countError -gt 0) {
    Write-Host "    Errors              : $countError" -ForegroundColor Red
    Write-Host ""
    Write-Host "  WARNING: $countError user(s) failed. Check the Error column." -ForegroundColor Red
} else {
    Write-Host "    Errors              : 0"
    Write-Host ""
    Write-Host "  All in-scope users updated in AD." -ForegroundColor Green
    Write-Host "  Wait for AD Connect sync (~30 min) then verify in Exchange Online." -ForegroundColor Green
}
Write-Host "  Results CSV           : $resultCsv"
Write-Host "=============================================================="

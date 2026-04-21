#Requires -Version 7.0

<#
.SYNOPSIS
    Enables any disabled [Client] user accounts. Already-enabled accounts are left untouched.

.DESCRIPTION
    MAKES CHANGES to the [Client] tenant. Run with care.

    Reads the in-scope user list and checks each account's AccountEnabled state via
    Microsoft Graph. Accounts that are disabled (AccountEnabled = false) are enabled.
    Accounts that are already enabled are skipped without modification.

    Typical use case: users were imported with AccountEnabled = FALSE. As each user is
    ready to onboard, run this script to enable their account so they can sign in and
    trigger the MFA registration campaign.

    Output files written to .\output\<timestamp>\:
      - dst-users-account-enabled-<timestamp>.csv  -- one row per user with action taken

.NOTES
    Prerequisites:
      - PowerShell 7+ (run as: pwsh)
      - Microsoft.Graph module
        (Install-Module Microsoft.Graph -Scope CurrentUser -Force)
      - Global Administrator or User Administrator role in [Client] tenant

    Graph scopes required:
      - User.ReadWrite.All

    Input file:
      .\input\dst-users-import_v02.csv
      Must contain UserPrincipalName and DisplayName columns.

    Run as (PowerShell 7):
      pwsh -ExecutionPolicy Bypass -File .\src\Set-DstUsersAccountEnabled.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$inputCsv = '.\input\dst-users-import_v02.csv'

# ---------------------------------------------------------------------------
# Ensure Microsoft.Graph.Users module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Graph.Users -ListAvailable)) {
    Write-Host "Installing Microsoft.Graph module..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force -AllowClobber
}
Import-Module Microsoft.Graph.Users -ErrorAction Stop

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Load input CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    Write-Error "Input CSV not found: $inputCsv`nVerify the path and re-run."
}
$users = Import-Csv $inputCsv
Write-Host "Loaded $($users.Count) users from $inputCsv`n"

# ---------------------------------------------------------------------------
# Connect to Microsoft Graph ([Client] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Graph - a URL and code will be displayed for sign-in..."
Connect-MgGraph -Scopes 'User.ReadWrite.All' -NoWelcome -UseDeviceAuthentication

# ---------------------------------------------------------------------------
# Check and enable each user
# ---------------------------------------------------------------------------
$results         = [System.Collections.Generic.List[PSCustomObject]]::new()
$countEnabled    = 0
$countAlready    = 0
$countError      = 0
$total           = $users.Count
$i               = 0

foreach ($user in $users) {
    $i++
    $upn  = $user.UserPrincipalName
    $name = $user.DisplayName

    Write-Host "[$i/$total] $name ($upn)" -NoNewline

    $prevState = ''
    $action    = ''
    $errorMsg  = ''

    try {
        $mgUser = Get-MgUser -UserId $upn -Property 'AccountEnabled,DisplayName' -ErrorAction Stop
        $prevState = if ($mgUser.AccountEnabled) { 'Enabled' } else { 'Disabled' }

        if ($mgUser.AccountEnabled -eq $false) {
            Update-MgUser -UserId $upn -BodyParameter @{ accountEnabled = $true } -ErrorAction Stop
            Write-Host " - Enabled" -ForegroundColor Green
            $action = 'Enabled'
            $countEnabled++
        }
        else {
            Write-Host " - Already enabled" -ForegroundColor Cyan
            $action = 'AlreadyEnabled'
            $countAlready++
        }
    }
    catch {
        Write-Host " - ERROR" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $action    = 'Error'
        $errorMsg  = $_.Exception.Message
        $countError++
    }

    $results.Add([PSCustomObject]@{
        DisplayName       = $name
        UserPrincipalName = $upn
        PreviousState     = $prevState
        Action            = $action
        Error             = $errorMsg
    })
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\dst-users-account-enabled-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Set-DstUsersAccountEnabled complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Input file        : $inputCsv"
Write-Host "  Users processed   : $total"
Write-Host "    Enabled now     : $countEnabled" -ForegroundColor Green
Write-Host "    Already enabled : $countAlready"
if ($countError -gt 0) {
    Write-Host "    Errors          : $countError" -ForegroundColor Red
} else {
    Write-Host "    Errors          : $countError"
}
Write-Host "  Output folder     : $outputDir"
Write-Host "  Results CSV       : $resultCsv"
Write-Host "=============================================================="

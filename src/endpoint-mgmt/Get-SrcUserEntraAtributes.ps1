#Requires -Version 7.0

<#
.SYNOPSIS
    Exports Entra ID attributes for a defined list of in-scope users.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Reads UPNs from .\input\users.txt and exports 19 Entra ID attributes per user
    to .\output\<timestamp>\entra-user-attributes.csv.

    Any UPN that cannot be resolved is logged to the console and included in the
    summary — the script continues processing the remaining users.

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph.Users module  (Install-Module Microsoft.Graph -Scope CurrentUser -Force)
      - User.Read.All permission (Global Admin or User Administrator)

    Run as:
      .\Get-SrcUserEntraAtributes.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

[CmdletBinding()]
param (
    # Optional: supply the [Source Tenant] tenant domain or GUID to avoid reusing a cached
    # session from a different tenant (e.g. '[source-tenant-domain]').
    [Parameter()]
    [string] $TenantId = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Ensure Microsoft.Graph.Users module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Graph.Users -ListAvailable)) {
    Write-Host "Installing Microsoft.Graph module (this may take a moment)..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force
}
Import-Module Microsoft.Graph.Users

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir   = Join-Path (Get-Location) "output\$timestamp"
$outputCsv   = Join-Path $outputDir 'entra-user-attributes.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Connect to Microsoft Graph (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Graph — a URL and code will be displayed for sign-in..."
# UseDeviceAuthentication is intentionally omitted.
# The DeviceCodeCredential SDK bug causes token renewal to fail on the first
# subsequent API call, throwing "Object reference not set to an instance of an
# object". Browser-based interactive auth is reliable. TenantId scopes the
# sign-in to the [Source Tenant] source tenant.
$connectParams = @{ Scopes = 'User.Read.All'; NoWelcome = $true }
$resolvedTenant = if (-not [string]::IsNullOrWhiteSpace($TenantId)) { $TenantId } else { '[source-tenant-domain]' }
$connectParams['TenantId'] = $resolvedTenant
Write-Host "Scoping sign-in to tenant: $resolvedTenant"
Connect-MgGraph @connectParams

# Verify the session is authenticated before proceeding
$mgContext = Get-MgContext
if (-not $mgContext -or -not $mgContext.Account) {
    throw "Authentication failed or was not completed. Please re-run the script and sign in when prompted."
}
Write-Host "Connected as: $($mgContext.Account)`n"

# ---------------------------------------------------------------------------
# Read user list (skip header line)
# ---------------------------------------------------------------------------
$userListFile = Join-Path $PSScriptRoot 'input\users0401.txt'
$userUPNs = @(Get-Content -Path $userListFile |
    Select-Object -Skip 1 |
    Where-Object { $_.Trim() -ne '' })

Write-Host "Processing $($userUPNs.Count) users from $userListFile`n"

# ---------------------------------------------------------------------------
# Attributes to retrieve from Graph
# ---------------------------------------------------------------------------
$graphProperties = @(
    'UserPrincipalName', 'DisplayName', 'MailNickname',
    'GivenName', 'Surname', 'JobTitle', 'Department',
    'CompanyName', 'OfficeLocation', 'BusinessPhones',
    'MobilePhone', 'StreetAddress', 'City', 'State',
    'PostalCode', 'Country', 'AccountEnabled',
    'UsageLocation', 'PreferredLanguage'
) -join ','

# ---------------------------------------------------------------------------
# Query Entra ID per user
# ---------------------------------------------------------------------------
$exportData = [System.Collections.Generic.List[PSCustomObject]]::new()
$failedUPNs = [System.Collections.Generic.List[string]]::new()

foreach ($upn in $userUPNs) {
    try {
        $user = Get-MgUser -UserId $upn.Trim() -Property $graphProperties -ErrorAction Stop

        $exportData.Add([PSCustomObject]@{
            UserPrincipalName = $user.UserPrincipalName
            DisplayName       = $user.DisplayName
            MailNickname      = $user.MailNickname
            GivenName         = $user.GivenName
            Surname           = $user.Surname
            JobTitle          = $user.JobTitle
            Department        = $user.Department
            CompanyName       = $user.CompanyName
            OfficeLocation    = $user.OfficeLocation
            BusinessPhone     = $user.BusinessPhones -join ';'
            MobilePhone       = $user.MobilePhone
            StreetAddress     = $user.StreetAddress
            City              = $user.City
            State             = $user.State
            PostalCode        = $user.PostalCode
            Country           = $user.Country
            AccountEnabled    = $user.AccountEnabled
            UsageLocation     = $user.UsageLocation
            PreferredLanguage = $user.PreferredLanguage
        })
    }
    catch {
        Write-Warning "  Could not retrieve user: $upn — $($_.Exception.Message)"
        $failedUPNs.Add($upn)
    }
}

# ---------------------------------------------------------------------------
# Export to CSV
# ---------------------------------------------------------------------------
$exportData | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8
Write-Host "  -> $($exportData.Count) users written to entra-user-attributes.csv"

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

Write-Host @"

==============================================================
  Export complete — $timestamp
==============================================================
  Users exported   : $($exportData.Count)
  Users not found  : $($failedUPNs.Count)$(if ($failedUPNs.Count -gt 0) { "`n  Failed UPNs      : $($failedUPNs -join ', ')" })

  Output folder: $outputDir
==============================================================
"@

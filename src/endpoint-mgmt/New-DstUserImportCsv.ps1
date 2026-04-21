#Requires -Version 7.0

<#
.SYNOPSIS
    Transforms the [Source Tenant] Entra ID export into an import-ready CSV for the [Client] tenant.

.DESCRIPTION
    READ-ONLY on the source. Produces a new CSV only.

    Reads .\input\entra-user-attributes.csv (exported from the [Source Tenant] source tenant) and outputs
    .\output\<timestamp>\dst-users-import.csv with the following adjustments for the new tenant:

      - UPN domain switched from @[client-domain] → @[destination-tenant].onmicrosoft.com
        (custom domain is not yet available at time of initial provisioning)
      - AccountEnabled set to False (accounts created disabled)
      - ForceChangePasswordNextSignIn set to True
      - TempPassword column added (configurable below)

    The output CSV is designed to be consumed by a companion New-MgUser import script
    run against the [Client] tenant.

.NOTES
    Prerequisites:
      - PowerShell 7+
      - No Graph connection required — pure CSV transform

    Run as:
      .\New-DstUserImportCsv.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running if needed !!
# ---------------------------------------------------------------------------
$inputCsv  = Join-Path $PSScriptRoot 'input\entra-user-attributes.csv'
$newDomain = '[destination-tenant].onmicrosoft.com'

# ---------------------------------------------------------------------------
# Random password generator
# Produces a 14-character password guaranteed to contain at least one
# uppercase letter, one lowercase letter, one digit, and one symbol.
# Meets M365 complexity requirements.
# ---------------------------------------------------------------------------
function New-RandomPassword {
    $upper   = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    $lower   = 'abcdefghijkmnpqrstuvwxyz'
    $digits  = '23456789'
    $symbols = '!@#$%&*'
    $all     = $upper + $lower + $digits + $symbols

    # Seed with one of each required character class
    $chars = @(
        $upper[(Get-Random -Maximum $upper.Length)],
        $lower[(Get-Random -Maximum $lower.Length)],
        $digits[(Get-Random -Maximum $digits.Length)],
        $symbols[(Get-Random -Maximum $symbols.Length)]
    )
    # Fill remaining 10 characters from the full set
    $chars += 1..10 | ForEach-Object { $all[(Get-Random -Maximum $all.Length)] }

    # Shuffle so the guaranteed characters are not always at the start
    return -join ($chars | Get-Random -Count $chars.Count)
}

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$outputCsv = Join-Path $outputDir 'dst-users-import.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Read source CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    throw "Input file not found: $inputCsv"
}

$sourceUsers = Import-Csv -Path $inputCsv
Write-Host "Loaded $($sourceUsers.Count) users from $inputCsv"

# ---------------------------------------------------------------------------
# Transform
# ---------------------------------------------------------------------------
$importRows = foreach ($user in $sourceUsers) {
    $tempPwd = New-RandomPassword
    [PSCustomObject]@{
        UserPrincipalName            = ($user.UserPrincipalName -split '@')[0] + "@$newDomain"
        DisplayName                  = $user.DisplayName
        GivenName                    = $user.GivenName
        Surname                      = $user.Surname
        MailNickname                 = $user.MailNickname
        JobTitle                     = $user.JobTitle
        Department                   = $user.Department
        CompanyName                  = $user.CompanyName
        OfficeLocation               = $user.OfficeLocation
        BusinessPhone                = $user.BusinessPhone
        MobilePhone                  = $user.MobilePhone
        StreetAddress                = $user.StreetAddress
        City                         = $user.City
        State                        = $user.State
        PostalCode                   = $user.PostalCode
        Country                      = $user.Country
        UsageLocation                = $user.UsageLocation
        PreferredLanguage            = $user.PreferredLanguage
        AccountEnabled               = 'False'
        ForceChangePasswordNextSignIn = 'True'
        TempPassword                 = $tempPwd
    }
}

# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------
$importRows | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8

Write-Host @"

==============================================================
  Transform complete — $timestamp
==============================================================
  Users processed  : $($importRows.Count)
  New UPN domain   : @$newDomain
  AccountEnabled   : False
  Force PW change  : True

  Output file: $outputCsv

  Next step: run a New-MgUser import script against the
  [Client] tenant using this CSV as input.
==============================================================
"@

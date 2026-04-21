#Requires -Version 7.0

<#
.SYNOPSIS
    Assigns a unique random TempPassword to every user in the [Client] import CSV.

.DESCRIPTION
    Reads  .\input\dst-users-import.csv
    Writes .\input\dst-users-import_v02.csv  (all columns identical, TempPassword replaced)
    Writes .\output\dst-user-passwords.csv   (UPN + DisplayName + TempPassword — keep secure)

    Passwords are 12-character random strings meeting M365 complexity requirements:
      - At least 1 uppercase, 1 lowercase, 1 digit, 1 special character
      - No visually ambiguous characters (0, O, l, 1, I) to ease first-login entry

.NOTES
    Prerequisites:
      - PowerShell 7+
      - No Graph connection required — pure CSV transform

    Run as:
      .\Update-DstUserTempPasswords.ps1
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$inputCsv   = Join-Path $PSScriptRoot 'input\dst-users-import.csv'
$outputCsv  = Join-Path $PSScriptRoot 'input\dst-users-import_v02.csv'
$pwRefDir   = Join-Path $PSScriptRoot 'output'
$pwRefCsv   = Join-Path $pwRefDir 'dst-user-passwords.csv'

# ---------------------------------------------------------------------------
# Password generator
# ---------------------------------------------------------------------------
function New-UniquePassword {
    # Character sets — ambiguous chars (0, O, l, 1, I) excluded
    $upper   = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    $lower   = 'abcdefghjkmnpqrstuvwxyz'
    $digits  = '23456789'
    $special = '!@#$%'

    # Guarantee one of each required class
    $chars = @(
        $upper[$( Get-Random -Maximum $upper.Length )]
        $upper[$( Get-Random -Maximum $upper.Length )]
        $lower[$( Get-Random -Maximum $lower.Length )]
        $lower[$( Get-Random -Maximum $lower.Length )]
        $digits[$( Get-Random -Maximum $digits.Length )]
        $digits[$( Get-Random -Maximum $digits.Length )]
        $digits[$( Get-Random -Maximum $digits.Length )]
        $digits[$( Get-Random -Maximum $digits.Length )]
        $special[$( Get-Random -Maximum $special.Length )]
    )

    # Fill remaining 3 positions from combined pool
    $all = $upper + $lower + $digits + $special
    for ($i = $chars.Count; $i -lt 12; $i++) {
        $chars += $all[$( Get-Random -Maximum $all.Length )]
    }

    # Shuffle and return
    return -join ($chars | Get-Random -Count $chars.Count)
}

# ---------------------------------------------------------------------------
# Load CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    throw "Input file not found: $inputCsv"
}

$users = Import-Csv -Path $inputCsv
Write-Host "`nLoaded $($users.Count) users from $inputCsv"

# ---------------------------------------------------------------------------
# Assign unique passwords
# ---------------------------------------------------------------------------
$pwRef = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($user in $users) {
    $pw = New-UniquePassword
    $user.TempPassword = $pw
    $pwRef.Add([PSCustomObject]@{
        UserPrincipalName = $user.UserPrincipalName
        DisplayName       = $user.DisplayName
        TempPassword      = $pw
    })
}

# ---------------------------------------------------------------------------
# Export updated import CSV
# ---------------------------------------------------------------------------
$users | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8
Write-Host "Updated import CSV  : $outputCsv"

# ---------------------------------------------------------------------------
# Export password reference (keep this file secure)
# ---------------------------------------------------------------------------
New-Item -ItemType Directory -Path $pwRefDir -Force | Out-Null
$pwRef | Export-Csv -Path $pwRefCsv -NoTypeInformation -Encoding UTF8
Write-Host "Password reference  : $pwRefCsv"

Write-Host @"

==============================================================
  Update-DstUserTempPasswords complete
==============================================================
  Users processed      : $($users.Count)
  Unique passwords set : $($pwRef | Select-Object -ExpandProperty TempPassword | Sort-Object -Unique | Measure-Object | Select-Object -ExpandProperty Count)

  Next steps:
    1. Use dst-users-import_v02.csv for the New-MgUser import run
    2. Store dst-user-passwords.csv securely (1Password / SharePoint)
       — do NOT commit it to git
==============================================================
"@

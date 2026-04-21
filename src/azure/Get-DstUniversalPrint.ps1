#Requires -Version 5.1

<#
.SYNOPSIS
    Read-only inventory of Universal Print configuration in the [Client] tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Collects connectors, registered printers, printer shares, and per-share
    access control (users and groups). Exports one CSV per resource type to a
    timestamped output folder.

    CSVs produced:
      up-connectors.csv     -- Connector name, host machine, registration date, status
      up-printers.csv       -- Printer name, manufacturer, model, location, connector
      up-shares.csv         -- Printer share name, mapped printer, open vs restricted
      up-share-members.csv  -- Per-share user/group access list

.NOTES
    Prerequisites:
      - UniversalPrintManagement module (script will install if missing)
      - Printer Administrator or Global Administrator role in Entra ID

    Sign in as: admin2@[destination-tenant].onmicrosoft.com

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# -- Helpers ------------------------------------------------------------------

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# Get a property value regardless of PascalCase vs camelCase
function Get-Prop ($obj, [string]$name) {
    $p = $obj.PSObject.Properties[$name]
    if ($p) { return $p.Value }
    $camel = $name.Substring(0,1).ToLower() + $name.Substring(1)
    $p2 = $obj.PSObject.Properties[$camel]
    if ($p2) { return $p2.Value }
    return $null
}

# Flatten an object to a PSCustomObject with all scalar properties as strings
function Flatten-Object ($obj) {
    $row = [ordered]@{}
    foreach ($prop in $obj.PSObject.Properties) {
        $val = $prop.Value
        if ($null -eq $val) { $row[$prop.Name] = '' }
        elseif ($val -is [string] -or $val -is [int] -or $val -is [bool] -or
                $val -is [datetime] -or $val -is [double]) {
            $row[$prop.Name] = $val
        } else {
            $row[$prop.Name] = $val.ToString()
        }
    }
    [PSCustomObject]$row
}

# -- Step 1: Prerequisites ----------------------------------------------------

Write-Step "Checking prerequisites"

if (-not (Get-Module UniversalPrintManagement -ListAvailable)) {
    Write-Info "UniversalPrintManagement not found - installing..."
    Install-Module UniversalPrintManagement -Scope CurrentUser -Force
}
Import-Module UniversalPrintManagement -ErrorAction Stop
Write-Info "UniversalPrintManagement : OK"

# -- Step 2: Output folder ----------------------------------------------------

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# -- Step 3: Connect ----------------------------------------------------------

Write-Step "Connecting to Universal Print"
Write-Info "If already connected this will reuse the existing session."
Write-Info "If prompted: open the URL in a browser, enter the code, sign in with your [Client] admin account."

Connect-UPService
Write-Info "Connected OK"

# -- Step 4: Connectors -------------------------------------------------------

Write-Step "Collecting connectors"

$connRaw = Get-UPConnector
# Cmdlet returns a paged wrapper -- actual objects are in .Results
$connectors = @(if ($connRaw.PSObject.Properties['Results']) { $connRaw.Results } else { $connRaw })
Write-Info "Connectors found: $($connectors.Count)"

($connectors | ForEach-Object { Flatten-Object $_ }) |
    Export-Csv -Path (Join-Path $outputDir 'up-connectors.csv') -NoTypeInformation
Write-Info "up-connectors.csv written"

# -- Step 5: Printers ---------------------------------------------------------

Write-Step "Collecting printers"

$prtRaw = Get-UPPrinter
$printers = @(if ($prtRaw.PSObject.Properties['Results']) { $prtRaw.Results } else { $prtRaw })
Write-Info "Printers found: $($printers.Count)"

# Enrich with connector display name
$printerRows = foreach ($p in $printers) {
    $connId = Get-Prop $p 'connectorId'
    if (-not $connId) { $connId = Get-Prop $p 'ConnectorId' }
    $connName = ''
    if ($connId) {
        $conn = $connectors | Where-Object {
            (Get-Prop $_ 'id') -eq $connId -or (Get-Prop $_ 'connectorId') -eq $connId
        } | Select-Object -First 1
        if ($conn) { $connName = Get-Prop $conn 'displayName' }
        if (-not $connName) { $connName = Get-Prop $conn 'DisplayName' }
    }
    $flat = Flatten-Object $p
    Add-Member -InputObject $flat -NotePropertyName 'ConnectorDisplayName' -NotePropertyValue $connName -Force
    $flat
}

$printerRows | Export-Csv -Path (Join-Path $outputDir 'up-printers.csv') -NoTypeInformation
Write-Info "up-printers.csv written"

# -- Step 6: Printer Shares ---------------------------------------------------

Write-Step "Collecting printer shares"

$shareRaw = Get-UPPrinterShare
$shares = @(if ($shareRaw.PSObject.Properties['Results']) { $shareRaw.Results } else { $shareRaw })
Write-Info "Printer shares found: $($shares.Count)"

# Enrich with printer display name
$shareRows = foreach ($s in $shares) {
    $prtId = Get-Prop $s 'printerId'
    if (-not $prtId) { $prtId = Get-Prop $s 'PrinterId' }
    $prtName = ''
    if ($prtId -and $printerRows) {
        $prt = $printerRows | Where-Object {
            (Get-Prop $_ 'id') -eq $prtId -or (Get-Prop $_ 'printerId') -eq $prtId
        } | Select-Object -First 1
        if ($prt) {
            $prtName = Get-Prop $prt 'displayName'
            if (-not $prtName) { $prtName = Get-Prop $prt 'DisplayName' }
        }
    }
    $flat = Flatten-Object $s
    Add-Member -InputObject $flat -NotePropertyName 'PrinterDisplayName' -NotePropertyValue $prtName -Force
    $flat
}

$shareRows | Export-Csv -Path (Join-Path $outputDir 'up-shares.csv') -NoTypeInformation
Write-Info "up-shares.csv written"

# -- Step 7: Share Members (access control) -----------------------------------

Write-Step "Collecting share access control"

# Discover the correct parameter name for Get-UPAllowedMember at runtime
$memberIdParam = $null
$memberCmd = Get-Command Get-UPAllowedMember -ErrorAction SilentlyContinue
if ($memberCmd) {
    foreach ($candidate in @('PrinterShareId','ShareId','Id','PrinterShare')) {
        if ($memberCmd.Parameters.ContainsKey($candidate)) {
            $memberIdParam = $candidate
            break
        }
    }
    Write-Info "Get-UPAllowedMember id parameter: $memberIdParam"
} else {
    Write-Warn "Get-UPAllowedMember not found - skipping access control collection"
}

$memberRows = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($s in $shares) {
    $shareName = Get-Prop $s 'displayName'
    if (-not $shareName) { $shareName = Get-Prop $s 'DisplayName' }
    $shareId   = Get-Prop $s 'id'
    if (-not $shareId) { $shareId = Get-Prop $s 'Id' }
    $allowAll  = Get-Prop $s 'allowAllUsers'
    if ($null -eq $allowAll) { $allowAll = Get-Prop $s 'AllowAllUsers' }

    Write-Info "  Share: $shareName (id: $shareId)"

    if ($allowAll -eq $true) {
        Write-Info "    AllowAllUsers = True - all users have access"
        $memberRows.Add([PSCustomObject]@{
            ShareName  = $shareName
            ShareId    = $shareId
            MemberName = '(all users)'
            UPN        = ''
            MemberType = 'AllUsers'
        })
        continue
    }

    if (-not $memberIdParam -or -not $shareId) {
        Write-Warn "    Cannot enumerate members - parameter or share ID unknown"
        continue
    }

    try {
        $params = @{ $memberIdParam = $shareId; ErrorAction = 'Stop' }
        $membRaw = Get-UPAllowedMember @params
        $members = @(if ($membRaw -and $membRaw.PSObject.Properties['Results']) {
            $membRaw.Results
        } else { $membRaw })

        Write-Info "    Members: $($members.Count)"
        foreach ($m in $members) {
            $memberRows.Add([PSCustomObject]@{
                ShareName  = $shareName
                ShareId    = $shareId
                MemberName = (Get-Prop $m 'displayName')
                UPN        = (Get-Prop $m 'userPrincipalName')
                MemberType = (Get-Prop $m 'odataType')
            })
        }
    } catch {
        Write-Warn "    Could not read members for ${shareName}: $_"
    }
}

$memberRows | Export-Csv -Path (Join-Path $outputDir 'up-share-members.csv') -NoTypeInformation
Write-Info "up-share-members.csv written"

# -- Step 8: Summary ----------------------------------------------------------

Write-Step "Complete"
Write-Host ""
Write-Host "Output: $outputDir" -ForegroundColor Green
Write-Host ""
Write-Host "Connectors  : $($connectors.Count)"
Write-Host "Printers    : $($printers.Count)"
Write-Host "Shares      : $($shares.Count)"
Write-Host ""

if ($connectors) {
    Write-Host "Connectors:" -ForegroundColor White
    $connectors | ForEach-Object {
        Write-Host "  $(Get-Prop $_ 'displayName') | FQDN: $(Get-Prop $_ 'fullyQualifiedDomainName') | Registered: $(Get-Prop $_ 'registrationDateTime')"
    }
    Write-Host ""
}

if ($printers) {
    Write-Host "Printers:" -ForegroundColor White
    $printers | ForEach-Object {
        Write-Host "  $(Get-Prop $_ 'displayName') | $(Get-Prop $_ 'manufacturer') $(Get-Prop $_ 'model') | Location: $(Get-Prop $_ 'location')"
    }
    Write-Host ""
}

if ($shares) {
    Write-Host "Printer Shares:" -ForegroundColor White
    $shares | ForEach-Object {
        $allowAll = Get-Prop $_ 'allowAllUsers'
        Write-Host "  $(Get-Prop $_ 'displayName') | AllowAllUsers: $allowAll"
    }
    Write-Host ""
}

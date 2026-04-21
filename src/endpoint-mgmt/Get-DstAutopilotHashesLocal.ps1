<#
.SYNOPSIS
    Download per-device Autopilot hash CSVs from Azure Blob Storage to a local
    timestamped folder. Step 1 of a two-step import process.

.DESCRIPTION
    Authenticates with the storage account key (Shared Key auth — no SAS needed).
    Downloads each .csv blob to .\output\<yyyyMMdd_HHmmss>\ relative to this script.
    Inspect the files, then run Import-DstAutopilotHashes.ps1 for Step 2.

.EXAMPLE
    .\Get-DstAutopilotHashesLocal.ps1
#>
[CmdletBinding()]
param(
    [string] $StorageAccountName = "",
    [string] $AccountKey         = "",
    [string] $ContainerName      = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }

# Builds the Authorization and date headers for Azure Blob Storage Shared Key auth.
function Get-SharedKeyHeaders {
    param(
        [string]   $Method,
        [string]   $AccountName,
        [string]   $AccountKey,
        [string]   $ResourcePath,       # e.g. 
        [string[]] $CanonQueryLines = @()  # sorted "key:value" pairs
    )

    $version      = "2020-10-02"
    $date         = [DateTime]::UtcNow.ToString("R")  # RFC 1123
    $canonHeaders = "x-ms-date:$date`nx-ms-version:$version`n"

    $canonResource = "/$AccountName$ResourcePath"
    if ($CanonQueryLines.Count -gt 0) {
        $canonResource += "`n" + ($CanonQueryLines -join "`n")
    }

    # Shared Key string-to-sign: VERB + 12 standard header lines (all empty for GET) +
    # canonicalized headers + canonicalized resource.
    $stringToSign = "$Method`n`n`n`n`n`n`n`n`n`n`n`n$canonHeaders$canonResource"

    $keyBytes    = [Convert]::FromBase64String($AccountKey)
    $hmac        = [System.Security.Cryptography.HMACSHA256]::new()
    $hmac.Key    = $keyBytes
    $sigBytes    = $hmac.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($stringToSign))
    $sig         = [Convert]::ToBase64String($sigBytes)

    return @{
        "x-ms-date"     = $date
        "x-ms-version"  = $version
        "Authorization" = "SharedKey ${AccountName}:${sig}"
    }
}

# --- Step 1: List blobs ---

Write-Step "Listing blobs in container [$ContainerName]"

$baseUrl = "https://$StorageAccountName.blob.core.windows.net/$ContainerName"
$listUrl = "$baseUrl`?restype=container&comp=list"

$listHeaders = Get-SharedKeyHeaders `
    -Method          "GET" `
    -AccountName     $StorageAccountName `
    -AccountKey      $AccountKey `
    -ResourcePath    "/$ContainerName" `
    -CanonQueryLines @("comp:list", "restype:container")

try {
    $result = Invoke-RestMethod -Method Get -Uri $listUrl -Headers $listHeaders -ErrorAction Stop
} catch {
    throw "Failed to list blobs. Details: $($_.Exception.Message)"
}

$xmlDoc = [System.Xml.XmlDocument]::new()
$xmlDoc.LoadXml($result.Substring($result.IndexOf('<')))
$blobs = @($xmlDoc.SelectNodes("//Blob") | Where-Object { $_.Name -like "*.csv" })

if ($blobs.Count -eq 0) {
    throw "No .csv blobs found in container [$ContainerName]."
}

Write-Info "Found $($blobs.Count) CSV blob(s)."

# --- Step 2: Download CSVs ---

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$outputDir = Join-Path $PSScriptRoot "output\$timestamp"
New-Item -Path $outputDir -ItemType Directory -Force | Out-Null

Write-Step "Downloading CSVs to $outputDir"

$downloaded = 0

foreach ($blob in $blobs) {
    $blobName    = $blob.Name
    $safeName    = $blobName -replace '[/\\]', '_'
    $destFile    = Join-Path $outputDir $safeName
    $downloadUri = "$baseUrl/$blobName"

    $dlHeaders = Get-SharedKeyHeaders `
        -Method       "GET" `
        -AccountName  $StorageAccountName `
        -AccountKey   $AccountKey `
        -ResourcePath "/$ContainerName/$blobName"

    try {
        Invoke-RestMethod -Method Get -Uri $downloadUri -Headers $dlHeaders -OutFile $destFile -ErrorAction Stop
        $downloaded++
        Write-Info "Downloaded: $blobName"
    } catch {
        Write-Warning "Failed to download [$blobName]: $($_.Exception.Message) - skipping."
    }
}

if ($downloaded -eq 0) {
    throw "No blobs downloaded successfully."
}

# --- Step 3: Summary ---

Write-Host ""
Write-Host "  Downloaded : $downloaded / $($blobs.Count) file(s)" -ForegroundColor Green
Write-Host "  Output dir : $outputDir" -ForegroundColor Green
Write-Host ""
Write-Host "Next step: inspect the CSVs, then run Import-DstAutopilotHashes.ps1" -ForegroundColor Cyan

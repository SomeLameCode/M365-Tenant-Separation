#Requires -Version 5.1
<#
.SYNOPSIS
    Enriches Users-Device.csv with Autopilot device serial numbers.

.DESCRIPTION
    Reads src/input/Users-Device.csv, looks up each device's hash CSV in
    src/output/hashes/, copies matched files to src/input/toimport/, and
    writes an enriched v02 CSV with a DeviceSerialNumber column appended.

.OUTPUTS
    src/input/Users-Device-v02.csv
    src/input/toimport/<DeviceName>.csv  (one per matched device)
#>

$ErrorActionPreference = "Stop"

$inputCsv     = Join-Path $PSScriptRoot "input\Users-Device.csv"
$hashesDir    = Join-Path $PSScriptRoot "output\hashes"
$toImportDir  = Join-Path $PSScriptRoot "input\toimport"
$outputCsv    = Join-Path $PSScriptRoot "input\Users-Device-v02.csv"

# Ensure staging folder exists
if (-not (Test-Path $toImportDir)) {
    New-Item -ItemType Directory -Path $toImportDir | Out-Null
}

Write-Host "Reading $inputCsv..."
$users = Import-Csv -Path $inputCsv -Encoding UTF8

$results = foreach ($row in $users) {
    $serial = ""

    if ($row.DeviceName -ne "None") {
        $hashFile = Join-Path $hashesDir "$($row.DeviceName).csv"

        if (Test-Path $hashFile) {
            # Stage the hash file for import
            Copy-Item -Path $hashFile -Destination $toImportDir -Force
            Write-Host "  Copied $($row.DeviceName).csv to toimport"

            # Extract serial number
            $hashData = Import-Csv -Path $hashFile -Encoding UTF8
            $serial   = $hashData[0].'Device Serial Number'
        }
        else {
            Write-Host "  WARNING: No hash file found for $($row.DeviceName)"
            $serial = "Hash File Not Found"
        }
    }

    [PSCustomObject]@{
        UPN                = $row.UPN
        DeviceName         = $row.DeviceName
        Status             = $row.Status
        DeviceSerialNumber = $serial
    }
}

Write-Host "Writing $outputCsv..."
$results | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8

Write-Host "Done. $($results.Count) rows written to Users-Device-v02.csv"

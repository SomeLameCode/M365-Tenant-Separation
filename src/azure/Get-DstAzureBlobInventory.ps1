#Requires -Modules Az.Storage
<#
.SYNOPSIS
    Inventories blob containers across all storage accounts - counts blobs
    and measures total size per container.

.DESCRIPTION
    Supplements Get-DstAzureStorage.ps1 which lists containers but does not
    measure content. This script enumerates every blob in every container and
    produces a size/count report per container.

    WARNING: Large containers (GB-TB scale) will take several minutes to enumerate.
    Run during off-hours if possible.

.NOTES
    Auth:  Connect-AzAccount -UseDeviceAuthentication
    Role:  Storage Blob Data Reader (or higher) on each storage account.
           Falls back with a warning if access is denied on a container.
    PS:    PowerShell 7 (pwsh) required - uses Az.Storage module from PS7 path.
#>

[CmdletBinding()]
param(
    [string[]]$SubscriptionIds  # Leave empty to query all enabled subscriptions
)

Set-StrictMode -Version Latest

# -- Auth --
Connect-AzAccount -UseDeviceAuthentication

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path $PSScriptRoot "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null

$results = [System.Collections.Generic.List[PSCustomObject]]::new()

# -- Subscription scope --
$subs = if ($SubscriptionIds) {
    $SubscriptionIds | ForEach-Object { Get-AzSubscription -SubscriptionId $_ }
} else {
    Get-AzSubscription | Where-Object { $_.State -eq 'Enabled' }
}

foreach ($sub in $subs) {
    Set-AzContext -SubscriptionId $sub.Id | Out-Null
    Write-Host "Subscription: $($sub.Name)" -ForegroundColor Cyan

    $accounts = Get-AzStorageAccount
    if (-not $accounts) {
        Write-Host "  No storage accounts found." -ForegroundColor DarkGray
        continue
    }

    foreach ($sa in $accounts) {
        Write-Host "  Storage account: $($sa.StorageAccountName)" -ForegroundColor White

        try {
            $ctx = New-AzStorageContext -StorageAccountName $sa.StorageAccountName `
                                        -UseConnectedAccount
            $containers = Get-AzStorageContainer -Context $ctx -ErrorAction Stop

            if (-not $containers) {
                Write-Host "    No containers found." -ForegroundColor DarkGray
                continue
            }

            foreach ($c in $containers) {
                Write-Host "    Container: $($c.Name) - enumerating blobs..." -NoNewline

                try {
                    $blobs = Get-AzStorageBlob -Container $c.Name -Context $ctx `
                                               -ErrorAction Stop
                    $totalBytes = ($blobs | Measure-Object -Property Length -Sum).Sum
                    if ($null -eq $totalBytes) { $totalBytes = 0 }

                    Write-Host " $($blobs.Count) blobs, $([math]::Round($totalBytes/1GB,2)) GB" `
                        -ForegroundColor Green

                    $results.Add([PSCustomObject]@{
                        Subscription   = $sub.Name
                        StorageAccount = $sa.StorageAccountName
                        ResourceGroup  = $sa.ResourceGroupName
                        Container      = $c.Name
                        BlobCount      = $blobs.Count
                        SizeBytes      = $totalBytes
                        SizeGB         = [math]::Round($totalBytes / 1GB, 2)
                        SizeTB         = [math]::Round($totalBytes / 1TB, 4)
                        PublicAccess   = $c.PublicAccess
                        LastEnumerated = (Get-Date -Format 'yyyy-MM-dd HH:mm')
                    })
                } catch {
                    Write-Host " ACCESS DENIED" -ForegroundColor Yellow
                    Write-Warning "    Could not enumerate blobs in $($c.Name): $_"
                }
            }
        } catch {
            Write-Warning "  Could not list containers in $($sa.StorageAccountName): $_"
        }
    }
}

# -- Output --
$outFile = Join-Path $outputDir "blob-inventory.csv"
$results | Export-Csv -Path $outFile -NoTypeInformation
Write-Host "`nOutput: $outFile" -ForegroundColor Green
Write-Host ""
$results | Format-Table -AutoSize

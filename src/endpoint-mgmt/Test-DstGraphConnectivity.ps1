#Requires -Version 5.1
# =============================================================================
# Test-DstGraphConnectivity.ps1
# Purpose : Read-only diagnostic -- confirms Graph API is reachable and working
# Tenant  : [destination-tenant].onmicrosoft.com ([Client])
# Date    : 2026-04-01
# Run with: powershell -ExecutionPolicy Bypass -File .\Test-DstGraphConnectivity.ps1
# No changes are made to any data.
# =============================================================================

$TenantId = '[destination-tenant].onmicrosoft.com'
$ClientId = '[GUID]'
$Scope    = 'https://graph.microsoft.com/User.Read https://graph.microsoft.com/User.Read.All https://graph.microsoft.com/Directory.Read.All offline_access'

function Invoke-GraphGet {
    param($Uri, $Headers)
    try {
        $result = Invoke-RestMethod -Method GET -Uri $Uri -Headers $Headers -ErrorAction Stop
        return $result
    } catch {
        try {
            $stream = $_.Exception.Response.GetResponseStream()
            $reader = New-Object System.IO.StreamReader($stream)
            Write-Host "  ERROR: $($reader.ReadToEnd())" -ForegroundColor Red
        } catch {
            Write-Host "  ERROR: $($_.Exception.Message)" -ForegroundColor Red
        }
        return $null
    }
}

# --- Authenticate via device code ------------------------------------------------
Write-Host ""
Write-Host "=== [Client] - Graph Connectivity Test ===" -ForegroundColor Cyan
Write-Host ""
Write-Host "Requesting device code..." -ForegroundColor Cyan

$dcBody = "client_id=$ClientId&scope=$([uri]::EscapeDataString($Scope))"
$dc = Invoke-RestMethod -Method POST `
    -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/devicecode" `
    -Body $dcBody -ContentType 'application/x-www-form-urlencoded'

Write-Host $dc.message -ForegroundColor Yellow
Write-Host ""

$tokenUri = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token"
$token    = $null
$expiry   = (Get-Date).AddSeconds([int]$dc.expires_in)

while ((Get-Date) -lt $expiry -and -not $token) {
    Start-Sleep -Seconds ([int]$dc.interval)
    try {
        $tokenBody = "client_id=$ClientId&grant_type=urn:ietf:params:oauth:grant-type:device_code&device_code=$($dc.device_code)"
        $token = Invoke-RestMethod -Method POST -Uri $tokenUri `
            -Body $tokenBody -ContentType 'application/x-www-form-urlencoded' -ErrorAction Stop
    } catch {
        if ($_.ErrorDetails.Message -match 'authorization_pending') { continue }
        Write-Host "Token error: $($_.ErrorDetails.Message)" -ForegroundColor Red; exit 1
    }
}

if (-not $token) { Write-Host "ERROR: Authentication timed out." -ForegroundColor Red; exit 1 }

$headers = @{ Authorization = "Bearer $($token.access_token)" }
Write-Host "Authenticated." -ForegroundColor Green
Write-Host ""

# --- Test 1: /me -----------------------------------------------------------------
Write-Host "[1] Signed-in account (GET /me)" -ForegroundColor Cyan
$me = Invoke-GraphGet -Uri "https://graph.microsoft.com/v1.0/me?`$select=displayName,userPrincipalName,id" -Headers $headers
if ($me) {
    Write-Host "    displayName : $($me.displayName)" -ForegroundColor Green
    Write-Host "    UPN         : $($me.userPrincipalName)" -ForegroundColor Green
    Write-Host "    id          : $($me.id)" -ForegroundColor Green
}
Write-Host ""

# --- Test 2: /organization -------------------------------------------------------
Write-Host "[2] Tenant identity (GET /organization)" -ForegroundColor Cyan
$org = Invoke-GraphGet -Uri "https://graph.microsoft.com/v1.0/organization?`$select=displayName,id,verifiedDomains" -Headers $headers
if ($org -and $org.value.Count -gt 0) {
    $t = $org.value[0]
    Write-Host "    Tenant name : $($t.displayName)" -ForegroundColor Green
    Write-Host "    Tenant id   : $($t.id)" -ForegroundColor Green
    $domains = ($t.verifiedDomains | Where-Object { $_.isDefault } | Select-Object -ExpandProperty name) -join ', '
    Write-Host "    Default UPN : $domains" -ForegroundColor Green
}
Write-Host ""

# --- Test 3: /users (read 5) -----------------------------------------------------
Write-Host "[3] User read access (GET /users?top=5)" -ForegroundColor Cyan
$users = Invoke-GraphGet -Uri "https://graph.microsoft.com/v1.0/users?`$top=5&`$select=displayName,userPrincipalName,accountEnabled" -Headers $headers
if ($users -and $users.value.Count -gt 0) {
    $users.value | ForEach-Object {
        $status = if ($_.accountEnabled) { "enabled" } else { "disabled" }
        Write-Host "    $($_.userPrincipalName) [$status]" -ForegroundColor Green
    }
}
Write-Host ""
Write-Host "=== Test complete ===" -ForegroundColor Cyan

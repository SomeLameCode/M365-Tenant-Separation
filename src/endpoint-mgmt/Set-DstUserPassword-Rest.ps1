#Requires -Version 5.1
# =============================================================================
# Set-DstUserPassword-Rest.ps1
# Purpose : Trigger a password reset for a [Client] user and display the
#           system-generated temp password. User must change it on first logon.
# Tenant  : [destination-tenant].onmicrosoft.com ([Client])
# Date    : 2026-04-01
# Run with: powershell -ExecutionPolicy Bypass -File .\Set-DstUserPassword-Rest.ps1
#
# Note: The tenant CA policy prevents setting custom passwords. This script
#       triggers a reset and displays the generated temp password to the operator.
# =============================================================================

$TenantId  = '[destination-tenant].onmicrosoft.com'
$ClientId  = '[GUID]'   # Microsoft Graph Command Line Tools
$Scope     = 'https://graph.microsoft.com/User.ReadWrite.All https://graph.microsoft.com/UserAuthenticationMethod.ReadWrite.All offline_access'
$TargetUPN = 'erp@[client-domain]'

# --- Step 1: Device code auth ----------------------------------------------------
Write-Host "Requesting device code..." -ForegroundColor Cyan
$dcBody = "client_id=$ClientId&scope=$([uri]::EscapeDataString($Scope))"
$dc = Invoke-RestMethod -Method POST `
    -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/devicecode" `
    -Body $dcBody -ContentType 'application/x-www-form-urlencoded'

Write-Host $dc.message -ForegroundColor Yellow
Write-Host ""

$token  = $null
$expiry = (Get-Date).AddSeconds([int]$dc.expires_in)
while ((Get-Date) -lt $expiry -and -not $token) {
    Start-Sleep -Seconds ([int]$dc.interval)
    try {
        $tokenBody = "client_id=$ClientId&grant_type=urn:ietf:params:oauth:grant-type:device_code&device_code=$($dc.device_code)"
        $token = Invoke-RestMethod -Method POST `
            -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token" `
            -Body $tokenBody -ContentType 'application/x-www-form-urlencoded' -ErrorAction Stop
    } catch {
        if ($_.ErrorDetails.Message -match 'authorization_pending') { continue }
        Write-Host "Token error: $($_.ErrorDetails.Message)" -ForegroundColor Red; exit 1
    }
}
if (-not $token) { Write-Host "ERROR: Authentication timed out." -ForegroundColor Red; exit 1 }
Write-Host "Authenticated." -ForegroundColor Green

$headers = @{ Authorization = "Bearer $($token.access_token)"; 'Content-Type' = 'application/json' }

# --- Step 2: Resolve user object ID ----------------------------------------------
try {
    $user = Invoke-RestMethod -Method GET `
        -Uri "https://graph.microsoft.com/v1.0/users/$($TargetUPN)?`$select=id,displayName" `
        -Headers $headers -ErrorAction Stop
    Write-Host "Target : $($user.displayName) ($TargetUPN)" -ForegroundColor Cyan
} catch {
    Write-Host "ERROR: Could not find user $TargetUPN" -ForegroundColor Red; exit 1
}

# --- Step 3: Get password method ID ----------------------------------------------
try {
    $methods    = Invoke-RestMethod -Method GET `
        -Uri "https://graph.microsoft.com/v1.0/users/$($user.id)/authentication/passwordMethods" `
        -Headers $headers -ErrorAction Stop
    $pwMethodId = $methods.value[0].id
} catch {
    Write-Host "ERROR: Could not retrieve authentication methods." -ForegroundColor Red; exit 1
}

# --- Step 4: Trigger reset (no newPassword -- let policy generate one) -----------
Write-Host "Triggering password reset..." -ForegroundColor Cyan
try {
    $resp = Invoke-WebRequest -Method POST `
        -Uri "https://graph.microsoft.com/v1.0/users/$($user.id)/authentication/passwordMethods/$pwMethodId/resetPassword" `
        -Headers $headers -Body '{}' -ErrorAction Stop

    $tempPassword = $null
    if ($resp.Content) {
        $json = $resp.Content | ConvertFrom-Json -ErrorAction SilentlyContinue
        $tempPassword = $json.newPassword
    }

    Write-Host ""
    Write-Host "Password reset triggered (HTTP $($resp.StatusCode))." -ForegroundColor Green
    if ($tempPassword) {
        Write-Host ""
        Write-Host "  Temp password: $tempPassword" -ForegroundColor Yellow
        Write-Host ""
        Write-Host "  Share this with the user. They will be prompted to change it on first logon." -ForegroundColor Cyan
    } else {
        Write-Host "  No password returned in response body -- check Entra portal for the generated password." -ForegroundColor Yellow
    }
} catch {
    Write-Host "ERROR: Reset failed." -ForegroundColor Red
    try {
        $stream = $_.Exception.Response.GetResponseStream()
        $reader = New-Object System.IO.StreamReader($stream)
        Write-Host ($reader.ReadToEnd()) -ForegroundColor Red
    } catch { Write-Host $_.Exception.Message -ForegroundColor Red }
}

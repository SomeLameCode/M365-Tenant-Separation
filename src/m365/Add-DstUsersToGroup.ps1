#Requires -Version 7.0

<#
.SYNOPSIS
    Adds [Client] users to an Entra ID group using Microsoft Graph.

.DESCRIPTION
    MAKES CHANGES to the [Client] Entra ID tenant. Run with care.

    Reads .\input\dst-users-import.csv (column: UserPrincipalName) and adds
    each user as a member of the target group.

    The script is idempotent:
      - Users already in the group are skipped (AlreadyMember).
      - Users not found in Entra (e.g. deleted accounts) are logged and skipped
        rather than halting execution.
      - Safe to re-run after partial failures.

    OUTPUT
    ------
    Writes .\output\group-membership-results_<timestamp>.csv with columns:
      UserPrincipalName, Status, ErrorMessage

    Status values: Added | AlreadyMember | NotFound | Failed

.EXAMPLE
    .\Add-DstUsersToGroup.ps1

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Microsoft.Graph module  (script will offer to install if missing)
      - Global Administrator or Groups Administrator role in [Client] tenant

    Graph scopes required:
      GroupMember.ReadWrite.All, User.Read.All

    Input file:
      src/input/dst-users-import.csv

    Output lands in .\output\ relative to the script directory.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Constants ─────────────────────────────────────────────────────────────────

$GroupName    = 'Grp-M365-BusinessPremium'
$InputCsvPath = Join-Path $PSScriptRoot 'input\dst-users-import_v02.csv'
$OutputDir    = Join-Path $PSScriptRoot 'output'

# ── Helpers ───────────────────────────────────────────────────────────────────

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ── Step 1: Prerequisites ─────────────────────────────────────────────────────

Write-Step "Checking prerequisites"

foreach ($mod in @('Microsoft.Graph.Authentication', 'Microsoft.Graph.Users', 'Microsoft.Graph.Groups')) {
    if (-not (Get-Module $mod -ListAvailable)) {
        Write-Info "Installing Microsoft.Graph module (required for $mod)..."
        Install-Module Microsoft.Graph -Scope CurrentUser -Force -AllowClobber
        break
    }
}

Import-Module Microsoft.Graph.Authentication
Import-Module Microsoft.Graph.Users
Import-Module Microsoft.Graph.Groups

Write-Info "Microsoft.Graph.Authentication : OK"
Write-Info "Microsoft.Graph.Users          : OK"
Write-Info "Microsoft.Graph.Groups         : OK"

# ── Step 2: Load CSV ──────────────────────────────────────────────────────────

Write-Step "Loading input CSV"

if (-not (Test-Path $InputCsvPath)) {
    throw "Input CSV not found: $InputCsvPath"
}

$csvRows = Import-Csv -Path $InputCsvPath -Encoding UTF8
Write-Info "Users in CSV: $($csvRows.Count)"

# ── Step 3: Connect to Microsoft Graph ────────────────────────────────────────

Write-Step "Connecting to Microsoft Graph ([Client] tenant)"
Write-Info "A URL and code will be displayed -- open the URL in any browser and enter the code."
Write-Info "Sign in with a Global Administrator or Groups Administrator account."

Connect-MgGraph -Scopes 'Group.Read.All', 'GroupMember.ReadWrite.All', 'User.Read.All' -NoWelcome -UseDeviceAuthentication

$mgContext = Get-MgContext
if (-not $mgContext -or -not $mgContext.Account) {
    throw "Microsoft Graph authentication failed or was not completed. Re-run the script and sign in when prompted."
}

Write-Info "Connected as: $($mgContext.Account)"

# ── Step 4: Resolve target group ──────────────────────────────────────────────

Write-Step "Resolving group: $GroupName"

$group = Get-MgGroup -Filter "displayName eq '$GroupName'" -ErrorAction Stop | Select-Object -First 1

if (-not $group) {
    throw "Group '$GroupName' not found in Entra ID. Verify the display name and try again."
}

Write-Info "Group found — Id: $($group.Id)"

# ── Step 5: Load existing members ─────────────────────────────────────────────

Write-Step "Loading current group members"

$existingMembers = Get-MgGroupMember -GroupId $group.Id -All -ErrorAction Stop
$memberIdSet     = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($m in $existingMembers) { $memberIdSet.Add($m.Id) | Out-Null }

Write-Info "Existing members: $($memberIdSet.Count)"

# ── Step 6: Add users ─────────────────────────────────────────────────────────

Write-Step "Processing users"

$results          = [System.Collections.Generic.List[PSCustomObject]]::new()
$countAdded       = 0
$countSkipped     = 0
$countNotFound    = 0
$countFailed      = 0

foreach ($row in $csvRows) {
    $upn = $row.UserPrincipalName.Trim()

    Write-Host "    $upn" -NoNewline

    # Resolve user — handle deleted/missing accounts gracefully
    $user = Get-MgUser -UserId $upn -ErrorAction SilentlyContinue

    if (-not $user) {
        Write-Host " -> NOT FOUND (skipped)" -ForegroundColor DarkYellow
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            Status            = 'NotFound'
            ErrorMessage      = 'User does not exist in Entra ID (may have been deleted)'
        })
        $countNotFound++
        continue
    }

    # Skip if already a member
    if ($memberIdSet.Contains($user.Id)) {
        Write-Host " -> ALREADY MEMBER (skipped)" -ForegroundColor Yellow
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            Status            = 'AlreadyMember'
            ErrorMessage      = ''
        })
        $countSkipped++
        continue
    }

    # Add to group
    try {
        New-MgGroupMember -GroupId $group.Id -DirectoryObjectId $user.Id -ErrorAction Stop

        Write-Host " -> ADDED" -ForegroundColor Green
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            Status            = 'Added'
            ErrorMessage      = ''
        })
        $countAdded++

    } catch {
        $errMsg = $_.Exception.Message
        Write-Host " -> FAILED" -ForegroundColor Red
        Write-Warn "Error: $errMsg"
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            Status            = 'Failed'
            ErrorMessage      = $errMsg
        })
        $countFailed++
    }
}

# ── Step 7: Export results ────────────────────────────────────────────────────

Write-Step "Saving results"

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$timestamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$resultsCsv = Join-Path $OutputDir "group-membership-results_$timestamp.csv"

$results | Export-Csv -Path $resultsCsv -NoTypeInformation -Encoding UTF8
Write-Info "Results CSV: $resultsCsv"

# ── Disconnect ────────────────────────────────────────────────────────────────

try { Disconnect-MgGraph | Out-Null } catch { <# ignore cleanup errors #> }

# ── Summary ───────────────────────────────────────────────────────────────────

Write-Host @"

==============================================================
  Add-DstUsersToGroup complete — $timestamp
==============================================================
  Group             : $GroupName
  Connected as      : $($mgContext.Account)

  Users in CSV      : $($csvRows.Count)
    Added           : $countAdded
    Already member  : $countSkipped
    Not found       : $countNotFound
    Failed          : $countFailed

  Results CSV       : $resultsCsv

  Next steps:
    1. Review results CSV for any Failed or NotFound rows.
    2. Failed rows: check ErrorMessage, investigate permissions, and re-run.
       Already-added users are skipped safely — no duplicates.
    3. NotFound rows: user was deleted or never created — no action needed
       unless the account should be recreated (run Import-DstUsers.ps1 first).
    4. Verify in Entra admin center: Groups -> $GroupName -> Members.
==============================================================
"@

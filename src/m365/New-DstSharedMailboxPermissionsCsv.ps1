#Requires -Version 5.1

<#
.SYNOPSIS
    Produces a filtered CSV of shared mailbox permissions ready to apply in [Client].

.DESCRIPTION
    READ-ONLY -- this script makes no changes to any tenant.

    Cross-references source shared mailbox permissions (shared-mailbox-permissions.csv)
    against the [Client] user list (dst-users-import_v02.csv) and shared mailbox list
    (shared-mailboxes-import.csv) to produce a filtered permission set that can be applied
    in the [Client] tenant via Set-DstSharedMailboxPermissions.ps1.

    Source mailbox addresses are translated to [Client] destination addresses using
    bittitan-shared-mapping.csv.

    FILTERING RULES
    ---------------
    Included:
      - Trustee TrusteeDestinationEmail is a UPN in dst-users-import_v02.csv, OR
      - Trustee TrusteeDestinationEmail is a shared mailbox in shared-mailboxes-import.csv

    Excluded (logged to skipped CSV with reason):
      SID              - Windows security identifier (S-1-5-...), no email mapping
      GUID             - Entra object GUID, no email mapping
      ExternalAccount  - Account from a different tenant (e.g. partner@[SOURCE-TENANT-DOMAIN])
      DisplayNameTrustee - Only a display name stored, no email to resolve automatically
                           *** THESE REQUIRE MANUAL PERMISSION ASSIGNMENT AFTER GO-LIVE ***
                           Known cases: "[User]" (-> user@[destination-tenant].onmicrosoft.com)
                                        "[User]"    (-> user@[destination-tenant].onmicrosoft.com)
      NoMailboxMapping - Source mailbox not found in bittitan-shared-mapping.csv
      TrusteeNotMigrating - Trustee has an email but is not in the [Client] user or
                            shared mailbox lists (user was not included in the migration)

    SPECIAL CASES
    -------------
    - "erp" (alias-only in SendOnBehalf rows): resolved to
      erp@[destination-tenant].onmicrosoft.com (erp is a migrated shared mailbox).

    OUTPUT
    ------
    src\input\dst-shared-mailbox-permissions.csv
        Ready-to-apply input for Set-DstSharedMailboxPermissions.ps1
        Columns: SharedMailboxDestination, Permission, TrusteeDestinationEmail

    src\output\<timestamp>\shared-mailbox-permissions-skipped.csv
        Audit log of every excluded row with skip reason and detail.

.EXAMPLE
    # Run from the repo root
    pwsh -File .\src\New-DstSharedMailboxPermissionsCsv.ps1

.NOTES
    No network connectivity or tenant access required.
    All inputs are local files -- run offline.

    Input files:
        src\input\dst-users-import_v02.csv
        src\input\shared-mailboxes-import.csv
        src\output\shared-mailboxes-inventory\shared-mailbox-permissions.csv
        src\output\shared-mailboxes-inventory\bittitan-shared-mapping.csv
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

# $PSScriptRoot is the src\ directory when script is in src\
$repoRoot = Split-Path $PSScriptRoot -Parent

$dstUsersPath   = Join-Path $repoRoot 'src\input\dst-users-import_v02.csv'
$sharedMbxPath   = Join-Path $repoRoot 'src\input\shared-mailboxes-import.csv'
$permissionsPath = Join-Path $repoRoot 'src\output\shared-mailboxes-inventory\shared-mailbox-permissions.csv'
$mappingPath     = Join-Path $repoRoot 'src\output\shared-mailboxes-inventory\bittitan-shared-mapping.csv'
$outputCsvPath   = Join-Path $repoRoot 'src\input\dst-shared-mailbox-permissions.csv'

# ---------------------------------------------------------------------------
# Step 1: Validate input files
# ---------------------------------------------------------------------------

Write-Step "Validating input files"

foreach ($path in @($dstUsersPath, $sharedMbxPath, $permissionsPath, $mappingPath)) {
    if (-not (Test-Path $path)) {
        throw "Required input file not found: $path"
    }
    Write-Info "Found: $path"
}

# ---------------------------------------------------------------------------
# Step 2: Build valid [Client] trustee set (users + shared mailboxes)
# ---------------------------------------------------------------------------

Write-Step "Building valid [Client] trustee set"

$validUPNs = [System.Collections.Generic.HashSet[string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase
)

$dstUsers = Import-Csv -Path $dstUsersPath -Encoding UTF8
foreach ($u in $dstUsers) {
    $validUPNs.Add($u.UserPrincipalName.Trim()) | Out-Null
}
Write-Info "[Client] users loaded        : $($dstUsers.Count)"

$sharedMbxData = Import-Csv -Path $sharedMbxPath -Encoding UTF8
foreach ($m in $sharedMbxData) {
    $validUPNs.Add($m.PrimarySmtpAddress.Trim()) | Out-Null
}
Write-Info "Shared mailboxes loaded  : $($sharedMbxData.Count)"
Write-Info "Total valid trustees     : $($validUPNs.Count)"

# ---------------------------------------------------------------------------
# Step 3: Build source-to-destination mailbox address map
# ---------------------------------------------------------------------------

Write-Step "Loading source-to-destination mailbox mapping"

$mbxMap = [System.Collections.Generic.Dictionary[string,string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase
)
$mappingData = Import-Csv -Path $mappingPath -Encoding UTF8
foreach ($row in $mappingData) {
    $mbxMap[$row.SourceEmail.Trim()] = $row.DestinationEmail.Trim()
}
Write-Info "Mailbox mappings loaded  : $($mbxMap.Count)"

# ---------------------------------------------------------------------------
# Step 4: Process permissions
# ---------------------------------------------------------------------------

Write-Step "Processing shared mailbox permissions"

$sourceRows = Import-Csv -Path $permissionsPath -Encoding UTF8
$keepRows   = [System.Collections.Generic.List[PSCustomObject]]::new()
$skipRows   = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($row in $sourceRows) {
    $sourceMailbox    = $row.Mailbox.Trim()
    $permission       = $row.Permission.Trim()
    $trustee          = $row.Trustee.Trim()
    $trusteeDestEmail = $row.TrusteeDestinationEmail.Trim()

    # Helper -- record a skipped row
    $addSkip = {
        param ([string]$reason, [string]$detail)
        $skipRows.Add([PSCustomObject]@{
            SourceMailbox    = $sourceMailbox
            Permission       = $permission
            Trustee          = $trustee
            TrusteeDestEmail = $trusteeDestEmail
            SkipReason       = $reason
            Detail           = $detail
        })
    }

    # --- 1. Map source mailbox to [Client] destination address ---
    if (-not $mbxMap.ContainsKey($sourceMailbox)) {
        & $addSkip 'NoMailboxMapping' "Source mailbox '$sourceMailbox' not in bittitan-shared-mapping.csv"
        continue
    }
    $destMailbox = $mbxMap[$sourceMailbox]

    # --- 2. Skip Windows SIDs ---
    if ($trustee -match '^S-1-5-') {
        & $addSkip 'SID' $trustee
        continue
    }

    # --- 3. Skip Entra object GUIDs ---
    if ($trustee -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
        & $addSkip 'GUID' $trustee
        continue
    }

    # --- 4. Skip external / cross-tenant accounts ---
    if ($trustee -match '@' -and $trustee -notmatch '@[client]\.com\.au$') {
        & $addSkip 'ExternalAccount' $trustee
        continue
    }

    # --- 5. Resolve "erp" alias-only (SendOnBehalf stores just the alias, not an email) ---
    $resolvedEmail = $trusteeDestEmail
    if ($trustee -ieq 'erp' -and -not ($trusteeDestEmail -match '@')) {
        $resolvedEmail = 'erp@[destination-tenant].onmicrosoft.com'
    }

    # --- 6. Skip display-name-only trustees (unresolvable without a UPN lookup) ---
    # MANUAL ACTION REQUIRED for these after go-live:
    #   "[User]" -> user@[destination-tenant].onmicrosoft.com
    #   "[User]"    -> user@[destination-tenant].onmicrosoft.com
    # Check the skipped CSV for all affected mailboxes and apply manually via EAC or script.
    if (-not ($resolvedEmail -match '@')) {
        & $addSkip 'DisplayNameTrustee' "No email address for '$trustee' -- apply manually (see SYNOPSIS for known mappings)"
        continue
    }

    # --- 7. Check trustee is a migrating user or shared mailbox ---
    if (-not $validUPNs.Contains($resolvedEmail)) {
        & $addSkip 'TrusteeNotMigrating' "$resolvedEmail is not in dst-users-import_v02.csv or shared-mailboxes-import.csv"
        continue
    }

    # --- Include this row ---
    $keepRows.Add([PSCustomObject]@{
        SharedMailboxDestination = $destMailbox
        Permission               = $permission
        TrusteeDestinationEmail  = $resolvedEmail
    })
}

Write-Info "Permissions reviewed     : $($sourceRows.Count)"
Write-Info "  Included               : $($keepRows.Count)"
Write-Info "  Skipped                : $($skipRows.Count)"

# ---------------------------------------------------------------------------
# Step 5: Write output files
# ---------------------------------------------------------------------------

Write-Step "Writing output files"

$timestamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir  = Join-Path $repoRoot "src\output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
$skippedPath = Join-Path $outputDir 'shared-mailbox-permissions-skipped.csv'

$keepRows | Export-Csv -Path $outputCsvPath -NoTypeInformation -Encoding UTF8
Write-Info "Output (apply)           : $outputCsvPath ($($keepRows.Count) rows)"

$skipRows | Export-Csv -Path $skippedPath -NoTypeInformation -Encoding UTF8
Write-Info "Skip audit log           : $skippedPath ($($skipRows.Count) rows)"

# ---------------------------------------------------------------------------
# Skip reason breakdown
# ---------------------------------------------------------------------------

Write-Host ""
Write-Host "  Skip reason breakdown:" -ForegroundColor Yellow
$skipRows | Group-Object SkipReason | Sort-Object Count -Descending | ForEach-Object {
    Write-Host ("    {0,-22} {1,3}" -f $_.Name, $_.Count)
}

$manualRows = $skipRows | Where-Object { $_.SkipReason -eq 'DisplayNameTrustee' }
if ($manualRows) {
    Write-Host ""
    Write-Host "  *** MANUAL ACTION REQUIRED ***" -ForegroundColor Red
    Write-Host "  The following permission rows could not be resolved automatically." -ForegroundColor Red
    Write-Host "  Apply them manually in EAC or via Set-Mailbox / Add-MailboxPermission" -ForegroundColor Red
    Write-Host "  after Go-Live:" -ForegroundColor Red
    $manualRows | ForEach-Object {
        Write-Host ("    [{0}] {1} <- {2}" -f $_.Permission, $_.SourceMailbox, $_.Trustee) -ForegroundColor Yellow
    }
    Write-Host ""
    Write-Host "  Known display-name -> UPN mappings:" -ForegroundColor Yellow
    Write-Host "    [User] -> user@[destination-tenant].onmicrosoft.com" -ForegroundColor Yellow
    Write-Host "    [User]    -> user@[destination-tenant].onmicrosoft.com" -ForegroundColor Yellow
}

Write-Host @"

==============================================================
  New-DstSharedMailboxPermissionsCsv complete -- $timestamp
==============================================================
  Permissions included   : $($keepRows.Count)
  Permissions skipped    : $($skipRows.Count)

  Output (ready to apply): $outputCsvPath
  Skip audit log         : $skippedPath

  NEXT STEP (pilot -- Location1 North Branch):
    pwsh -File .\src\Set-DstSharedMailboxPermissions.ps1 ``
         -PilotMailbox Location1North@[destination-tenant].onmicrosoft.com

  FULL RUN (after pilot confirmed):
    pwsh -File .\src\Set-DstSharedMailboxPermissions.ps1
==============================================================
"@

# OneDrive Intune Configuration Profile

This document covers the OneDrive Settings Catalog profile across both tenants. The [Client] profile is a direct port of the [Source Tenant] source profile; the only change required was the KFM tenant ID.

| Field              | [Source Tenant] (source)                                        | [Client] (deployed)                                            |
| ------------------ | --------------------------------------------------------------- | -------------------------------------------------------------- |
| **Profile name**   | `OneDrive`                                                      | `CFG-[Client]-OneDrive`                                        |
| **Type**           | Settings Catalog (MDM)                                          | Settings Catalog (MDM)                                         |
| **Platform**       | Windows 10 / 11                                                 | Windows 10 / 11                                                |
| **Tenant**         | [SOURCE-TENANT-DOMAIN] (`[source-tenant-id]`) | [Client] (`[destination-tenant-id]`)              |
| **Profile ID**     | `[GUID]`                          | assigned on import 2026-03-20                                  |
| **Assignment**     | All managed devices ([Source Tenant])                           | `GRP-[Client]-AutopilotDevices` — assigned ✅                   |
| **Go-live status** | —                                                               | Completed 31 March 2026 (scope creep — initially out of scope) |
| **Last updated**   | —                                                               | 2026-04-09                                                     |
| **Status**         | Source — exported 2026-03-10                                    | Deployed ✅ — assigned and confirmed post go-live               |

---

## [Source Tenant] Source Profile

### Purpose

Configures the OneDrive sync client on [Source Tenant]-managed Windows devices via MDM. Automates the OneDrive sign-in experience, ensures user files are backed up to OneDrive, and enforces corporate data boundaries. Requires no user interaction to activate.

Because KFM was active in the [Source Tenant] tenant, users' Desktop/Documents/Pictures content was already synced to [Source Tenant] OneDrive — this is the source for the BitTitan MigrationWiz OneDrive migration workstream into [Client].

### Settings (6 total)

#### 1. Silent Account Configuration — **Enabled**

> Policy: `SilentAccountConfig`

Automatically signs the user into the OneDrive sync client using their Windows login credentials (SSO via Entra ID). The user does not see a sign-in prompt. This is the primary enabler of zero-touch OneDrive activation on a freshly enrolled device.

---

#### 2. Known Folder Move — Silent (No Wizard) — **Enabled**

> Policy: `KFMOptInNoWizard`
> Tenant ID: `[source-tenant-id]` ([Source Tenant])
> Folders: Desktop, Documents, Pictures

Silently redirects the user's Desktop, Documents, and Pictures Windows shell folders to OneDrive without any user prompt or wizard. Files in these folders are automatically synced to the cloud. Users see no interruption; the folders continue to appear at their usual locations in File Explorer.

> **Migration note — tenant ID is hardcoded.**
> The [Source Tenant] tenant ID is embedded in this setting. When porting to [Client], this value must be updated to the [Client] tenant GUID before deployment, otherwise KFM silent enrolment will fail silently.

---

#### 3. Known Folder Move — Opt-In Wizard — **Enabled**

> Policy: `KFMOptInWithWizard`
> Tenant ID textbox: *(empty)*

Displays an opt-in wizard inviting the user to redirect their known folders to OneDrive. Configured alongside the silent KFM (setting 2) as a visible fallback for any scenario where the silent enrolment does not trigger. The blank tenant ID field means the wizard targets the tenant the user is already signed into.

---

#### 4. Files On Demand — **Enabled**

> Policy: `FilesOnDemandEnabled`

Files stored in OneDrive appear as placeholder icons in File Explorer without being downloaded to local disk until accessed. Reduces local storage consumption while keeping the full OneDrive file tree browsable. Files are downloaded on first open.

---

#### 5. Disable Personal OneDrive Sync — **Enabled**

> Policy: `DisablePersonalSync`

Prevents users from signing a personal (consumer) Microsoft account into the OneDrive sync client on the device. Users can only sync their corporate OneDrive. Enforces the corporate data boundary and prevents accidental upload of company files to a personal account.

---

#### 6. Shared Content Delete Confirmation — **Enabled**

> Policy: `SharedContentDeleteConfirmation`

Displays a confirmation dialog when a user attempts to delete a file or folder shared with other people. Prevents accidental deletion of shared content by prompting the user to confirm the impact before the delete proceeds.

---

### Overall Effect

When applied to a device, this profile delivers the following end-user experience:

1. After enrolment and sign-in, **OneDrive opens automatically** — no credential prompt.
2. The user's **Desktop, Documents, and Pictures folders** are silently redirected to OneDrive cloud storage. Files already in those folders begin syncing immediately.
3. All OneDrive files are visible in File Explorer as **cloud placeholders** — local disk is not consumed until a file is opened.
4. The user **cannot connect a personal Microsoft account** to OneDrive on this device.
5. A **warning is shown** before deleting any file shared with colleagues.

---

## [Client] Profile

### Changes from [Source Tenant]

The [Client] profile is identical to the [Source Tenant] source profile except for one field:

| Setting | [Source Tenant] value | [Client] value |
|---------|-----------|-----------------|
| KFM Silent — Tenant ID (`KFMOptInNoWizard`) | `[source-tenant-id]` | `[destination-tenant-id]` |

All other settings are tenant-neutral and were applied as-is.

> **KFM scope note:** Known Folder Move is deferred / out of scope for this engagement. The settings are in the profile and correctly configured for [Client] — they will activate on enrolled devices once the profile is assigned. No profile change is needed to activate KFM later.

### Settings (6 total)

| # | Policy | Setting name | Value | Scope |
|---|--------|-------------|-------|-------|
| 1 | `SilentAccountConfig` | Silent Account Configuration | Enabled | Device |
| 2 | `KFMOptInNoWizard` | Known Folder Move — Silent (no wizard) | Enabled — Desktop, Documents, Pictures; Tenant ID: `[destination-tenant-id]` | Device |
| 3 | `KFMOptInWithWizard` | Known Folder Move — Opt-in Wizard | Enabled; Tenant ID textbox: *(empty)* | Device |
| 4 | `FilesOnDemandEnabled` | Files On Demand | Enabled | Device |
| 5 | `DisablePersonalSync` | Disable Personal OneDrive Sync | Enabled | User |
| 6 | `SharedContentDeleteConfirmation` | Shared Content Delete Confirmation | Enabled | Device |

### How It Was Imported

#### Step 1 — Export from [Source Tenant]

`Get-SrcIntuneProfile.ps1` queried Graph API for the [Source Tenant] `OneDrive` Settings Catalog profile and wrote the result (with an `exportMeta` wrapper) to:

```
src/output/intune/intune-profile-OneDrive-catalog.json
```

#### Step 2 — Clean and update the JSON

Graph API rejects the `exportMeta` wrapper and read-only fields (`id`, `createdDateTime`, `lastModifiedDateTime`, `settingCount`) on import. These were stripped. The one tenant-specific field was updated:

| Field | Location in JSON | Old value ([Source Tenant]) | New value ([Client]) |
|-------|-----------------|-----------------|----------------------|
| KFM Tenant ID | `settings[3].settingInstance.choiceSettingValue.children[4].simpleSettingValue.value` | `[source-tenant-id]` | `[destination-tenant-id]` |

Cleaned payload saved as:

```
src/output/intune/intune-profile-OneDrive-dst-newco.json
```

#### Step 3 — Import via Graph API

`Import-DstIntuneOneDriveProfile.ps1` authenticated to the [Client] tenant interactively and posted the JSON to:

```
POST https://graph.microsoft.com/beta/deviceManagement/configurationPolicies
```

The script output the new profile GUID and a direct Intune portal link on success.

### Assignment

The profile is not yet assigned. To assign to all [Client] Autopilot devices:

1. Sign in to Intune portal with your [Client] Global or Intune Admin account
2. Go to **Devices** → **Configuration**
3. Locate the `CFG-[Client]-OneDrive` profile
4. Click the profile name → **Properties** → **Assignments** → **Edit**
5. Under **Included groups**, click **Add groups** → select `GRP-[Client]-AutopilotDevices`
6. Click **Review + save** → **Save**

### Verification

After assignment, confirm settings applied on a test device:

- [ ] Sign into test device as a [Client] user after Autopilot enrolment
- [ ] OneDrive opens automatically — no sign-in prompt shown
- [ ] Desktop, Documents, Pictures folders show the OneDrive sync icon in File Explorer
- [ ] Files on Demand: OneDrive files show cloud placeholder icons (not fully downloaded)
- [ ] Attempting to add a personal Microsoft account to OneDrive is blocked
- [ ] In Intune portal: profile shows status **Succeeded** for the test device under **Device status**

---

## Related Artefacts

| Artefact                                                    | Purpose                                                                                     |
| ----------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `src/output/intune/intune-profile-OneDrive-catalog.json`    | Raw export from [Source Tenant] (with exportMeta wrapper)                                   |
| `src/output/intune/intune-profile-OneDrive-dst-newco.json` | Cleaned Graph-API-ready payload for [Client] (tenant ID updated, read-only fields stripped) |
| `src/endpoint-mgmt/Import-DstIntuneOneDriveProfile.ps1`     | Import script — authenticates to [Client], POSTs profile via Graph API                      |
| `src/endpoint-mgmt/Get-SrcIntuneProfile.ps1`                | Export script used to extract the source profile from [Source Tenant]                       |

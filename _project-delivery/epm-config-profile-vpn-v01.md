# Intune Configuration Profile: Azure VPN Gateway

| Field                   | Value                                                                          |
| ----------------------- | ------------------------------------------------------------------------------ |
| **Source XML**          | `temp/[client]-AZ-VPN.xml`                                                     |
| **Intune XML**          | `temp/[client]-Intune-VPN.xml`                                                 |
| **Go-live status**      | Completed 31 March 2026                                                        |
| **Created**             | 2026-03-20                                                                     |
| **Last updated**        | 2026-04-09                                                                     |
| **Status**              | Deployed ✅                                                                     |

---

## Purpose

This profile deploys the **Azure VPN Gateway connection** to [Client] managed Windows devices via Intune. It configures the Azure VPN Client app (`Microsoft.AzureVpn`) with the [Client] VPN endpoint, Entra ID authentication, and Always On behaviour — so the VPN connects automatically when a device is outside the `[client-domain]` trusted network.

The VPN provides remote devices with access to Azure-hosted resources (Azure Files, internal DNS, application servers) using the same network path as on-site connectivity.

---

## Prerequisites

Before deploying this profile, confirm:

- [ ] **Azure VPN Client** app (`Microsoft.AzureVpn_8wekyb3d8bbwe`) is deployed to devices via Intune — Apps
- [ ] Devices are enrolled in Intune MDM (Entra-joined via Autopilot)
- [ ] Devices are running Windows 10 **19H2** (build 18363) or later — required by Azure VPN Client
- [ ] `GRP-[Client]-AutopilotDevices` group exists and contains the target devices

---

## How It Works

### Two XML formats — and why they are different

Azure exports a VPN profile in `AzVpnProfile` format (the native format for the Azure VPN Client app). This file works when **manually imported** into the Azure VPN Client, but **cannot be uploaded to Intune directly**.

Intune's VPNv2 CSP (the MDM channel for VPN profiles on Windows) requires a different outer wrapper — the `VPNProfile` format. The Azure `AzVpnProfile` XML must be **embedded inside** `<PluginProfile>/<CustomConfiguration>` within the outer `VPNProfile` structure. Uploading the raw Azure XML to Intune causes the VPNv2 CSP XML parser to fail (error `0x87d101f4`).

### Always On + TrustedNetworkDetection

With `<AlwaysOn>true</AlwaysOn>`, Windows automatically connects the VPN when the device is not on a trusted network. `<TrustedNetworkDetection>[client-domain]</TrustedNetworkDetection>` tells Windows to suppress the automatic connection when a DNS query for `[client-domain]` resolves — indicating the device is already on the corporate network.

### Profile name consistency

The string used in the OMA-URI path (`./User/Vendor/MSFT/VPNv2/**[client]VPN**/ProfileXML`) must be **identical** to the `<name>` tag inside the embedded `AzVpnProfile` XML. A mismatch causes deployment failure.

---

## Intune OMA-URI Settings

| Field | Value |
|-------|-------|
| **Name** | `[client]VPN` |
| **Description** | Azure VPN Gateway — Always On, Entra ID auth |
| **OMA-URI** | `./User/Vendor/MSFT/VPNv2/[client]VPN/ProfileXML` |
| **Data type** | String (XML file) |
| **File** | `temp/[client]-Intune-VPN.xml` |

---


## Intune Configuration Steps

### Step 1 — Remove any previously broken profile (if applicable)

If this profile was previously pushed to devices and failed (error `0x87d101f4`), clear it first before re-deploying:

1. Intune → Devices → Configuration profiles → **+ Create profile**
2. Platform: **Windows 10 and later** | Profile type: **Templates** → **Custom** → Create
3. Name it `[client]VPN-REMOVE` (temporary)
4. Configuration settings → **Add**:

| Field | Value |
|-------|-------|
| OMA-URI | `./User/Vendor/MSFT/VPNv2/[client]VPN` |
| Data type | String |
| Value | *(leave empty)* |

5. Assign to target group → **Create**
6. Wait for devices to sync and confirm the VPN profile is gone from **Settings → Network & Internet → VPN**
7. **Delete this cleanup profile** from Intune before proceeding

---

### Step 2 — Deploy the corrected profile

1. Intune → Devices → Configuration profiles → **+ Create profile**
2. Platform: **Windows 10 and later** | Profile type: **Templates** → **Custom** → **Create**
3. Give it a display name (e.g. `[client]VPN-AzureGateway`) and select **Next**
4. Configuration settings → **Add**:

| Field | Value |
|-------|-------|
| Name | `[client]VPN` |
| Description | Azure VPN Gateway — Always On, Entra ID auth |
| OMA-URI | `./User/Vendor/MSFT/VPNv2/[client]VPN/ProfileXML` |
| Data type | **String (XML file)** |
| File | Upload `temp/[client]-Intune-VPN.xml` |

5. Select **Add** → **Next**
6. Assignments → add `GRP-[Client]-AutopilotDevices` → **Next**
7. Applicability rules — leave blank → **Next**
8. **Review + create** → **Create**

---

## Verification

1. On a test device: Settings → Accounts → Access work or school → **Sync** (or wait for next Intune check-in cycle ~8 min)
2. In Intune: Devices → Configuration profiles → select the profile → **Device and user check-in status** — should show **Succeeded**
3. On the device: Settings → Network & Internet → VPN — `[client]VPN` should appear
4. Open **Azure VPN Client** — the `[client]VPN` connection should be listed
5. Disconnect from corporate Wi-Fi (or turn off trusted network) — VPN should connect automatically within ~30 seconds
6. Confirm internal DNS resolution: `nslookup <internal-host> 

---

## Troubleshooting

### Error 0x87d101f4 — VPNv2 CSP XML parse failure

| Cause | Fix |
|-------|-----|
| Raw `AzVpnProfile` XML uploaded without outer `VPNProfile` wrapper | Use `[client]-Intune-VPN.xml` (the wrapped version) — not the Azure-exported file |
| Profile name in OMA-URI does not match `<name>` tag in XML | Both must be `[client]VPN` — check carefully for typos |
| Old broken profile still present on device | Run the cleanup OMA-URI step above before re-deploying |
| File encoding issues | If the XML appears garbled in the Intune upload preview, copy content to a new plain UTF-8 text file, save as `.xml`, and re-upload |

### VPN does not connect automatically (Always On not working)

- Confirm the device is **not** on a network where `[client-domain]` resolves — if it does, Always On intentionally suppresses the connection (TrustedNetworkDetection is working correctly)
- Check that the Azure VPN Client app is installed: `Get-AppxPackage -Name Microsoft.AzureVpn`
- Verify Windows build is 19H2 or later: `winver`

### VPN connects but internal resources are unreachable

- Confirm split-tunnel routes are published by the Azure VPN Gateway (`includeroutes` is currently `nil` = full tunnel)
- Check that internal DNS servers `[IP-REDACTED]` and `[IP-REDACTED]` are reachable via the tunnel: `Test-NetConnection [IP-REDACTED] -Port 53`

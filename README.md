# M365-Tenant-Separation

PowerShell automation scripts and project delivery documentation for a Microsoft 365 tenant separation engagement — migrating users, mailboxes, SharePoint/OneDrive, and endpoint devices from a source M365 tenant to a new destination tenant.

> **Note:** All client identifiers (tenant names, domain names, GUIDs, IP addresses, personal names) have been replaced with generic placeholders (e.g. `[client-domain]`, `[destination-tenant]`, `[GUID]`).

## Repository structure

```
src/
  azure/          # Azure infrastructure inventory and reporting scripts
  endpoint-mgmt/  # Intune / Autopilot device and user management
  m365/           # Exchange Online, SharePoint, OneDrive, Teams migration scripts

_project-delivery/
  # Runbooks, as-built documents, SOPs, and design docs produced during delivery

_project-management/
  # Project tracking: next actions, delivery status, acceptance register
```

## Technologies

- PowerShell 7 / Microsoft Graph API
- Exchange Online / SharePoint Online / OneDrive / Teams
- Microsoft Entra ID (Azure AD)
- Microsoft Intune / Autopilot
- BitTitan MigrationWiz
- Azure (Storage, Networking, Backup, Monitoring)

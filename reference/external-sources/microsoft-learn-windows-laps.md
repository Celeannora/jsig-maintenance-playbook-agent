# Microsoft Learn — Windows LAPS Overview (What is Windows LAPS?) (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-overview
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-064 (Local Administrator Password Solution status/coverage review — IA-2/IA-5 local-credential hygiene) by documenting what Windows LAPS is, which platforms it supports, and the local-administrator-password-reuse risk it mitigates. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The Windows LAPS documentation area contains many additional pages (planning and deployment, policy settings, scenarios for Windows Server Active Directory vs. Microsoft Entra, CSP/ADM reference). Only the overview content — what Windows LAPS is, why it exists, and its supported platforms — is reproduced below. For the complete references, see the source URL above.

---

## What is Windows LAPS?

> "Windows Local Administrator Password Solution (Windows LAPS) is a Windows feature that automatically manages and backs up the password of a local administrator account on your Microsoft Entra-joined or Windows Server Active Directory-joined devices. You can also use Windows LAPS to manage and back up the Directory Services Restore Mode (DSRM) account password on your Windows Server Active Directory domain controllers."

> "Local administrator accounts often share the same password across many devices, which bad actors can exploit to move laterally across your environment. Windows LAPS helps you close that gap by regularly rotating each device's local administrator password, storing it securely, and letting authorized administrators retrieve it to sign in to or recover a device."

> "This article introduces the platforms that Windows LAPS supports, its key scenarios and benefits, and how it differs from the legacy Microsoft LAPS product, so that you can decide how to use Windows LAPS in your environment."

*Source: Microsoft Learn, "What is Windows LAPS?" — https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-overview*

## Windows LAPS supported platforms

> "Windows LAPS is available on the following OS platforms:"

**Windows client:**

> "Windows 11 23H2 and later.
> Other versions of Windows client that received the April 11, 2023 Update or later, including:
> - Windows 11 22H2 - April 11 2023 Update and later.
> - Windows 11 21H2 - April 11 2023 Update and later.
> - Windows 10 - April 11 2023 Update and later."

> "Windows 10 reached the end of support on October 14, 2025. Windows LAPS remains available only on Windows 10 devices that continue to receive updates, such as through the Extended Security Updates (ESU) program. [...] For new deployments, use Windows 11 or a supported version of Windows Server."

> "The Automatic Account Management settings in the Windows LAPS configuration service provider (CSP) require Windows 11, version 24H2 or later, or Windows Server 2025 or later."

**Windows Server:**

> "Windows Server 2025 and later.
> Windows Server Annual Channel for Containers, 23H2 and later.
> Other versions of Windows Server that received the April 11, 2023 Update or later, including:
> - Windows Server 2022 - April 11 2023 Update and later.
> - Windows Server 2019 - April 11 2023 Update and later."

*Source: Microsoft Learn, "What is Windows LAPS?" — https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-overview*

## Applicability (as stated on the page)

The page's "Applies to" line reads: "✅ Windows Server 2025, ✅ Windows Server 2022, ✅ Windows Server 2019, ✅ Windows 11, ✅ Windows 10".
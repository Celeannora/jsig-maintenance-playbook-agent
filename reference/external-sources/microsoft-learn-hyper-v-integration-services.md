# Microsoft Learn — Hyper-V Integration Services Reference (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/integration-services
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-068 (Hyper-V guest integration-services / snapshot-merge health check) as the authoritative reference for what each integration service does, its Windows service name, its Linux daemon name, and the impact on the virtual machine when it is disabled. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The full page documents every integration service in depth (including per-service history — "Added In" versions — and per-service impact notes), and links to the Windows Server guide on Managing integration services. Only the introduction and the quick-reference table of services are reproduced below. For the complete references, see the source URL above.

---

## Introduction

> "Integration services, often called integration components, are services that allow the virtual machine to communicate with the Hyper-V host. Many of these services are conveniences, while others are important to the virtual machine's ability to function correctly."

> "This article is a reference for each integration service available in Windows. It also acts as a starting point for information related to specific integration services or their history."

> "For more information, see the Windows Server guide on Managing integration services."

*Source: Microsoft Learn, "Hyper-V integration services" — https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/integration-services*

## Quick reference (table data as published on the page)

| Name | Windows Service Name | Linux Daemon Name | Description | Impact on VM when disabled |
|------|----------------------|-------------------|-------------|----------------------------|
| Hyper-V Heartbeat Service | vmicheartbeat | hv_utils | Reports that the virtual machine is running correctly. | Varies |
| Hyper-V Guest Shutdown Service | vmicshutdown | hv_utils | Allows the host to trigger virtual machines shutdown. | High |
| Hyper-V Time Synchronization Service | vmictimesync | hv_utils | Synchronizes the virtual machine's clock with the host computer's clock. | High |
| Hyper-V Data Exchange Service (KVP) | vmickvpexchange | hv_kvp_daemon | Provides a way to exchange basic metadata between the virtual machine and the host. | Medium |
| Hyper-V Volume Shadow Copy Requestor | vmicvss | hv_vss_daemon | Allows Volume Shadow Copy Service to back up the virtual machine without shutting it down. | Varies |
| Hyper-V Guest Service Interface | vmicguestinterface | hv_fcopy_daemon | Provides an interface for the Hyper-V host to copy files to or from the virtual machine. | Low |
| Hyper-V PowerShell Direct Service | vmicvmsession | not available | Provides a way to manage virtual machine with PowerShell without a network connection. | Low |

## Example per-service detail (heartbeat service, as published)

> "Hyper-V heartbeat service — Windows Service Name: vmicheartbeat. Linux Daemon Name: hv_utils. Description: Tells the Hyper-V host that the virtual machine has an operating system installed and that it booted correctly. Added In: Windows Server 2012, Windows 8. Impact: When disabled, the virtual machine can't report that the operating system inside of the virtual machine is operating correctly."

*Source: Microsoft Learn, "Hyper-V integration services" — https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/integration-services*

## Applicability (as stated on the page)

The page's "Applies to" line reads: "✅ Windows Server 2025, ✅ Windows Server 2022, ✅ Windows Server 2019, ✅ Windows Server 2016, ✅ Windows 11, ✅ Windows 10, ✅ Azure Local 2311.2 and later".
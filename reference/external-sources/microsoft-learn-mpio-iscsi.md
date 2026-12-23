# Microsoft Learn — Multipath I/O (MPIO) and iSCSI Storage Troubleshooting Guidance (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/troubleshoot/windows-server/backup-and-storage/windows-server-mpio-troubleshooting ; https://learn.microsoft.com/en-us/troubleshoot/windows-server/backup-and-storage/iscsi-storage-connectivity-troubleshooting
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-067 (MPIO / iSCSI storage-path health check) by documenting the Microsoft-published troubleshooting guidance for MPIO path loss and iSCSI storage connectivity — including the event IDs (153/129/140 and the disk/cluster family) and the `mpclaim -s -d` check the card's review relies on. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** Each source page contains the full troubleshooting checklist, additional known issues, and links to further guidance (driver updates, vendor DSM documentation, cluster validation). Only the introduction, known issues, and the core troubleshooting-checklist content relevant to path/storage health review are reproduced below. For the complete references, see the source URLs above.

---

## MPIO troubleshooting guidance (introduction)

> "In modern Windows Server environments (Hyper-V, clustering, and virtualization), Multipath I/O (MPIO) helps achieve storage high availability and fault tolerance. However, configuration issues, hardware compatibility issues, or interactions with third-party device-specific modules (DSMs) can make disks unavailable and cause performance issues, path loss, and unexpected outages. This article helps you to resolve MPIO storage path issues."

*Source: Microsoft Learn, "Multipath I/O (MPIO) Troubleshooting Guidance" — https://learn.microsoft.com/en-us/troubleshoot/windows-server/backup-and-storage/windows-server-mpio-troubleshooting*

### Known issues (MPIO page)

> "**After you update firmware, multipath disks are missing** — This issue affects some storage devices. Contact your storage vendor for support."

> "**In VMware or virtual environments, Event ID 153 recurs** — This behavior reflects a Storport driver issue. Make sure that your drivers are up to date. If the issue continues, contact your vendor for support."

### Troubleshooting checklist (MPIO page) — event monitoring step

> "Check Event Viewer and Device Manager, and run mpclaim -s -d at a Windows command prompt. Do you see any MPIO or storage errors? In particular, watch for the following events:"

> - "Event ID 153: 'The IO operation at logical block address... was retried.'"
> - "Event ID 129: 'Reset to device... was issued.'"
> - "Event ID 140: 'Device specified does not exist.'"
> - "Event ID 51, 55, 98, 1069, 1205, 5120, 5121, 5124. These events describe disk, file system, and cluster errors."

### Other checklist steps (MPIO page)

> "Check the Disk Management and Failover Cluster Manager tools. Additionally, check the settings of any affected virtual machines (VMs). Are disks or volumes missing?"

> "Are issues isolated to one cluster node, all nodes, or all servers?"

> "Check Server Manager. Are storage controller and network paths missing?"

> "If you're using third-party DSMs, check their documentation. Are they certified for your operating system version?"

> "Are there recent hardware changes, such as new or replaced cables, host bus adapters (HBA)s, or storage switches and zones?"

> "Did any devices get firmware or driver updates?"

> "Did any servers restart recently?"

> "Are the relevant Windows features, such as MPIO, installed? Are the related services running?"

## iSCSI storage connectivity troubleshooting guidance (summary)

> "SAN-based and iSCSI storage environments in Windows Server (2025, 2022, 2019, and 2016) are essential for clustering, high-availability, virtualization, and large-scale file services. However, these environments can experience various issues, from connectivity dropouts and disk corruption to performance degradation and cluster failures. Causes range from misconfiguration and driver-firmware mismatches to underlying network instability, hardware faults, and operating system or storage subsystem bugs. This article provides a step-by-step approach to diagnose and resolve common iSCSI, disk, and cluster-related failures to help you maintain high service availability, data integrity, and operational efficiency."

*Source: Microsoft Learn, "iSCSI Storage Connectivity Troubleshooting Guidance" — https://learn.microsoft.com/en-us/troubleshoot/windows-server/backup-and-storage/iscsi-storage-connectivity-troubleshooting*

### Troubleshooting checklist (iSCSI page) — key verification areas

> "**Networking** — Are iSCSI, management, and client networks segregated and correctly routed? Are maximum transmission units (MTUs), virtual LANs (VLANs), Jumbo Frames, and Flow Control/ROCE/PFC consistently configured?"

> "**Firmware and driver updates** — Are network adapters, storage controllers, and storage array firmware current and vendor-supported?"

> "**Storage infrastructure** — Are all iSCSI, multipath I/O (MPIO), and iSCSI target device drivers and tools up to date? Are all storage area network (SAN) zoning and logical unit number (LUN) masking correct?"

> "**Windows configuration** — Does the appropriate MPIO policy exist? Verify that disks and LUNs are visible and healthy in Disk Management. Are cluster and quorum configurations validated (Test-Cluster, validation reports)? Are antivirus exclusions set for storage and cluster paths? Is the correct Group Policy policy enabled for disk and volume access?"

> "**Backup and restore** — Does the VSS and backup configuration comply with storage guidelines? Are shadow copies and snapshots managed and not excessive?"

> "**Documentation and change log** — Are all infrastructure changes that occurred before the incident (updates, configuration edits, firmware, hardware swaps, and so on) documented?"
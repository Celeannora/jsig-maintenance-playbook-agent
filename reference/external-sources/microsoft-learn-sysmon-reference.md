# Microsoft Learn (Sysinternals) — Sysmon: System Monitor Overview and Capability Reference (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-082 (Sysmon configuration / log-pipeline health check) as Microsoft's official description of what Sysmon is, what it logs, and how its events are meant to be collected — the capability baseline the card's config review checks against. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The Sysmon page also links to the full Sysmon documentation (configuration reference, event ID table, v13/v14 schema notes) and the download itself. Only the introduction and the capabilities overview are reproduced below. For the complete references, see the source URL above.

---

## Introduction

> "System Monitor (Sysmon) is a Windows system service and device driver that, once installed on a system, remains resident across system reboots to monitor and log system activity to the Windows event log. It provides detailed information about process creations, network connections, and changes to file creation time. By collecting the events it generates using Windows Event Collection or SIEM agents and subsequently analyzing them, you can identify malicious or anomalous activity and understand how intruders and malware operate on your network. The service runs as a protected process, thus disallowing a wide range of user mode interactions."

> "Note that Sysmon does not provide analysis of the events it generates, nor does it attempt to hide itself from attackers."

*Source: Microsoft Learn (Sysinternals), "Sysmon" — https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon*

## Overview of Sysmon capabilities (as published)

> "Sysmon includes the following capabilities:"

> - "Logs process creation with full command line for both current and parent processes."
> - "Records the hash of process image files using SHA1 (the default), MD5, SHA256 or IMPHASH. Multiple hashes can be used at the same time."
> - "Includes a process GUID in process create events to allow for correlation of events even when Windows reuses process IDs."
> - "Includes a session GUID in each event to allow correlation of events on same logon session."
> - "Logs loading of drivers or DLLs with their signatures and hashes."
> - "Logs opens for raw read access of disks and volumes."
> - "Optionally logs network connections, including each connection's source process, IP addresses, port numbers, hostnames and port names."
> - "Detects changes in file creation time to understand when a file was really created. Modification of file create timestamps is a technique commonly used by malware to cover its tracks."
> - "Automatically reload configuration if changed in the registry."
> - "Rule filtering to include or exclude certain events dynamically."
> - "Generates events from early in the boot process to capture activity made by even sophisticated kernel-mode malware."

*Source: Microsoft Learn (Sysinternals), "Sysmon" — https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon*

## Usage (command-line options, as published)

> "Common usage featuring simple command-line options to install and uninstall Sysmon, as well as to check and modify its configuration:"

> - "Install: sysmon64 -i [<configfile>]"
> - "Update configuration: sysmon64 -c [<configfile>]"
> - "Install event manifest: sysmon64 -m"
> - "Print schema: sysmon64 -s"
> - "Uninstall: sysmon64 -u [force]"

> "-c — Update configuration of an installed Sysmon driver or dump the current configuration if no other argument is provided. Optionally takes a configuration file."

*Source: Microsoft Learn (Sysinternals), "Sysmon" — https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon*

## Page metadata (as published at retrieval)

- Authors: "By Mark Russinovich and Thomas Garnier"
- "Published: December 15, 2026"
- Downloads offered: "Download Sysmon (3.5 MB)" and "Download Sysmon for Linux (GitHub)"
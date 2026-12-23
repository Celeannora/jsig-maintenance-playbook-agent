# Microsoft Learn — perfmon Command Reference (Performance Monitor / System Diagnostics Data Collector Set) (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/perfmon
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-069 (performance-counter baseline review) as Microsoft's command-line reference for launching Performance Monitor, Reliability Monitor, Resource View, and the System Diagnostics Data Collector Set (`perfmon /report`) from scripts or runbooks. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** Microsoft Learn's perfmon documentation is command-centric; this page documents the `perfmon` command's standalone-mode switches. No dedicated Learn page titled "performance counter baseline" was found via site search on 2026-12-22 (the nearest documented content is this command reference plus the System Diagnostics Data Collector Set it launches); counter-baseline thresholds themselves are organization-defined (ODP judgment). The complete page is reproduced below in substance — it is short. For the complete references, see the source URL above.

---

## perfmon

> "Start Windows Reliability and Performance Monitor in a specific standalone mode."

*Source: Microsoft Learn, "perfmon" — https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/perfmon*

### Syntax

> "perfmon </res|report|rel|sys>"

### Parameters

| Parameter | Description |
|-----------|-------------|
| /res | Starts the Resource View. |
| /report | Starts the System Diagnostics Data Collector Set and displays a report of the results. |
| /rel | Starts the Reliability Monitor. |
| /sys | Starts the Performance Monitor. |

### Related links (as published)

> "Command-Line Syntax Key · Windows Performance Monitor"

## Applicability (as stated on the page)

The page's "Applies to" line reads: "✅ Windows Server 2025, ✅ Windows Server 2022, ✅ Windows Server 2019, ✅ Windows Server 2016, ✅ Windows 11, ✅ Windows 10, ✅ Azure Local 2311.2 and later". The page's "Last updated on" stamp reads 2023-02-03.
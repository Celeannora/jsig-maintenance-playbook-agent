# Microsoft Learn — DNS Zone-Transfer Security Checks (Troubleshooting) and Zone XFR Event Logging (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-server/networking/dns/troubleshoot/troubleshoot-dns-server ; https://learn.microsoft.com/en-us/windows-server/networking/dns/dns-logging-and-diagnostics
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-076 (DNS zone-transfer / notify security check) by documenting (a) the Microsoft-published checks for zone-transfer security configuration — restricted transfer lists, refusing transfers for security, the Zone Transfers tab of zone properties — and (b) the DNS Server Zone XFR analytic-log events (requests, notifications, and ACKs) used to observe transfer/notify activity. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — EXCERPT + NEAREST-DOCUMENTED-ANALOGUE FLAG.** As of 2026-12-22, Microsoft Learn has **no dedicated "DNS zone-transfer security" page** (site search for "zone transfer", "secure zone transfers", and "DNS zone transfer security" surfaced no dedicated page — verified this session). The nearest documented content is the "Zone Transfer Problems" section of the DNS troubleshooting article (which covers the transfer-security configuration checks below) and the DNS logging/diagnostics article (Zone XFR event table). This is the nearest-documented-analogue pattern required by the repository's citation rules. Only the relevant sections are reproduced below.

---

## Zone Transfer Problems (from "Troubleshooting DNS Servers")

> "Run the following checks:"

> - "Check Event Viewer for both the primary and secondary DNS server."
> - "Check the primary server to see whether it's refusing to send the transfer for security."
> - "Check the Zone Transfers tab of the zone properties in the DNS console. If the server restricts zone transfers to a list of servers, such as those listed on the Name Servers tab of the zone properties, make sure that the secondary server is on that list. Make sure that the server is configured to send zone transfers."
> - "Check the primary server for problems by following the steps in the Check DNS server problems section. When you're prompted to perform a task on the client, perform the task on the secondary server instead."
> - "Check whether the secondary server is running another DNS server implementation, such as BIND. If it is, the problem might have one of the following causes:
>   - The Windows primary server might be configured to send fast zone transfers, but the third-party secondary server might not support fast-zone transfers. If this is the case, disable fast-zone transfers on the primary server from within the DNS console by selecting the Enable Bind secondaries check box on the Advanced tab of the properties for your server."

*Source: Microsoft Learn, "Troubleshooting DNS Servers" — https://learn.microsoft.com/en-us/windows-server/networking/dns/troubleshoot/troubleshoot-dns-server*

### Secondary-zone serial / forced-transfer check (same article)

> "On the secondary server, force a zone transfer from within the DNS console or by running the following command: `dnscmd /zonerefresh <zone name>` [...] Examine the secondary server again to see whether the zone was transferred correctly. If not, you probably have a zone transfer problem."

*Source: Microsoft Learn, "Troubleshooting DNS Servers" — https://learn.microsoft.com/en-us/windows-server/networking/dns/troubleshoot/troubleshoot-dns-server*

## Zone XFR events (from "Enable DNS Logging and Diagnostics in Windows Server")

The article's event-table rows for the Zone XFR family (event IDs, names, and message formats transcribed verbatim from the fetched page text):

| ID | Event name | Log | Message format (as published) |
|----|-----------|-----|-------------------------------|
| 265 | IXFR request out | Zone XFR | `IXFR_REQ_OUT: TCP=%1; InterfaceIP=%2; Source=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; PacketData=%9` |
| 266 | IXFR request in | Zone XFR | `IXFR_REQ_RECV: TCP=%1; InterfaceIP=%2; Source=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; PacketData=%9` |
| 267 | IXFR response out | Zone XFR | `IXFR_RESP_OUT: TCP=%1; InterfaceIP=%2; Destination=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; RCODE=%8; PacketData=%10` |
| 268 | IXFR response in | Zone XFR | `IXFR_RESP_RECV: TCP=%1; InterfaceIP=%2; Destination=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; RCODE=%8; PacketData=%10` |
| 269 | AXFR request out | Zone XFR | `AXFR_REQ_OUT: TCP=%1; Source=%2; InterfaceIP=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; PacketData=%9` |
| 270 | AXFR request in | Zone XFR | `AXFR_REQ_RECV: TCP=%1; Source=%2; InterfaceIP=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; PacketData=%9` |
| 271 | AXFR response out | Zone XFR | `AXFR_RESP_OUT: TCP=%1; InterfaceIP=%2; Destination=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; RCODE=%8` |
| 272 | AXFR response in | Zone XFR | `AXFR_RESP_RECV: TCP=%1; InterfaceIP=%2; Destination=%3; QNAME=%4; XID=%5; ZoneScope=%6; Zone=%7; RCODE=%8` |
| 273 | XFR notification in | Zone XFR | `XFR_NOTIFY_RECV: Source=%1; InterfaceIP=%2; QNAME=%3; ZoneScope=%4; Zone=%5; PacketData=%7` |
| 274 | XFR notification out | Zone XFR | `XFR_NOTIFY_OUT: Destination=%1; InterfaceIP=%2; QNAME=%3; ZoneScope=%4; Zone=%5; PacketData=%7` |
| 275 | XFR notify ACK in | Zone XFR | `XFR_NOTIFY_ACK_IN: Source=%1; InterfaceIP=%2; PacketData=%4` |
| 276 | XFR notify ACK out | Zone XFR | `XFR_NOTIFY_ACK_OUT: Destination=%1; InterfaceIP=%2; Zone=%3; PacketData=%5` |

All Zone XFR rows above are listed as "Informational" severity in the page's table.

> "Audit events include operational events such as dynamic updates, zone transfers, and DNSSEC zone signing and unsigning."

*Source: Microsoft Learn, "Enable DNS Logging and Diagnostics in Windows Server" — https://learn.microsoft.com/en-us/windows-server/networking/dns/dns-logging-and-diagnostics*
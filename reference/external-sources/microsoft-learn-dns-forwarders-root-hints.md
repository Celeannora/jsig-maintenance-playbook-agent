# Microsoft Learn — DNS Forwarding and Fallback: Server-Level Forwarders, Conditional Forwarders, and Root Hints (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-server/networking/dns/forwarding
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-077 (DNS forwarders / root-hints configuration review) as Microsoft's documentation of how DNS Server selects among conditional forwarders, delegations, server-level forwarders, and root hints when processing recursive queries — the exact configuration surface the card checks. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The full page also covers timeout/fallback settings in depth (`ForwardDelegations`, recursion timeout behavior) and the interaction of these mechanisms with DNS policies. Only the introduction and the resolution-path selection content — the forwarder/root-hint decision order — is reproduced below. For the complete references, see the source URL above.

---

## Introduction

> "DNS forwarding is a name-resolution process in which one DNS server sends a recursive query to another DNS server that acts as a forwarder. DNS Server can use server-level forwarders for general name resolution and conditional forwarders for selected DNS namespaces. Understanding how forwarding interacts with delegations, root hints, and timeouts helps you predict which server receives a query and when resolution can continue on another path."

> "This article explains how DNS Server selects among locally available data, conditional forwarders, delegations, server-level forwarders, and root hints when it processes recursive client queries. It also explains how timeout and fallback settings affect whether resolution continues or returns a failure."

*Source: Microsoft Learn, "DNS Forwarding and Fallback in Windows Server" — https://learn.microsoft.com/en-us/windows-server/networking/dns/forwarding*

## How DNS Server selects a resolution path

> "When DNS Server receives a recursive query from a client, it evaluates locally available data and then selects an applicable resolution path. The path depends on the zones that DNS Server hosts and its conditional forwarder, delegation, server-level forwarder, and root hint configuration."

> "The distinction between a terminal response and no response is central to this selection process. A DNS response such as NXDOMAIN or NODATA is a valid, terminal response and doesn't normally trigger fallback. Fallback generally applies when a configured server doesn't respond or when DNS Server classifies a result as retryable."

> "This resolution order applies when you disable ForwardDelegations. DNS policies and other DNS features can affect the path for a specific query."

The page presents an ordered selection procedure. The forwarder and root-hint steps — the steps most relevant to this card — are quoted verbatim below; the procedure also includes earlier steps covering locally available data, conditional forwarders, and delegations that are not reproduced here (consult the live page for the complete ordered list):

> "Use server-level forwarders. If no conditional forwarder or applicable delegation controls the query, the server uses its configured server-level forwarders in the active order and subject to the configured timeouts."

> "Use root hints when the configuration permits. If the server exhausts its server-level forwarders, it can fall back to root hints when the server configuration enables recursion and root hint fallback and the overall recursion timeout hasn't expired. If the server has no configured server-level forwarders, root hints can provide the starting point for iterative resolution."

> "Return the result or a failure. The server returns the result from the selected path."

*Source: Microsoft Learn, "DNS Forwarding and Fallback in Windows Server" — https://learn.microsoft.com/en-us/windows-server/networking/dns/forwarding*
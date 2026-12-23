# Microsoft Learn — Windows Event Forwarding (WEF) Approach and Wecutil Subscription Management (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows/security/operating-system-security/device-management/use-windows-event-forwarding-to-assist-in-intrusion-detection ; https://learn.microsoft.com/en-us/windows/win32/wec/wecutil
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-081 (Windows Event Forwarding / log-pipeline health check) by documenting the WEF→WEC forwarding model (operational/administrative events forwarded from sources to a collector, Baseline vs. Suspect subscriptions) and the `wecutil.exe` commands used to enumerate and inspect event subscriptions on a collector — the state checks the card automates. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The WEF article is a long reference-implementation guide (subscription XML, event-channel configuration, SEM/MapReduce architecture discussion); the wecutil page documents every subcommand and option. Only the forwarding model, the subscription concept, and the wecutil enumeration/configuration commands relevant to verifying forwarding state are reproduced below. For the complete references, see the source URLs above.

---

## Windows Event Forwarding model

> "Windows Event Forwarding (WEF) reads any operational or administrative event logged on a device in your organization and forwards the events you choose to a Windows Event Collector (WEC) server."

> "To accomplish this functionality, there are two different subscriptions published to client devices - the Baseline subscription and the suspect subscription. The Baseline subscription enrolls all devices in your organization, and a Suspect subscription only includes devices that have been added by you. The Suspect subscription collects more events to help build context for system activity and can quickly be updated to accommodate new events and/or scenarios as needed without impacting baseline operations."

*Source: Microsoft Learn, "Use Windows Event Forwarding to help with intrusion detection" — https://learn.microsoft.com/en-us/windows/security/operating-system-security/device-management/use-windows-event-forwarding-to-assist-in-intrusion-detection*

> "Learn about an approach to collect events from devices in your organization. This article talks about events in both normal operations and when an intrusion is suspected."

## Wecutil.exe — managing event subscriptions on the collector

> "Wecutil.exe is a Windows Event Collector utility that enables an administrator to create and manage subscriptions to events forwarded from remote event sources that support the WS-Management protocol. Commands, options, and option values are case-insensitive for this utility."

> "If you receive a message that says 'The RPC server is unavailable' or 'The interface is unknown' when you try to run wecutil, then you need to start the Windows Event Collector service (wecsvc). To start wecsvc, at an elevated command prompt type net start wecsvc ."

*Source: Microsoft Learn, "Wecutil.exe" — https://learn.microsoft.com/en-us/windows/win32/wec/wecutil*

### List existing subscriptions

> "The following syntax is used to list existing remote event subscriptions."

> "wecutil { es | enum-subscription }"

### Get subscription configuration

> "The following syntax is used to display remote event subscription configuration data."

> "wecutil { gs | get-subscription } SUBSCRIPTION_ID [/f:VALUE [/u:VALUE] ...]"

> "SUBSCRIPTION_ID — A string that uniquely identifies a subscription. This identifier is specified in the SubscriptionId element in the XML configuration file used to create the subscription."

> "/f: VALUE — A value that specifies the output of the subscription configuration data. VALUE can be 'XML' or 'Terse', and the default is 'Terse'. If VALUE is 'XML', then the output is printed in 'XML' format."

*Source: Microsoft Learn, "Wecutil.exe" — https://learn.microsoft.com/en-us/windows/win32/wec/wecutil*
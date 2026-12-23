# Microsoft Learn — Exchange ActiveSync in Exchange Server: Overview, Management, and Device Access (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/exchange/clients/exchange-activesync/exchange-activesync
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-084 (Exchange ActiveSync mobile-device access review) by documenting what Exchange ActiveSync is, how it is enabled and managed (user-level enablement, device policies, remote wipe, device access rules), and the device-access control surface — the inventory/policy state the card reviews. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The full page continues with detailed procedures (creating device access rules, per-user ActiveSync management, policy configuration). Only the overview, feature list, management summary, and device-access/security sections are reproduced below. For the complete references, see the source URL above.

---

## Overview

> "Exchange ActiveSync is an Exchange synchronization protocol that's optimized to work together with high-latency and low-bandwidth networks. The protocol, based on HTTP and XML, lets mobile phones access an organization's information on a server that's running Microsoft Exchange."

> "Exchange ActiveSync lets mobile phone users access their email, calendar, contacts, and tasks, and lets them continue to access this information when they're working offline."

> "Standard encryption services add security to mobile communication with the server. You can configure Exchange ActiveSync to use Secure Sockets Layer (SSL) encryption for communications between the Exchange server and the mobile device."

> "Exchange ActiveSync does not support shared mailboxes or delegate access." *(published as a Note callout)*

*Source: Microsoft Learn, "Exchange ActiveSync in Exchange Server" — https://learn.microsoft.com/en-us/exchange/clients/exchange-activesync/exchange-activesync*

## Features in Exchange ActiveSync (selected, as published)

> "Exchange ActiveSync provides the following:" — including "Support for HTML messages", "Conversation grouping of email messages", "Synchronization of Short Message Service (SMS) messages with a user's Exchange mailbox", "Enhanced device security through password policies", "Autodiscover for over-the-air provisioning", "Direct Push", and others. *(The published list is longer; the items above are quoted verbatim from it.)*

## Managing Exchange ActiveSync

> "By default, Exchange ActiveSync is enabled. All users who have an Exchange mailbox can synchronize their mobile device with the Microsoft Exchange server."

> "You can perform the following Exchange ActiveSync tasks:"

> - "Enable and disable Exchange ActiveSync for users"
> - "Set policies such as minimum password length, device locking, and maximum failed password attempts"
> - "Initiate a remote wipe to clear all data from a lost or stolen mobile phone"
> - "Run a variety of reports for viewing or exporting into a variety of formats"
> - "Control which types of mobile devices can synchronize with your organization through device access rules"

## Managing mobile device access in Exchange ActiveSync

> "You can control which mobile devices can synchronize with Exchange Server. You do this by monitoring new mobile devices as they connect to your organization or by setting up rules that determine which types of mobile devices are allowed to connect. Regardless of the method you choose to specify which mobile devices can synchronize, you can approve or deny access for any specific mobile device for a specific user at any time."

## Device security features in Exchange ActiveSync

> "In addition to the ability to configure security options for communications between the Exchange server and your mobile devices, Exchange ActiveSync offers the following features to enhance the security of mobile devices:"

> - "Remote wipe: If a mobile device is lost, stolen, or otherwise compromised, you can issue a remote wipe command from the Exchange Server computer or from any Web browser by using Outlook Web App. This command erases all data from the mobile device."
> - "Device password policies: Exchange ActiveSync lets you configure several options for device passwords." — including "Minimum password length (characters)" ("The default length is 4 characters, but as many as 18 can be included.") and "Minimum number of character sets" (password complexity forcing different character sets).

*Source: Microsoft Learn, "Exchange ActiveSync in Exchange Server" — https://learn.microsoft.com/en-us/exchange/clients/exchange-activesync/exchange-activesync*

## Applicability (as stated on the page)

The page's "APPLIES TO" line reads: "2016 2019 Subscription Edition".
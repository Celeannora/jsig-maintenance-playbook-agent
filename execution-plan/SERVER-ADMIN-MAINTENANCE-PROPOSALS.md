# Server-Administrator Maintenance — Wave 3 Proposals (APPROVED & BUILT 2026-12-20)

> **Status: APPROVED and BUILT 2026-12-20.** The user approved building all 29 candidates (OPS-057…085) in Tier 1 → 2 → 3 order, with **OPS-085 folded into MRC-OPS-014** as a DAG extension rather than built as a standalone card. 28 new Guide cards (MRC-OPS-057…084) and 25 companion PowerShell scripts now exist; the tasking generator and `mrc-cards/README.md` / `scripts/README.md` indexes are updated. See [`PROGRESS.md`](../PROGRESS.md) for the changelog. Originally requested 2026-12-20 to identify further server-administrator maintenance beyond the 34 current ops cards and the 22 already-proposed candidates (OPS-035…056 in [`MRC-COVERAGE-REVIEW.md`](MRC-COVERAGE-REVIEW.md) Part B and [`OPERATIONAL-MAINTENANCE-REVIEW.md`](OPERATIONAL-MAINTENANCE-REVIEW.md) Part 2), and submit for approval before building. Written per AGENTS.md rules 1 (every cadence cites an in-repo source or is ODP-flagged) and 6 (planning-only).

## 0. Method and de-duplication

Each candidate below was checked against: the 34 existing ops cards, the 22 proposed OPS-035…056, the 110 master cards (`master/INDEX.md`), and the 16 NET cards. Candidates are **not** duplicates; where a master-layer task already owns the JSIG-level obligation, the ops candidate is framed as the *server-administrator execution/enforcement layer* and cross-referenced. New IDs continue the append-only sequence: **OPS-057…085** (29 candidates).

**Honesty notes (rule 1):** items marked *[practice-based]* have no verbatim cadence/source in this repo; their cadence is "align with" an existing card or is an explicit ODP judgment. Items marked *[conditional]* depend on a technology this organization may or may not run — **verify applicability before building** (see §2).

---

## 1. Candidates by theme

### A. Account & privilege hygiene (server-side enforcement layer)

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-057 | **Dormant-account detection sweep** | AD users + computer accounts with no logon/auth in N days (e.g., `Search-ADAccount -AccountInactive`); disabled-not-deleted per policy; out-of-OU never-expire accounts flagged | Monthly (align OPS-008 stale-object cadence) | Yes | **T1** | AC-2 intent — [AC-2 crosswalk](../reference/crosswalk/controls/AC-2.xlsx); [IRS Pub 1075](../reference/external-sources/irs-publication-1075.md) inactive-account practice (nearest analogue); [AD account-mgmt cmdlets](../reference/external-sources/microsoft-learn-ad-account-management-cmdlets.md) |
| OPS-058 | **Domain privileged-group membership sweep** | Members of Domain/Enterprise Admins, Account/Group Operators, and other high-privilege groups vs. approved roster; orphaned/unexplained members; matches quarterly recertification evidence | Quarterly (align MRC-046/047/049 master review cadence) | Yes | **T1** | AC-6/IA-2 intent — [AC-6](../reference/crosswalk/controls/AC-6.xlsx), [IA-2](../reference/crosswalk/controls/IA-2.xlsx); master tasks MRC-046/047/049 own the governance review; this card is the recurring technical sweep. *Distinct from OPS-048 (local Administrators on servers).* |
| OPS-059 | **Built-in/administrator account hygiene** | Built-in `Administrator` renamed/disabled state, `Guest` disabled, no blank-password accounts, RID-500 state verified | Monthly (align OPS-027 cadence) | Yes | T2 | AC-6/IA-2 intent — [AC-6](../reference/crosswalk/controls/AC-6.xlsx); DoD STIG baselines ([STIG compilations](../reference/external-sources/dod-cyber-exchange-stig-compilations.md)) |
| OPS-060 | **Joiner/mover/leaver SLA audit** | Sampled audit: terminated accounts disabled within the org SLA, transfers reassessed, new hires provisioned correctly — reconciled against HR/termination feed | Monthly (align MRC-018/019/020 per-event tasks; ODP flag on sample size) | Partial (needs HR feed) | T2 | AC-2/PS intent — master tasks MRC-018/019/020; [IRS Pub 1075](../reference/external-sources/irs-publication-1075.md) account-management practices; [IRS safeguards audit](../reference/external-sources/irs-safeguards-audit-requirements.md) |

### B. Host security configuration (complements proposed B7–B10)

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-061 | **Local security-policy baseline comparison** | `secedit` export per server vs. golden baseline: lockout threshold, interactive logon rights, UAC settings, LSA protection (RunAsPPL), NTLM restrictions, guest state | Quarterly (align MRC-058 baseline/STIG verification cadence) | Yes | **T1** | CM-6 intent — [CM-6 crosswalk](../reference/crosswalk/controls/CM-6.xlsx); MRC-058 owns the JSIG-level obligation; [GPO management](../reference/external-sources/microsoft-learn-group-policy-management.md); [STIG compilations](../reference/external-sources/dod-cyber-exchange-stig-compilations.md) |
| OPS-062 | **Credential-protection state sweep** *[conditional: Win10/2016+ fleet]* | Credential Guard / VBS / Device Guard state, LSASS PPL, memory-protection settings across servers/workstations | Quarterly (align OPS-050 hardening cadence) | Yes | T2 | SC intent; *[practice-based]* — no repo source names it; ODP flag. [NIST 800-53 Rev.4 text](../reference/external-sources/nist-sp-800-53-rev4-controls.md) for nearest control language |
| OPS-063 | **PowerShell/WinRM logging & security config** | ScriptBlock + module logging enabled, transcription where required, WinRM Kerberos-only/allowed-hosts, no PowerShell 2.0 downgrade surface | Monthly (align OPS-023/026 weekly tooling cadence; ODP flag) | Yes | T2 | AU-12 intent — [AU-12 crosswalk](../reference/crosswalk/controls/AU-12.xlsx); feeds the OPS-053/B4 detection evidence chain; [STIG compilations](../reference/external-sources/dod-cyber-exchange-stig-compilations.md) |
| OPS-064 | **LAPS deployment/state review** *[conditional: if LAPS is the local-admin password solution]* | LAPS deployed on in-scope machines, password rotation working, no plaintext exposure | Monthly (align OPS-027 cadence) | Partial | T3 | *[practice-based — source-weak]*: no LAPS source exists in this repo; earlier reviews flagged this gap honestly. Build only if the org confirms LAPS is in the baseline; ODP flag on cadence |
| OPS-065 | **Time-synchronization health (PDCe + members)** | PDCe external/hierarchical NTP source configured and reachable; member offset within tolerance (`w32tm /stripchart`/`/query status`); offset-trend capture | Weekly (align MRC-021 daily master task at ops sweep scope; ODP flag) | Yes | **T1** | Anchor: master task **MRC-021** "Verify system clock/time-stamp synchronization" (daily, automated) — this is the ops-layer enforcement sweep; AU-8 intent — [AU-8 crosswalk](../reference/crosswalk/controls/AU-8.xlsx). *Resolves the earlier "source-weak w32tm" flag from MRC-COVERAGE-REVIEW.* |

### C. Storage, capacity & performance

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-066 | **Fleet disk-capacity trend/projection** | Per-volume free space + growth rate across the fleet; threshold alerts before exhaustion; extends OPS-009/017/031 (point-in-time) to trend | Monthly (align OPS-031 weekly share check at fleet scope; ODP flag) | Yes | T2 | *[practice-based]*; ODP flag |
| OPS-067 | **Storage path / multipath health** *[conditional: SAN/iSCSI usage]* | MPIO path failures, redundant-path verification, HBA/driver state | Monthly (ODP flag) | Partial (vendor tools vary) | T3 | *[practice-based]*; depends on SAN architecture — verify applicability first |
| OPS-068 | **Virtualization guest hygiene** *[conditional: VM fleet]* | Integration Services/VMBus version currency; **no orphaned snapshots/checkpoints on production VMs** (classic VSS/backup breaker — ties to OPS-046); VM time-sync source consistency | Monthly (align OPS-029 monthly patch cadence; ODP flag) | Partial | T2 | *[practice-based]*; Veeam guide ([Veeam user guide](../reference/external-sources/veeam-backup-replication-user-guide.md)) covers snapshot/backup interaction (nearest analogue) |
| OPS-069 | **Performance baseline/trend collection** | PerfMon data-collector review: CPU, memory, disk latency/queue anomalies vs. baseline; feeds capacity planning | Weekly collect / monthly review (ODP flag) | Yes | T3 | *[practice-based]*; ODP flag |

### D. Server lifecycle & inventory

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-070 | **Server inventory reconciliation sweep** | Discovered servers (AD + network scan) vs. inventory/CMDB: unmanaged servers, decommissioned-but-still-alive, missing monitoring/AV agent | Monthly (align MRC-035/037 monthly inventory tasks) | Yes | **T1** | CM-8 intent — master tasks MRC-001 (continuous), MRC-035/037 (monthly); [NIST 800-53 Rev.4 text](../reference/external-sources/nist-sp-800-53-rev4-controls.md) CM-8 (no CM-8 crosswalk workbook exists) |
| OPS-071 | **Decommission completeness audit** | For each decommissioned server: DNS records removed, AD objects cleaned (ties OPS-008), monitoring/AV unenrolled, licenses reclaimed (ties OPS-030), **media sanitized per policy** | Quarterly (align OPS-030 quarterly cadence) | Partial | T3 | [NIST SP 800-88 Rev.1 media sanitization](../reference/external-sources/nist-sp-800-88-rev1-media-sanitization.md); *[practice-based]* on the reconciliation steps |
| OPS-072 | **Host BIOS/driver/firmware currency** | Server BIOS, NIC, RAID-controller firmware vs. OEM baseline/advisories; complements OPS-028 (OOB-only) and OPS-029 (OS patching) | Quarterly (align MRC-043/044 monthly/quarterly integrity-update tasks; ODP flag) | Partial (WMI + vendor) | T2 | Anchor: master tasks MRC-043 (verify software/firmware integrity, monthly), MRC-044 (security-relevant firmware updates, monthly/30-day); in-repo OEM research already exists: [Dell BIOS reference guide](initial-system-validation/Dell-BIOS-Reference-Guide.html), [HPE BIOS reference guide](initial-system-validation/HP-BIOS-Reference-Guide.html), [ISV collection scripts](initial-system-validation/README.md); *[practice-based]* on OEM-currency cadence specifics |

### E. File / print / data services

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-073 | **Print-spooler hardening & hygiene** *[conditional: print services]* | `RestrictDriverInstallationToAdministrators` set, spooler service state on servers that don't need printing, driver inventory review (spooler is a known attack surface) | Quarterly (align OPS-050 hardening cadence) | Yes | T2 | [STIG compilations](../reference/external-sources/dod-cyber-exchange-stig-compilations.md) (print-spooler restrictions are standard STIG content); *[practice-based]* on inventory specifics |
| OPS-074 | **Shadow-copy / Previous-Versions state on file shares** | Shadow copies enabled + scheduled + capacity adequate on in-scope file shares — the user-visible recovery capability that rides on VSS (ties OPS-046) | Monthly (align OPS-031 weekly share check at monthly scope; ODP flag) | Yes | T3 | *[practice-based]*; VSS dependency anchor: OPS-046 |
| OPS-075 | **File-server DFSR replication health** *[conditional: file DFSR in use — distinct from SYSVOL DFSR in OPS-004]* | Replication state, backlog, conflict objects for file-share DFSR groups | Monthly (align OPS-004 weekly SYSVOL cadence; ODP flag) | Yes | T3 | *[practice-based]*; verify applicability first |

### F. DNS security configuration (server-hosted DNS)

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-076 | **DNS zone-transfer & notification security** | Zone transfers restricted (secure-only/ACL), notify lists sane, no open recursion to untrusted segments | Quarterly (align OPS-050 hardening cadence) | Yes | T2 | [STIG compilations](../reference/external-sources/dod-cyber-exchange-stig-compilations.md) (Windows DNS Server STIG content — nearest analogue); *[practice-based]* on exact thresholds |
| OPS-077 | **Conditional-forwarder / trust-point / root-hints audit** | Conditional forwarders point where intended, no stale entries, root-hints intact (extends the OPS-003 forwarder-extension proposal in OPERATIONAL-MAINTENANCE-REVIEW Part 1) | Quarterly (align OPS-003 weekly zone review at config scope; ODP flag) | Yes | T3 | [AD health monitoring](../reference/external-sources/microsoft-learn-active-directory-health-monitoring.md) (nearest analogue); *[practice-based]* |

### G. DR & resilience (ops layer; complements proposed OPS-035/B1 and OPS-046)

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-078 | **Immutable / offsite backup-copy verification** | A ransomware-resilient copy exists (immutable repository, air-gapped, or offline copy), retention-lock state verified, copy job succeeding — distinct from B1's job/catalog verification | Monthly (align MRC-030 monthly restore-test cadence; ODP flag) | Partial | **T1** | [Veritas NetBackup guide](../reference/external-sources/veritas-netbackup-administrators-guide.md) / [Veeam guide](../reference/external-sources/veeam-backup-replication-user-guide.md) (immutable/hardened-repository features, if the deployed solution supports them); MRC-030 owns the JSIG-level restore-test obligation |
| OPS-079 | **Recovery-media currency** | Windows Server recovery drive / WinPE ISO rebuilt after major updates; media tested bootable on a sample server | Quarterly + after major updates (ODP flag) | No (manual) | T3 | *[practice-based]*; ODP flag |
| OPS-080 | **DR / restore-drill evidence** | At least semi-annual drill evidence beyond MRC-030's monthly test: full-system restore or DC authoritative-restore drill in a non-production AD, with results recorded | Semi-annual (align MRC-030 monthly + MRC-072 annual contingency-plan cadence) | No (judgment/manual) | **T1** | Anchor: MRC-030 (monthly backup-integrity test), MRC-072 (annual contingency plan); [NIST SP 800-34 Rev.1](../reference/external-sources/nist-sp-800-34-rev1.md), [GSA contingency-planning guide](../reference/external-sources/gsa-contingency-planning-guide.md) |

### H. Monitoring & evidence pipeline

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-081 | **Log-forwarding pipeline health** *[conditional: WEF or agent forwarding in use]* | Subscription/delivery health, event-delivery gaps, forwarding failures — the transport layer under OPS-053/B4/AU-6 reviews | Weekly (align OPS-023 weekly; ODP flag) | Partial | T2 | Anchor: MRC-006 (audit storage/processing alerts), task #2 (AU-6 weekly review); [Splunk Admin Manual](../reference/external-sources/splunk-enterprise-admin-manual.md) (forwarder side); verify WEF applicability first |
| OPS-082 | **Sysmon / EDR sensor state sweep** *[conditional: Sysmon deployed]* | Sensor installed/running/current config on in-scope hosts; config-hash drift detection | Monthly (align OPS-022 weekly ePO cadence; ODP flag) | Yes | T2 | SI-3/SI-4 intent — tasks #16/#23; [FedRAMP tailored SI-3 guidance](../reference/external-sources/gsa-fedramp-tailored-si-3-guidance.md); verify Sysmon deployment first |
| OPS-083 | **Unexpected-reboot / crash-dump trend** | Event 41/1001/6008 trend, memory-dump presence + analysis queue, correlates with OPS-033 uptime data | Monthly (align OPS-033 weekly uptime tracking at trend scope; ODP flag) | Yes | T2 | *[practice-based]*; tooling anchor: [Sysinternals suite](../reference/external-sources/microsoft-learn-sysinternals-suite.md) (ProcDump/WinDbg for dump analysis) |

### I. Exchange additions (server-administrator scope)

| ID | Candidate | What it checks | Freq (anchor) | Script | Priority | Source / intent |
|---|---|---|---|---|---|---|
| OPS-084 | **ActiveSync / mobile-device policy compliance** *[conditional: ActiveSync in use]* | Device-access rules, partnership audit (stale/unapproved devices), remote-wipe capability state | Monthly (align OPS-019 monthly transport review; ODP flag) | Partial | T3 | *[practice-based]*; verify ActiveSync applicability first |
| OPS-085 | **Database-copy state & queue trend** | `Get-MailboxDatabaseCopyStatus`: content state, copy-queue-length trend, reseeding events — **RESOLVED 2026-12-20: folded into [MRC-OPS-014](mrc-cards/ops/MRC-OPS-014.md) as a DAG extension** (content-index state, copy-queue-length trend via a persisted history file, and parameterized reseed-event detection added to the card and its companion script); no standalone card (Part 1 of OPERATIONAL-MAINTENANCE-REVIEW already proposes DAG-detail extension) | Folded into OPS-014 (Daily) at copy-state scope | Yes | T2 | Anchor: OPS-013/014; *[practice-based]* |

---

## 2. Applicability verification list — CONFIRMED APPLICABLE (2026-12-20)

User instruction 2026-12-20: "assume applicable" for all nine items below. **No candidate was dropped on applicability grounds; all 29 (OPS-057…085) remain in scope.** The *[conditional]* tags in §1 are retained as a record of the underlying dependency; if any assumption proves wrong at build time (e.g., the SAN check finds no MPIO), that single card is deferred, not the set.

| Candidate | Depends on | Status |
|---|---|---|
| OPS-062 | Windows 10/Server 2016+ fleet; Credential Guard licensing/edition support | Applicable (confirmed 2026-12-20) |
| OPS-064 | LAPS confirmed as the org's local-admin password solution | Applicable (confirmed 2026-12-20) — *still source-weak: no LAPS source exists in this repo; cadence remains pure ODP judgment per rule 1* |
| OPS-067 | SAN/iSCSI storage architecture | Applicable (confirmed 2026-12-20) |
| OPS-068 | Physical-to-virtual fleet (Hyper-V/VMware/etc.) | Applicable (confirmed 2026-12-20) |
| OPS-073 | Print services hosted on servers | Applicable (confirmed 2026-12-20) |
| OPS-075 | File-share DFSR replication in use | Applicable (confirmed 2026-12-20) |
| OPS-081 | Windows Event Forwarding or equivalent forwarding in use | Applicable (confirmed 2026-12-20) |
| OPS-082 | Sysmon (or equivalent) deployed | Applicable (confirmed 2026-12-20) |
| OPS-084 | Exchange ActiveSync enabled | Applicable (confirmed 2026-12-20) |

## 3. Priority summary

- **Tier 1 (7):** OPS-057 dormant accounts · OPS-058 privileged-group sweep · OPS-061 local-policy baseline · OPS-065 time-sync health · OPS-070 inventory reconciliation · OPS-078 immutable/offsite backup copies · OPS-080 DR-drill evidence
- **Tier 2 (13):** OPS-059, 060, 062, 063, 066, 068, 072, 073, 076, 081, 082, 083, 085
- **Tier 3 (9):** OPS-064, 067, 069, 071, 074, 075, 077, 079, 084

Tier 1 rationale: each closes a gap with an existing in-repo anchor (MRC-021/046/058/001/030/072, AC-2/AC-6/CM-6/AU-8 crosswalks), is at least partially scriptable, and addresses the two themes the earlier reviews found weakest — **account/privilege hygiene at the server layer** and **ransomware-resilient recovery evidence**.

## 4. Approval decision table (fill in and return)

| ID | Decision (Approve / Defer / Reject) | Frequency OK as proposed? | Notes |
|---|---|---|---|
| OPS-057 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-058 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-059 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-060 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-061 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-062 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-063 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-064 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-065 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-066 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-067 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-068 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-069 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-070 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-071 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-072 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-073 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-074 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-075 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-076 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-077 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-078 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card; script N/A) |
| OPS-079 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card; script N/A) |
| OPS-080 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card; script N/A) |
| OPS-081 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-082 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-083 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-084 | Approve — BUILT 2026-12-20 | Yes | Built 2026-12-20 (Guide card + script) |
| OPS-085 | Approve — BUILT 2026-12-20 | Yes | Folded into MRC-OPS-014 as a DAG extension; no standalone card |

Also needed: the **OPS-085 build-vs-fold decision** (standalone card vs. OPS-014 extension). ~~Confirmation of the §2 applicability items~~ — **resolved 2026-12-20: user instructed "assume applicable"; all nine confirmed, see §2.** ~~The OPS-085 build-vs-fold decision~~ — **resolved 2026-12-20: FOLDED into [MRC-OPS-014](mrc-cards/ops/MRC-OPS-014.md) as a DAG extension (database-copy content-index state, copy-queue-length trend, and parameterized reseed-event detection added to the card and its companion script); no standalone MRC-OPS-085 card was created.**

## 5. If approved — build order notes

1. Append-only IDs OPS-057…085 (never renumber; same constraint as OPS-035…056).
2. New cards enter `build_operational_tasking.py` `OPS_TASKS` (generate-don't-hand-author), added to `GUIDE_CARDS` if hand-authored at Guide quality per rule 8.
3. Each scripted candidate follows the scripts-README standard (read-only, parameterized, structured output, safety disclaimer); `mrc-cards/README.md` tracking matrix and `manifest.txt` updated; `PROGRESS.md` changelog entry per rule 4.
4. Recommended build sequence: Tier 1 first (7 cards), then Tier 2 as ODP sign-offs land, Tier 3 last.

---

*Nothing in this document modifies any card, script, tasking file, or generator. Approval (or rejection) of specific IDs is the gate for any building work.*
# JSIG Control Families Index

**Superseded for JSIG-specific text:** the per-family "requires manual ODP verification" status below is resolved. The full verbatim JSIG family text (real ODP values, DoD SAP-specific supplemental guidance) now lives in [`reference/JSIG-source/chapter-3-*-family.md`](../../../reference/JSIG-source/) -- use it instead of the files linked below wherever JSIG-specific (not NIST-generic) text is needed. See [EXTRACTION-LIMITATIONS.md](../appendices/EXTRACTION-LIMITATIONS.md) for the full status.

This index lists every family and control count extracted from the JSIG table of contents. [JSIG PDF](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf)
| Code | Family | Controls | JSIG start page | Extraction status |
|---|---|---:|---:|---|
| [AC](./AC.md) | Access Control | 25 | 43 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [AT](./AT.md) | Awareness And Training | 5 | 79 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [AU](./AU.md) | Audit And Accountability | 16 | 84 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [CA](./CA.md) | Security Assessment And Authorization | 9 | 100 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [CM](./CM.md) | Configuration Management | 11 | 112 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [CP](./CP.md) | Contingency Planning | 13 | 129 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [IA](./IA.md) | Identification And Authentication | 11 | 143 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [IR](./IR.md) | Incident Response | 10 | 157 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [MA](./MA.md) | Maintenance | 6 | 169 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [MP](./MP.md) | Media Protection | 8 | 176 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [PE](./PE.md) | Physical And Environmental Protection | 20 | 190 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [PL](./PL.md) | Planning | 9 | 204 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [PS](./PS.md) | Personnel Security | 8 | 212 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [RA](./RA.md) | Risk Assessment | 6 | 218 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [SA](./SA.md) | System And Services Acquisition | 22 | 224 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [SC](./SC.md) | System And Communications Protection | 44 | 250 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [SI](./SI.md) | System And Information Integrity | 17 | 281 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [PM](./PM.md) | Program Management | 16 | 300 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [AP](./AP.md) | Authority And Purpose | 2 | 308 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [AR](./AR.md) | Accountability, Audit And Risk Management | 8 | 309 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [DI](./DI.md) | Data Quality And Integrity | 2 | 314 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [DM](./DM.md) | Data Minimization And Retention | 3 | 316 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [IP](./IP.md) | Individual Participation And Redress | 4 | 319 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [SE](./SE.md) | Security | 2 | 322 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [TR](./TR.md) | Transparency | 3 | 324 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |
| [UL](./UL.md) | Use Limitation | 2 | 326 | TOC/control inventory extracted; NIST baseline statements populated; full JSIG family body requires manual ODP verification. |

## Known JSIG-specific/non-tailorable controls

- AC-6(1): system endpoint protection shall not be tailored out. [JSIG PDF](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf)
- SA-22: unsupported system components was added to the baseline and is required on all SAP systems. [JSIG PDF](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf)
- SC-28: encryption of data at rest shall be implemented for all SAP systems. [JSIG PDF](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf)

## Sections needing manual follow-up

Full JSIG Chapter 3 family bodies, SAP-specific text boxes, organization-defined parameter values, and Appendix C baseline tables were not fully extracted by the available PDF parser. [JSIG PDF](https://www.dcsa.mil/portals/91/documents/ctp/nao/JSIG_2016April11_Final_(53Rev4).pdf)

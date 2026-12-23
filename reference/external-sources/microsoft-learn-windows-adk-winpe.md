# Microsoft Learn — Windows PE (WinPE) Introduction and Windows ADK Download/Install Reference (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/winpe-intro ; https://learn.microsoft.com/en-us/windows-hardware/get-started/adk-install
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-079 (Windows ADK / WinPE recovery-media currency check) by documenting what WinPE is and can do (the recovery-media capability set this card's boot/media check concerns) and what the Windows ADK + WinPE add-on package contains and how it is versioned/serviced. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The WinPE documentation area contains many pages (creating bootable media, injecting drivers, configuring WinPE, reference content), and the ADK install page lists full version-support matrices and download links that change with each release. Only the WinPE introduction/capability content and the ADK composition/servicing statements are reproduced below. For the complete references, see the source URLs above.

---

## Windows PE introduction

> "Windows PE (WinPE) is a small operating system used to install, deploy, and repair Windows desktop editions, Windows Server, and other Windows operating systems. From Windows PE, you can:"

> - "Set up your hard drive before installing Windows."
> - "Install Windows by using apps or scripts from a network or a local drive."
> - "Capture and apply Windows images."
> - "Modify the Windows operating system while it's not running."
> - "Set up automatic recovery tools."
> - "Recover data from unbootable devices."
> - "Add your own custom shell or GUI to automate these kinds of tasks."

*Source: Microsoft Learn, "Introduction to Windows PE" — https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/winpe-intro*

### Getting WinPE

> "WinPE is an add-on to the Windows Assessment and Deployment Kit (ADK). You can download the ADK and WinPE add-on from Download and install the ADK. Install the ADK and the WinPE add-ons to start working with WinPE."

> "You can boot WinPE from USB, CD/DVD/ISO, or a virtual hard drive. See Create bootable WinPE media for more information."

### Supported Windows features (as published)

> "Windows PE runs the Windows command line environment, and supports these Windows features:"

> - "Batch files and scripts, including support for Windows Script Host (WSH), and ActiveX Data Objects (ADO), and optional support for PowerShell."
> - "Applications, including Win32 application programming interfaces (APIs) and optional support for HTML Applications (HTA)."
> - "Drivers, including a generic set of drivers that can run networking, graphics, and mass storage devices."
> - "Image capturing and servicing, including Deployment Image Servicing and Management (DISM)."
> - "Networking, including connecting to file servers using TCP/IP and NetBIOS over TCP/IP via LAN."
> - "Storage, including NTFS, DiskPart, and BCDBoot."
> - "Security tools, including optional support for BitLocker and the Trusted Platform Module (TPM), Secure Boot, and other tools."
> - "Hyper-V, including VHD files, mouse integration, mass storage and network drivers that allow Windows PE to run in a hypervisor."

*Source: Microsoft Learn, "Introduction to Windows PE" — https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/winpe-intro*

## Windows ADK composition and servicing (from the ADK install page)

> "The Windows Assessment and Deployment Kit (Windows ADK) and Windows PE add-on has the tools you need to customize Windows images for large-scale deployment, and to test the quality and performance of your system, its added components, and the applications running on it. The Windows ADK includes:"

> - "The Windows Assessment Toolkit and the Windows Performance Toolkit to assess the quality and performance of systems or components."
> - "The Compatibility Administrator and the Standard User Analyzer tool."
> - "Deployment tools such as Windows PE, Sysprep, and other tools that you can use to customize and deploy Windows 11 images."
> - "The Windows Preinstallation Environment (Windows PE) as a separate download from the Assessment and Deployment Kit (ADK). To add Windows PE to your ADK installation, download and install the Windows PE add-on after installing the ADK."

> "The Windows Assessment and Deployment Kit (Windows ADK) now Supports On-Demand Servicing Package Updates. To install the latest update go to the Windows ADK Servicing Updates page."

> "The 32-bit versions of Windows PE are no longer included in the Windows PE add-ons starting with the ADK for Windows 11, version 22H2. The last supported version of 32-bit Windows PE is available in the Windows PE add-on for Windows 10, version 2004."

> "This update replaces [the prior ADK version]. If you have previously downloaded ADK setup, it is recommended that you re-download the latest setup and reinstall ADK to the [current] version."

*Source: Microsoft Learn, "Download and install the Windows ADK" — https://learn.microsoft.com/en-us/windows-hardware/get-started/adk-install*

> **Currency note:** the ADK install page names the current ADK build and its supported OS releases; those version strings change with each release and were not reproduced here so this excerpt does not go stale — check the live page (source URL above) for the current build number during the OPS-079 media-currency review.
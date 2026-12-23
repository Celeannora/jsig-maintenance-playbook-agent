# Microsoft Learn — Bug Check (Stop Code) Reference, WinDbg !analyze Usage, and Windows Error Reporting (Excerpt)

- **Source URL:** https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/bug-check-code-reference2 ; https://learn.microsoft.com/en-us/windows/win32/wer/windows-error-reporting
- **Retrieved:** 2026-12-22
- **Why included:** Supports MRC-OPS-083 (crash / bugcheck / dump-analysis triage check) by documenting the bug-check code reference, the WinDbg `!analyze -show <code>` workflow for interpreting stop codes and dump files, and the Windows Error Reporting feature that governs whether fault data is collected. Cited from the card's "Other references" line, which points at this offline copy.

> **NOTE — THIS IS AN EXCERPT, NOT THE COMPLETE DOCUMENT.** The bug-check reference page documents every common bug check code in detail (the full page runs to many codes); the WER section links to deeper WER reference topics. Only the introduction, the `!analyze` workflow, and the dump-file guidance are reproduced below. For the complete references, see the source URLs above.

---

## Bug check codes — introduction

> "This article describes common bug check codes displayed on the bug check screen. You can use the !analyze extension in the Windows Debugger (WinDbg) to display information about a bug check code."

> "If you're a customer whose system is displaying a bug check code, see Resolving Blue Screen errors in Windows."

> "If you're an IT professional, you can find more information in Advanced troubleshooting for stop code errors."

*Source: Microsoft Learn, "Bug Check Code Reference" — https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/bug-check-code-reference2*

## Use WinDbg to display stop code information

> "If you're looking for a specific bug check code that isn't described in this article, you can use the !analyze extension in WinDbg. This command causes WinDbg to display information about the specified bug check code."

> "Run the extention in kernel mode with the syntax !analyze -show <code>. Replace the <code> placeholder with the bug check code to analyze. If your default number base (radix) isn't 16, prefix the <code> value with 0x."

> "If you want to display any available parameter information, include the stop code parameters in the !analyze command. To display information on Bug Check 0x9F: DRIVER_POWER_STATE_FAILURE for a parameter 1 value of 0x3, you use the command !analyze -show 0x9F 0x3."

Example output as published on the page:

> "1: kd> !analyze -show 0x9F 0x3
> DRIVER_POWER_STATE_FAILURE (9f)
> A driver has failed to complete a power IRP within a specific time.
> Arguments:
> Arg1: 0000000000000003, A device object has been blocking an Irp for too long a time
> Arg2: 0000000000000000, Physical Device Object of the stack
> Arg3: 0000000000000000, nt!_TRIAGE_9F_POWER on Win7 and higher, otherwise the Functional Device Object of the stack
> Arg4: 0000000000000000, The blocked IRP"

*Source: Microsoft Learn, "Bug Check Code Reference" — https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/bug-check-code-reference2*

## Work with dump files

> "When a bug check occurs, a bug check dump file might be available. The file contains more information about the memory contents when the stop code occurred. To understand the contents of memory during a failure, knowledge of processor memory registers and assembly is required."

> "Live dump stop codes don't reset the operating system. They allow for the capture of memory information for abnormal situations where the operating system can continue."

*Source: Microsoft Learn, "Bug Check Code Reference" — https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/bug-check-code-reference2*

## Windows Error Reporting (WER)

> "The error reporting feature enables users to notify Microsoft of application faults, kernel faults, unresponsive applications, and other application specific problems. Microsoft can use the error reporting feature to provide customers with troubleshooting information, solutions, or updates for their specific problems."

> "Users can enable error reporting through the Windows user interface. They can choose to report errors for specific applications. Administrators can override these settings using Group Policy."

*Source: Microsoft Learn, "Windows Error Reporting" — https://learn.microsoft.com/en-us/windows/win32/wer/windows-error-reporting*
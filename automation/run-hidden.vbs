' Hidden launcher for scheduled task "JSIG-Playbook-Autonomous-Check".
' The task action is: wscript.exe "C:\Projects\jsig-maintenance-playbook-agent\automation\run-hidden.vbs"
' Window style 0 = hidden (no more blank console popups); True = wait, so Task
' Scheduler still tracks the full run and IgnoreNew / ExecutionTimeLimit apply.
Dim shell, cmd
Set shell = CreateObject("WScript.Shell")
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File ""C:\Projects\jsig-maintenance-playbook-agent\automation\run-autonomous-check.ps1"""
shell.Run cmd, 0, True
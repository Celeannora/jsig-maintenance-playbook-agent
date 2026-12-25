Option Explicit
' Keep the existing task action, wait for it, and propagate failure to Scheduler.
Dim shell, fs, entry, cmd
Set shell = CreateObject("WScript.Shell")
Set fs = CreateObject("Scripting.FileSystemObject")
entry = fs.BuildPath(fs.GetParentFolderName(WScript.ScriptFullName), "run-autonomous-check.ps1")
cmd = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File """ & entry & """"
WScript.Quit shell.Run(cmd, 0, True)

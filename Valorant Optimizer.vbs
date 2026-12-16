' Valorant Optimizer - one-click launcher for the Web Control Panel.
' Double-click to open. Optional arg: --no-browser (used by automated tests).
Option Explicit
Dim fso, sh, root, ps1, cmd, extra
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
root = fso.GetParentFolderName(WScript.ScriptFullName)
ps1 = fso.BuildPath(root, "web\start-web.ps1")
extra = ""
If WScript.Arguments.Count > 0 Then
    If LCase(WScript.Arguments(0)) = "--no-browser" Then extra = " -NoBrowser"
End If
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """" & extra
sh.Run cmd, 0, False
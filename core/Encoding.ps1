# core/Encoding.ps1
# == Console character pipeline for Windows PowerShell 5.1 =====================================
# Root cause killed here:
#   powershell.exe 5.1 opens the console with an OEM code page (850 / 437 / 1258 depending on
#   locale). Every string is held as UTF-16 internally, then encoded DOWN to that OEM page on
#   the way out, so any Vietnamese diacritic becomes '?' and any glyph outside the page dies.
#   Second bug in the same layer: conhost starts with ENABLE_VIRTUAL_TERMINAL_PROCESSING off,
#   so the ANSI colour codes written by ui\Color.ps1 leak to screen as "?[96m".
# Fix, three layers, all before the first printed byte:
#   1. CP65001 in both directions  -> string in == glyph out.
#   2. VT processing enabled       -> colour codes are interpreted, not printed.
#   3. TrueType face with Vietnamese coverage (Consolas) -> glyphs exist to draw.
# Called by main.ps1 line ~20, before the UAC banner. Safe to call twice.

$Global:ConsolePipeline = @{
    Utf8Out  = $false
    Utf8In   = $false
    Vt       = $false
    FontFace = '(unchanged)'
}

function Initialize-ConsoleEncoding {
    param (
        [string]$PreferredFont = 'Consolas',
        [string]$FallbackFont  = 'Cascadia Mono'
    )

    $utf8 = New-Object System.Text.UTF8Encoding($false)   # BOM-less stream encoding

    # --- 1. UTF-8 both directions ---------------------------------------------------------
    try { [Console]::OutputEncoding = $utf8; $Global:ConsolePipeline.Utf8Out = $true } catch {}
    try { [Console]::InputEncoding  = $utf8; $Global:ConsolePipeline.Utf8In  = $true } catch {}
    # $OutputEncoding governs the pipe between PowerShell and native/child processes.
    try { Set-Variable -Name OutputEncoding -Value $utf8 -Scope Global -ErrorAction SilentlyContinue } catch {}

    # --- 2. Win32 console mode + font -----------------------------------------------------
    try {
        if (-not ('VOConsole.Native' -as [type])) {
            Add-Type -Namespace VOConsole -Name Native -ErrorAction Stop -MemberDefinition @'
[System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public struct CONSOLE_FONT_INFO_EX
{
    public uint cbSize;
    public uint nFont;
    public short dwFontSizeX;
    public short dwFontSizeY;
    public uint FontFamily;
    public uint FontWeight;
    [System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.ByValTStr, SizeConst = 32)]
    public string FaceName;
}
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
public static extern IntPtr GetStdHandle(int nStdHandle);
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern bool GetCurrentConsoleFontEx(IntPtr hConsoleOutput, bool bMaximumWindow, ref CONSOLE_FONT_INFO_EX lpConsoleCurrentFontEx);
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern bool SetCurrentConsoleFontEx(IntPtr hConsoleOutput, bool bMaximumWindow, ref CONSOLE_FONT_INFO_EX lpConsoleCurrentFontEx);
'@
        }
    } catch {
        # ConstrainedLanguage / blocked Add-Type: UTF-8 still works, colours fall back in Color.ps1
    }

    # --- 3. chcp: keep child processes (the self-elevated relaunch, native tools) in 65001 --
    try { & chcp.com 65001 2>$null | Out-Null } catch {}

    # --- 4. Enable VT processing on the output handle -------------------------------------
    try {
        if ('VOConsole.Native' -as [type]) {
            $hOut = [VOConsole.Native]::GetStdHandle(-11)          # STD_OUTPUT_HANDLE
            if ($hOut.ToInt64() -ne 0 -and $hOut.ToInt64() -ne -1) {
                $mode = [uint32]0
                if ([VOConsole.Native]::GetConsoleMode($hOut, [ref]$mode)) {
                    [void][VOConsole.Native]::SetConsoleMode($hOut, ($mode -bor [uint32]0x0004))
                    $mode2 = [uint32]0
                    if ([VOConsole.Native]::GetConsoleMode($hOut, [ref]$mode2)) {
                        $Global:ConsolePipeline.Vt = (($mode2 -band [uint32]0x0004) -ne 0)
                    }
                }
            }
        }
    } catch {}

    # --- 5. Font: a raster "Terminal" face cannot draw Vietnamese at all -------------------
    foreach ($face in @($PreferredFont, $FallbackFont)) {
        if ([string]::IsNullOrWhiteSpace($face)) { continue }
        $ok = $false
        try { $ok = Set-ConsoleFontFace -FaceName $face } catch { $ok = $false }
        if ($ok) {
            $Global:ConsolePipeline.FontFace = $face
            break
        }
    }

    return $Global:ConsolePipeline
}

# Switch the console to a specific TrueType face, keeping the current cell height.
# Returns $true only after reading the face back off the handle (Windows Terminal / ConPTY
# refuses the call and keeps its own font - that is not an error, it already renders UTF-8).
function Set-ConsoleFontFace {
    param ([string]$FaceName = 'Consolas')

    if (-not ('VOConsole.Native' -as [type])) { return $false }

    $hOut = [VOConsole.Native]::GetStdHandle(-11)
    if ($hOut.ToInt64() -eq 0 -or $hOut.ToInt64() -eq -1) { return $false }

    $sizeY = [int16]16
    $probe = New-Object VOConsole.Native+CONSOLE_FONT_INFO_EX
    $probe.cbSize = 84
    if ([VOConsole.Native]::GetCurrentConsoleFontEx($hOut, $false, [ref]$probe)) {
        if ($probe.dwFontSizeY -ge 14) { $sizeY = $probe.dwFontSizeY }
    }

    $target = New-Object VOConsole.Native+CONSOLE_FONT_INFO_EX
    $target.cbSize      = 84
    $target.nFont       = 0
    $target.dwFontSizeX = 0                      # 0 = let conhost pick the cell width
    $target.dwFontSizeY = $sizeY
    $target.FontFamily  = 54                     # FF_MODERN | TMPF_VECTOR | TMPF_TRUETYPE
    $target.FontWeight  = 400
    $target.FaceName    = $FaceName

    if (-not [VOConsole.Native]::SetCurrentConsoleFontEx($hOut, $false, [ref]$target)) { return $false }

    $check = New-Object VOConsole.Native+CONSOLE_FONT_INFO_EX
    $check.cbSize = 84
    if ([VOConsole.Native]::GetCurrentConsoleFontEx($hOut, $false, [ref]$check)) {
        return ($check.FaceName -ieq $FaceName)
    }
    return $true
}

# Snapshot for the log file / diagnostics page.
function Get-ConsolePipelineStatus {
    $cp = $null
    try { $cp = [Console]::OutputEncoding.CodePage } catch {}
    [pscustomobject]@{
        CodePage = $cp
        Utf8Out  = $Global:ConsolePipeline.Utf8Out
        Utf8In   = $Global:ConsolePipeline.Utf8In
        VT       = $Global:ConsolePipeline.Vt
        Font     = $Global:ConsolePipeline.FontFace
    }
}

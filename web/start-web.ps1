# web/start-web.ps1
# Bộ khởi chạy Web Control Panel.
#   - Nếu server đã chạy sẵn (dò cổng 8686-8695) -> chỉ mở trình duyệt, không hỏi UAC.
#   - Tự yêu cầu quyền Administrator (cần cho registry/dịch vụ).
#   - Chọn cổng trống trong dải 8686-8695.
#   - Chạy server.ps1 ẩn nền, rồi mở trình duyệt.

param(
    [int]$Port = 8686,
    [switch]$NoBrowser
)

# 0. Ống ký tự: giữ tiếng Việt đúng trên Windows PowerShell 5.1
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch {}
try { & chcp.com 65001 2>$null | Out-Null } catch {}

$ErrorActionPreference = "Stop"
$webRoot = Split-Path -Parent $PSCommandPath
$projectRoot = Split-Path -Parent $webRoot

# 0.5. Server đã chạy sẵn? (bấm icon lần 2 -> chỉ mở tab, không hỏi UAC)
function Find-RunningServer {
    param([int]$BasePort, [int]$Span = 10)

    for ($candidate = $BasePort; $candidate -lt ($BasePort + $Span); $candidate++) {
        $client = $null
        try {
            $client = New-Object System.Net.Sockets.TcpClient
            $iar = $client.BeginConnect("127.0.0.1", $candidate, $null, $null)
            if (-not $iar.AsyncWaitHandle.WaitOne(150)) { continue }
            $client.EndConnect($iar)

            # Kiểm tra đúng là server của mình qua trang chủ (tĩnh, trả lời ngay)
            $req = [System.Net.WebRequest]::Create("http://localhost:$candidate/")
            $req.Timeout = 1500
            $resp = $req.GetResponse()
            $reader = New-Object System.IO.StreamReader($resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
            $body = $reader.ReadToEnd()
            $reader.Close(); $resp.Close()
            if ($body -match '<title>Valorant Optimize') { return $candidate }
        } catch {
        } finally {
            if ($client) { try { $client.Close() } catch {} }
        }
    }
    return 0
}

$runningPort = Find-RunningServer -BasePort $Port
if ($runningPort -gt 0) {
    $url = "http://localhost:$runningPort/"
    if (-not $NoBrowser) {
        try { Start-Process $url } catch {}
    }
    Write-Host "  [OK] Web Control đang chạy sẵn tại $url" -ForegroundColor Green
    exit 0
}

# 1. Quyền Administrator
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "[!] Web Control cần quyền Administrator. Đang yêu cầu nâng quyền..." -ForegroundColor Yellow
    $argList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"", "-Port", "$Port")
    if ($NoBrowser) { $argList += "-NoBrowser" }
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
        exit 0
    } catch {
        Write-Host "[X] Không được cấp quyền Administrator. Thoát." -ForegroundColor Red
        Write-Host "Nhấn phím bất kỳ để đóng..."
        try { [Console]::ReadKey($true) | Out-Null } catch {}
        exit 1
    }
}

function Test-PortAvailable {
    param([int]$Candidate)
    $listener = $null
    try {
        $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Candidate)
        $listener.Start()
        return $true
    } catch {
        return $false
    } finally {
        if ($listener) { try { $listener.Stop() } catch {} }
    }
}

function Wait-ForServer {
    param([int]$Candidate, [int]$TimeoutMs = 10000)
    $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
    while ((Get-Date) -lt $deadline) {
        $client = $null
        try {
            $client = New-Object System.Net.Sockets.TcpClient
            $client.Connect("127.0.0.1", $Candidate)
            if ($client.Connected) { return $true }
        } catch {
        } finally {
            if ($client) { try { $client.Close() } catch {} }
        }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

$selectedPort = 0
for ($candidate = $Port; $candidate -lt ($Port + 10); $candidate++) {
    if (Test-PortAvailable -Candidate $candidate) {
        $selectedPort = $candidate
        break
    }
}

if ($selectedPort -eq 0) {
    Write-Host "[X] Không còn cổng trống trong dải $Port-$($Port + 9)." -ForegroundColor Red
    Write-Host "Nhấn phím bất kỳ để đóng..."
    try { [Console]::ReadKey($true) | Out-Null } catch {}
    exit 1
}

$serverScript = Join-Path $webRoot "server.ps1"
if (-not (Test-Path $serverScript)) {
    Write-Host "[X] Thiếu web\server.ps1" -ForegroundColor Red
    try { [Console]::ReadKey($true) | Out-Null } catch {}
    exit 1
}

$url = "http://localhost:$selectedPort/"
Write-Host ""
Write-Host "  VALORANT OPTIMIZE — WEB CONTROL" -ForegroundColor Cyan
Write-Host "  Đang khởi động server tại $url" -ForegroundColor Green
Write-Host ""

try {
    # Chạy ẩn cửa sổ server (kiểu app). Không dùng -NoExit: nếu còn -NoExit thì
    # sau khi bấm "Tắt server" tiến trình PowerShell ẩn vẫn sống mãi.
    Start-Process powershell.exe -WindowStyle Hidden -WorkingDirectory $projectRoot -ArgumentList @(
        "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", "`"$serverScript`"", "-Port", "$selectedPort"
    ) | Out-Null
} catch {
    Write-Host "[X] Không chạy được server.ps1: $_" -ForegroundColor Red
    try { [Console]::ReadKey($true) | Out-Null } catch {}
    exit 1
}

if (Wait-ForServer -Candidate $selectedPort) {
    Write-Host "  [OK] Server đã sẵn sàng." -ForegroundColor Green
    if (-not $NoBrowser) {
        try {
            Start-Process $url
            Write-Host "  [OK] Đã mở trình duyệt: $url" -ForegroundColor Green
        } catch {
            Write-Host "  [!] Không mở được trình duyệt. Mở tay: $url" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  Mở trình duyệt tại: $url" -ForegroundColor Yellow
    }
} else {
    Write-Host "  [!] Server chưa phản hồi sau 10 giây. Kiểm tra cửa sổ server vừa mở." -ForegroundColor Yellow
    Write-Host "      URL: $url" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "  Cửa sổ này có thể đóng. Server chạy ẩn nền; tắt bằng nút 'Tắt server' trên web." -ForegroundColor DarkGray
Start-Sleep -Milliseconds 1500

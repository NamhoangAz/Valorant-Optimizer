# web/server.ps1
# Local HTTP control surface cho Valorant Optimize 1.2.1.
# Chỉ bind loopback, xác thực bằng cookie SameSite=Strict + kiểm tra Origin.
# Mọi thao tác thay đổi hệ thống chạy trong worker.ps1 (tiến trình con) để lỗi
# của một module không kéo sập server.

param(
    [int]$Port = 8686
)

$ErrorActionPreference = "Stop"

$webRoot     = Split-Path -Parent $PSCommandPath
$projectRoot = Split-Path -Parent $webRoot
$publicDir   = Join-Path $webRoot "public"
$jobDir      = Join-Path $webRoot "jobs"
$workerPath  = Join-Path $webRoot "worker.ps1"
Set-Location $projectRoot

if (-not (Test-Path $jobDir)) { New-Item -ItemType Directory -Path $jobDir -Force | Out-Null }

# Nạp lõi dự án: Logger, config, System, Backup/Restore, Diagnostics, modules.
. (Join-Path $projectRoot "core\Loader.ps1")

$script:SessionToken = [guid]::NewGuid().ToString("N")
$script:WorkerPath   = $workerPath
$script:ProjectRoot  = $projectRoot

$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$script:IsElevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

$script:MimeTypes = @{
    ".html"  = "text/html; charset=utf-8"
    ".css"   = "text/css; charset=utf-8"
    ".js"    = "application/javascript; charset=utf-8"
    ".json"  = "application/json; charset=utf-8"
    ".svg"   = "image/svg+xml"
    ".png"   = "image/png"
    ".ico"   = "image/x-icon"
    ".woff2" = "font/woff2"
    ".txt"   = "text/plain; charset=utf-8"
}

function Write-ServerLog {
    param([string]$Message, [string]$Level = "INFO")
    $color = switch ($Level) {
        "ERROR" { "Red" }
        "WARN"  { "Yellow" }
        default { "DarkGray" }
    }
    Write-Host ("[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Message) -ForegroundColor $color
}

function Send-Bytes {
    param($Response, [byte[]]$Bytes, [string]$ContentType, [int]$Status = 200, [string]$CacheControl = "no-store")
    try {
        $Response.StatusCode = $Status
        $Response.ContentType = $ContentType
        $Response.Headers["Cache-Control"] = $CacheControl
        $Response.Headers["X-Content-Type-Options"] = "nosniff"
        $Response.Headers["Referrer-Policy"] = "no-referrer"
        $Response.ContentLength64 = $Bytes.Length
        $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
        $Response.OutputStream.Close()
    } catch { }
}

function Send-Json {
    param($Response, $Data, [int]$Status = 200)
    $json = $Data | ConvertTo-Json -Depth 10 -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    Send-Bytes -Response $Response -Bytes $bytes -ContentType "application/json; charset=utf-8" -Status $Status
}

function Send-Text {
    param($Response, [string]$Text, [int]$Status = 200)
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    Send-Bytes -Response $Response -Bytes $bytes -ContentType "text/plain; charset=utf-8" -Status $Status
}

function Read-RequestBody {
    param($Request)
    $reader = New-Object System.IO.StreamReader($Request.InputStream, [System.Text.Encoding]::UTF8)
    try { $raw = $reader.ReadToEnd() } finally { $reader.Close() }
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    try { return ($raw | ConvertFrom-Json) } catch { return $null }
}

function Test-RequestOrigin {
    param($Request)
    $origin = $Request.Headers["Origin"]
    if ([string]::IsNullOrWhiteSpace($origin)) { return $true }
    $allowed = @("http://localhost:$Port", "http://127.0.0.1:$Port")
    return ($allowed -contains $origin)
}

function Test-SessionCookie {
    param($Request)
    $cookie = $Request.Cookies["vo_session"]
    if ($null -eq $cookie) { return $false }
    return ($cookie.Value -eq $script:SessionToken)
}

function Get-CookieHeader {
    return "vo_session=$($script:SessionToken); Path=/; HttpOnly; SameSite=Strict"
}

# ---------------------------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------------------------
function Get-StatePayload {
    $cacheAge = 9999.0
    if ($Global:WebStateCache) {
        $cacheAge = ((Get-Date) - $Global:WebStateCache.At).TotalSeconds
    }
    if (-not $Global:WebStateCache -or $cacheAge -gt 25) {
        $sys = Get-SystemInfo
        $Global:LatencyDiagnosticsCache = $null
        $diag = Get-LatencyDiagnostics -Force
        $Global:WebStateCache = @{ At = (Get-Date); System = $sys; Diagnostics = $diag }
    }
    $sys = $Global:WebStateCache.System
    $diag = $Global:WebStateCache.Diagnostics

    $profiles = @()
    $profileSources = @(
        @{ Name = "Balanced";    Config = $Global:ConfigBalanced },
        @{ Name = "Competitive"; Config = $Global:ConfigCompetitive },
        @{ Name = "Extreme";     Config = $Global:ConfigExtreme }
    )
    foreach ($entry in $profileSources) {
        $cfg = $entry.Config
        if (-not $cfg) { continue }
        $msi = 0
        $vbs = $false
        $priority = ""
        $sysMain = ""
        if ($cfg.settings.gpu -and ($cfg.settings.gpu.PSObject.Properties.Name -contains "MsiMode")) {
            $msi = [int]$cfg.settings.gpu.MsiMode
        }
        if (($cfg.settings.PSObject.Properties.Name -contains "security") -and $cfg.settings.security) {
            if ($cfg.settings.security.PSObject.Properties.Name -contains "DisableVbs") {
                $vbs = [bool]$cfg.settings.security.DisableVbs
            }
        }
        if ($cfg.settings.cpu) { $priority = "$($cfg.settings.cpu.Priority)" }
        if ($cfg.settings.ram) { $sysMain = "$($cfg.settings.ram.SysMainStartup)" }

        $profiles += [pscustomobject]@{
            name               = $entry.Name
            description        = "$($cfg.description)"
            msiMode            = $msi
            disableVbs         = $vbs
            cpuPriority        = $priority
            sysMain            = $sysMain
            networkThrottling  = [int64]$cfg.settings.network.NetworkThrottlingIndex
        }
    }

    $recommended = "Balanced"
    if ($sys.DeviceProfile -eq "High-End PC") { $recommended = "Extreme" }
    elseif ($sys.DeviceProfile -eq "Mid-End PC") { $recommended = "Competitive" }

    $backups = @()
    foreach ($b in (Get-BackupList)) {
        $backups += [pscustomobject]@{ name = $b.Name; modified = $b.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss") }
    }

    $jobs = @()
    Get-ChildItem -Path $jobDir -Filter "*.progress.json" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 8 |
        ForEach-Object {
            $id = $_.Name -replace '\.progress\.json$', ''
            $p = $null
            try { $p = Get-Content $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
            if ($p) {
                $jobs += [pscustomobject]@{
                    id      = $id
                    status  = "$($p.status)"
                    percent = [int]$p.percent
                    message = "$($p.message)"
                    updated = "$($p.updated)"
                }
            }
        }

    return [pscustomobject]@{
        version            = "1.2.1"
        edition            = "Full Access"
        elevated           = [bool]$script:IsElevated
        recommendedProfile = $recommended
        system             = [pscustomobject]@{
            cpu             = "$($sys.CPUModel)"
            gpu             = "$($sys.GPUModel)"
            ramGB           = [int]$sys.RAMSizeGB
            os              = "$($sys.OSName)"
            osBuild         = "$($sys.OSBuild)"
            deviceProfile   = "$($sys.DeviceProfile)"
            isLaptop        = [bool]$sys.IsLaptop
            secureBoot      = [bool]$sys.SecureBoot
            tpm             = [bool]$sys.TPM
            gameMode        = [bool]$sys.GameMode
            vbs             = [bool]$sys.VBS
            memoryIntegrity = [bool]$sys.MemoryIntegrity
            powerPlan       = "$($sys.PowerPlanName)"
            valorant        = [bool]$sys.ValorantInstalled
            vanguard        = [bool]$sys.VanguardInstalled
        }
        diagnostics        = $diag
        modules            = @(Get-OptimizerModuleCatalog)
        profiles           = $profiles
        backups            = $backups
        capabilities       = @(Get-OptimizerCapabilities)
        jobs               = $jobs
        logPath            = "$($Global:LogFilePath)"
    }
}

# ---------------------------------------------------------------------------------------------
# Jobs
# ---------------------------------------------------------------------------------------------
function Start-WorkerJob {
    param([string]$Action, $Payload)

    if (-not $script:IsElevated) {
        throw "Web server chưa chạy với quyền Administrator nên không thể thay đổi registry/dịch vụ."
    }

    $jobId = (Get-Date -Format "yyyyMMdd-HHmmss") + "-" + ([guid]::NewGuid().ToString("N").Substring(0, 6))
    $payloadPath  = Join-Path $jobDir "$jobId.payload.json"
    $progressPath = Join-Path $jobDir "$jobId.progress.json"

    $Payload | ConvertTo-Json -Depth 8 | Set-Content -Path $payloadPath -Encoding UTF8
    $progress = [ordered]@{
        status  = "running"
        percent = 2
        message = "Đang khởi động tiến trình..."
        updated = (Get-Date -Format "o")
    }
    $progress | ConvertTo-Json | Set-Content -Path $progressPath -Encoding UTF8

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -NonInteractive -WindowStyle Hidden -File "{0}" -JobId "{1}" -Action "{2}" -PayloadPath "{3}"' -f $script:WorkerPath, $jobId, $Action, $payloadPath
    $psi.WorkingDirectory = $projectRoot
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    [System.Diagnostics.Process]::Start($psi) | Out-Null

    Write-ServerLog "Job $jobId ($Action) started" "WARN"
    return $jobId
}

function Get-JobPayload {
    param([string]$JobId)
    if ($JobId -notmatch '^[A-Za-z0-9\-]+$') { return $null }

    $progressPath = Join-Path $jobDir "$JobId.progress.json"
    $resultPath   = Join-Path $jobDir "$JobId.result.json"

    if (Test-Path $resultPath) {
        $result = $null
        try { $result = Get-Content $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
        return [pscustomobject]@{
            id      = $JobId
            status  = "finished"
            percent = 100
            message = "Hoàn tất"
            result  = $result
        }
    }

    if (Test-Path $progressPath) {
        $p = $null
        try { $p = Get-Content $progressPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
        if (-not $p) { return $null }
        $status = "$($p.status)"
        $message = "$($p.message)"
        if ($status -eq "running") {
            try {
                $updated = [datetime]::Parse("$($p.updated)")
                if (((Get-Date) - $updated).TotalMinutes -gt 5) {
                    $status = "stale"
                    $message = "Tiến trình không phản hồi quá 5 phút. Xem Nhật ký để biết chi tiết."
                }
            } catch {}
        }
        return [pscustomobject]@{
            id      = $JobId
            status  = $status
            percent = [int]$p.percent
            message = $message
            result  = $null
        }
    }

    return $null
}

# ---------------------------------------------------------------------------------------------
# Static files
# ---------------------------------------------------------------------------------------------
function Send-StaticFile {
    param($Response, [string]$RelativePath)

    if ([string]::IsNullOrWhiteSpace($RelativePath)) { $RelativePath = "index.html" }
    $RelativePath = $RelativePath.TrimStart('/')
    if ($RelativePath -eq "") { $RelativePath = "index.html" }

    $candidate = [System.IO.Path]::GetFullPath((Join-Path $publicDir $RelativePath))
    $rootFull  = [System.IO.Path]::GetFullPath($publicDir).TrimEnd('\')
    # So sanh voi duoi gom ca dau phan cach: StartsWith(root) tran se cho phep thu muc
    # anh em kieu ...\publicX lot qua. Giu dong nay kem duoi '\'.
    $rootPrefix = $rootFull + [System.IO.Path]::DirectorySeparatorChar
    $inRoot = $candidate.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)
    if (-not $inRoot) {
        Send-Text -Response $Response -Text "Forbidden" -Status 403
        return
    }
    if (-not (Test-Path $candidate -PathType Leaf)) {
        Send-Text -Response $Response -Text "Not found" -Status 404
        return
    }

    $ext = [System.IO.Path]::GetExtension($candidate).ToLowerInvariant()
    $type = $script:MimeTypes[$ext]
    if (-not $type) { $type = "application/octet-stream" }

    if ($ext -eq ".html") {
        try { $Response.AppendHeader("Set-Cookie", (Get-CookieHeader)) } catch {}
        try { $Response.AppendHeader("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'") } catch {}
    }

    $bytes = [System.IO.File]::ReadAllBytes($candidate)
    $cache = if ($ext -eq ".html") { "no-store" } else { "max-age=60" }
    Send-Bytes -Response $Response -Bytes $bytes -ContentType $type -CacheControl $cache
}

# ---------------------------------------------------------------------------------------------
# Request router
# ---------------------------------------------------------------------------------------------
function Handle-Request {
    param($Context)

    $req = $Context.Request
    $res = $Context.Response
    $path = [System.Uri]::UnescapeDataString($req.Url.AbsolutePath)
    $method = $req.HttpMethod

    Write-ServerLog ("{0} {1}" -f $method, $path)

    # ---- API -------------------------------------------------------------------------------
    if ($path -eq "/api/state") {
        if ($method -ne "GET") { Send-Json $res @{ ok = $false; error = "Method not allowed" } 405; return }
        $force = $req.QueryString["force"]
        if ($force -eq "1") { $Global:WebStateCache = $null }
        Send-Json $res (Get-StatePayload)
        return
    }

    if ($path -eq "/api/diagnostics") {
        if ($method -ne "GET") { Send-Json $res @{ ok = $false; error = "Method not allowed" } 405; return }
        $Global:LatencyDiagnosticsCache = $null
        $diag = Get-LatencyDiagnostics -Force
        Send-Json $res @{ ok = $true; diagnostics = $diag }
        return
    }

    if ($path -eq "/api/log") {
        if ($method -ne "GET") { Send-Json $res @{ ok = $false; error = "Method not allowed" } 405; return }
        $lines = 200
        $q = $req.QueryString["lines"]
        if ($q) { [void][int]::TryParse($q, [ref]$lines) }
        if ($lines -lt 10) { $lines = 10 }
        if ($lines -gt 1000) { $lines = 1000 }
        $tail = @()
        if (Test-Path $Global:LogFilePath) {
            # PS 5.1 Get-Content gan NoteProperty PSDrive/PSProvider len tung dong chuoi;
            # ConvertTo-Json -Depth 10 bam vao vong tham chieu do va spin vo han (100% CPU).
            # Cast sang [string[]] tao mang chuoi thuan, cat sach wrapper.
            $tail = [string[]]@(Get-Content -Path $Global:LogFilePath -Tail $lines -Encoding UTF8)
        }
        Send-Json $res @{ ok = $true; lines = $tail; path = "$($Global:LogFilePath)" }
        return
    }

    if ($path -eq "/api/job") {
        if ($method -ne "GET") { Send-Json $res @{ ok = $false; error = "Method not allowed" } 405; return }
        $id = $req.QueryString["id"]
        if ([string]::IsNullOrWhiteSpace($id)) { Send-Json $res @{ ok = $false; error = "Thiếu id" } 400; return }
        $payload = Get-JobPayload -JobId $id
        if ($null -eq $payload) { Send-Json $res @{ ok = $false; error = "Không tìm thấy job" } 404; return }
        Send-Json $res @{ ok = $true; job = $payload }
        return
    }

    if ($path -eq "/api/optimize" -or $path -eq "/api/module" -or $path -eq "/api/restore") {
        if ($method -ne "POST") { Send-Json $res @{ ok = $false; error = "Method not allowed" } 405; return }
        if (-not (Test-RequestOrigin $req)) { Send-Json $res @{ ok = $false; error = "Origin không hợp lệ." } 403; return }
        if (-not (Test-SessionCookie $req)) { Send-Json $res @{ ok = $false; error = "Phiên làm việc không hợp lệ. Tải lại trang." } 403; return }

        $body = Read-RequestBody $req
        if ($null -eq $body) { Send-Json $res @{ ok = $false; error = "Body JSON không hợp lệ." } 400; return }

        try {
            if ($path -eq "/api/optimize") {
                $profile = "$($body.profile)"
                if (@("Balanced", "Competitive", "Extreme") -notcontains $profile) {
                    Send-Json $res @{ ok = $false; error = "Profile không hợp lệ." } 400; return
                }
                $payload = [ordered]@{
                    profile   = $profile
                    overrides = $body.overrides
                }
                $jobId = Start-WorkerJob -Action "optimize" -Payload $payload
                Send-Json $res @{ ok = $true; jobId = $jobId }
                return
            }

            if ($path -eq "/api/module") {
                $module = "$($body.module)"
                $known = @(Get-OptimizerModuleCatalog | ForEach-Object { $_.Name })
                if ($known -notcontains $module) {
                    Send-Json $res @{ ok = $false; error = "Module không hợp lệ." } 400; return
                }
                $profile = "$($body.profile)"
                if (@("Balanced", "Competitive", "Extreme") -notcontains $profile) { $profile = "Competitive" }
                $payload = [ordered]@{
                    profile   = $profile
                    module    = $module
                    overrides = $body.overrides
                }
                $jobId = Start-WorkerJob -Action "module" -Payload $payload
                Send-Json $res @{ ok = $true; jobId = $jobId }
                return
            }

            if ($path -eq "/api/restore") {
                $backupName = "$($body.backup)"
                if ($backupName -notmatch '^[0-9A-Za-z\-]+$') {
                    Send-Json $res @{ ok = $false; error = "Tên bản sao lưu không hợp lệ." } 400; return
                }
                $backupPath = Join-Path (Join-Path $projectRoot "backup") $backupName
                if (-not (Test-Path $backupPath -PathType Container)) {
                    Send-Json $res @{ ok = $false; error = "Không tìm thấy bản sao lưu." } 404; return
                }
                $payload = [ordered]@{ backup = $backupName }
                $jobId = Start-WorkerJob -Action "restore" -Payload $payload
                Send-Json $res @{ ok = $true; jobId = $jobId }
                return
            }
        } catch {
            Send-Json $res @{ ok = $false; error = "$($_.Exception.Message)" } 500
            return
        }
    }

    if ($path -eq "/api/shutdown") {
        if ($method -ne "POST") { Send-Json $res @{ ok = $false; error = "Method not allowed" } 405; return }
        if (-not (Test-RequestOrigin $req)) { Send-Json $res @{ ok = $false; error = "Origin không hợp lệ." } 403; return }
        if (-not (Test-SessionCookie $req)) { Send-Json $res @{ ok = $false; error = "Phiên làm việc không hợp lệ." } 403; return }
        Send-Json $res @{ ok = $true }
        Write-ServerLog "Shutdown requested" "WARN"
        $script:ShutdownRequested = $true
        return
    }

    # ---- Static ----------------------------------------------------------------------------
    if ($method -eq "GET" -or $method -eq "HEAD") {
        Send-StaticFile -Response $res -RelativePath $path
        return
    }

    Send-Json $res @{ ok = $false; error = "Method not allowed" } 405
}

# ---------------------------------------------------------------------------------------------
# Boot
# ---------------------------------------------------------------------------------------------
$listener = $null
$boundPort = $Port
for ($tryPort = $Port; $tryPort -lt ($Port + 10); $tryPort++) {
    try {
        $probe = New-Object System.Net.HttpListener
        $probe.Prefixes.Add("http://localhost:$tryPort/")
        $probe.Start()
        $listener = $probe
        $boundPort = $tryPort
        break
    } catch {
        if ($probe) { try { $probe.Close() } catch {} }
    }
}

if (-not $listener) {
    Write-Host ""
    Write-Host "[X] Không mở được cổng 8686-8695. Kiểm tra process khác đang dùng cổng." -ForegroundColor Red
    Write-Host "Nhấn phím bất kỳ để thoát..."
    try { [Console]::ReadKey($true) | Out-Null } catch {}
    exit 1
}

$script:ShutdownRequested = $false

# Dọn job cũ hơn 7 ngày
try {
    Get-ChildItem $jobDir -File | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) } | Remove-Item -Force -ErrorAction SilentlyContinue
} catch {}

Write-Host ""
Write-Host "  ============================================================" -ForegroundColor DarkGray
Write-Host "   VALORANT OPTIMIZE 1.2.1 — WEB CONTROL" -ForegroundColor Cyan
Write-Host "  ============================================================" -ForegroundColor DarkGray
Write-Host "   URL      : http://localhost:$boundPort/" -ForegroundColor Green
Write-Host "   Admin    : $($script:IsElevated)" -ForegroundColor $(if ($script:IsElevated) { "Green" } else { "Yellow" })
Write-Host "   Log      : $($Global:LogFilePath)" -ForegroundColor DarkGray
Write-Host "   Dừng     : Ctrl+C hoặc nút Tắt server trên web UI" -ForegroundColor DarkGray
Write-Host ""

if (-not $script:IsElevated) {
    Write-Host "  [!] Chạy không có quyền Administrator: chỉ xem được trạng thái," -ForegroundColor Yellow
    Write-Host "      mọi thao tác áp dụng sẽ bị từ chối. Hãy chạy web\start-web.ps1." -ForegroundColor Yellow
    Write-Host ""
}

try {
    while (-not $script:ShutdownRequested) {
        $ctx = $null
        try {
            $ctx = $listener.GetContext()
        } catch {
            break
        }
        if ($null -eq $ctx) { continue }

        try {
            Handle-Request -Context $ctx
        } catch {
            Write-ServerLog "Handler error: $($_.Exception.Message)" "ERROR"
            try { Send-Json $ctx.Response @{ ok = $false; error = "$($_.Exception.Message)" } 500 } catch {}
        }

        if ($script:ShutdownRequested) { break }
    }
} finally {
    try { $listener.Stop() } catch {}
    try { $listener.Close() } catch {}
    Write-Host ""
    Write-Host "  Web server đã dừng." -ForegroundColor Yellow
}

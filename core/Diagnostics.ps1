# core/Diagnostics.ps1
# Chẩn đoán độ trễ thật + danh mục module cho cả TUI và web UI.
# Không có điểm sàn, không có trần "bản Free": 5 hạng mục x 20 điểm = 100.
# Điểm chỉ phụ thuộc trạng thái registry/thiết bị thực tế, nên áp dụng đủ module là đạt 100.

function Get-LatencyDiagnostics {
    param(
        [switch]$Force,
        [int]$MaxAgeSeconds = 20
    )

    # Cache ngan: dashboard ve lai moi lan bam phim, khong duoc goi CIM + powercfg moi lan.
    if (-not $Force -and $Global:LatencyDiagnosticsCache) {
        $age = ((Get-Date) - $Global:LatencyDiagnosticsCache.At).TotalSeconds
        if ($age -lt $MaxAgeSeconds) { return $Global:LatencyDiagnosticsCache.Data }
    }

    $checks = @()

    # 1. Kernel timer resolution requests -------------------------------------------------
    $timerPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel"
    $timerVal  = Get-RegistryPropertySafe -Path $timerPath -Name "GlobalTimerResolutionRequests" -Default 0
    $timerOk   = ($timerVal -eq 1)
    $checks += [pscustomobject]@{
        Id      = "timer"
        Label   = "Windows Kernel Timer"
        Module  = "Timer"
        Passed  = $timerOk
        Points  = $(if ($timerOk) { 20 } else { 0 })
        Max     = 20
        Current = $(if ($timerOk) { "Đã bật yêu cầu timer độ phân giải cao" } else { "Mặc định 15.6 ms (chưa yêu cầu timer)" })
        Target  = "GlobalTimerResolutionRequests = 1"
        Impact  = "Giảm độ trễ nhận click chuột"
    }

    # 2. GPU MSI mode ---------------------------------------------------------------------
    $msiOk      = $false
    $msiCurrent = "Không đọc được thiết bị đồ họa"
    try {
        $gpus = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue)
        if ($gpus.Count -gt 0) {
            $enabled = 0
            $total   = 0
            foreach ($gpu in $gpus) {
                if ([string]::IsNullOrWhiteSpace($gpu.PNPDeviceID)) { continue }
                $total++
                $msiPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($gpu.PNPDeviceID)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
                $val = Get-RegistryPropertySafe -Path $msiPath -Name "MSISupported" -Default 0
                if ($val -eq 1) { $enabled++ }
            }
            $msiOk = ($enabled -gt 0)
            $msiCurrent = "$enabled/$total GPU dùng MSI mode"
        }
    } catch {
        $msiOk = $false
    }
    $checks += [pscustomobject]@{
        Id      = "msi"
        Label   = "GPU & Audio Interrupts (MSI)"
        Module  = "GPU"
        Passed  = $msiOk
        Points  = $(if ($msiOk) { 20 } else { 0 })
        Max     = 20
        Current = $msiCurrent
        Target  = "MSISupported = 1 trên GPU rời"
        Impact  = "Giảm DPC latency khi khung hình và âm thanh cùng lúc"
    }

    # 3. Power plan -----------------------------------------------------------------------
    $planGuid = ""
    $planName = "Không đọc được"
    try {
        $activePlan = powercfg /getactivescheme 2>$null
        if ($activePlan -match "GUID: ([a-f0-9\-]+)\s+\((.+)\)") {
            $planGuid = $Matches[1]
            $planName = $Matches[2]
        }
    } catch {}
    $highPerfGuids = @(
        "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c",   # High performance
        "e9a42b02-d5df-448d-aa00-03f14749eb61"    # Ultimate performance
    )
    $planOk = ($highPerfGuids -contains $planGuid) -or ($planName -match "Ultimate|High performance|Hiệu năng cao|Cao")
    $checks += [pscustomobject]@{
        Id      = "power"
        Label   = "Power Plan & Core Parking"
        Module  = "PowerPlan"
        Passed  = $planOk
        Points  = $(if ($planOk) { 20 } else { 0 })
        Max     = 20
        Current = $planName
        Target  = "VieX Ultimate Performance (hoặc High performance)"
        Impact  = "Bỏ core parking, giữ xung nhịp ổn định khi combat"
    }

    # 4. MMCSS + network throttling -------------------------------------------------------
    $mmcssPath   = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
    $sysResp     = Get-RegistryPropertySafe -Path $mmcssPath -Name "SystemResponsiveness" -Default 20
    $netThrottle = Get-RegistryPropertySafe -Path $mmcssPath -Name "NetworkThrottlingIndex" -Default 10
    $mmcssOk     = ($sysResp -eq 0)
    $netOk       = ($netThrottle -eq -1 -or $netThrottle -eq 4294967295 -or $netThrottle -eq 0xffffffff)
    $bothOk      = ($mmcssOk -and $netOk)
    $checks += [pscustomobject]@{
        Id      = "mmcss"
        Label   = "MMCSS & Network Throttling"
        Module  = "MMCSS"
        Passed  = $bothOk
        Points  = $(if ($bothOk) { 20 } else { 0 })
        Max     = 20
        Current = "SystemResponsiveness=$sysResp, NetworkThrottlingIndex=$netThrottle"
        Target  = "SystemResponsiveness=0, NetworkThrottlingIndex=0xFFFFFFFF"
        Impact  = "Giảm nghẽn gói tin, ổn định âm thanh bước chân"
    }

    # 5. RAM tuning -----------------------------------------------------------------------
    $memPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management"
    $lsc     = Get-RegistryPropertySafe -Path $memPath -Name "LargeSystemCache" -Default 1
    $dpe     = Get-RegistryPropertySafe -Path $memPath -Name "DisablePagingExecutive" -Default 0
    $ramOk   = (($lsc -eq 0) -and ($dpe -eq 1))
    $checks += [pscustomobject]@{
        Id      = "ram"
        Label   = "Bộ nhớ & Paging Executive"
        Module  = "RAM"
        Passed  = $ramOk
        Points  = $(if ($ramOk) { 20 } else { 0 })
        Max     = 20
        Current = "LargeSystemCache=$lsc, DisablePagingExecutive=$dpe"
        Target  = "LargeSystemCache=0, DisablePagingExecutive=1"
        Impact  = "Giữ trang lõi trong RAM, giảm micro-stutter"
    }

    $score = 0
    foreach ($c in $checks) { $score += [int]$c.Points }
    $missing = @($checks | Where-Object { -not $_.Passed } | ForEach-Object { $_.Module } | Select-Object -Unique)

    $result = [pscustomobject]@{
        Score     = [int]$score
        Max       = 100
        Grade     = $(if ($score -ge 100) { "TỐI ƯU TOÀN DIỆN" } elseif ($score -ge 80) { "RẤT TỐT" } elseif ($score -ge 60) { "KHÁ" } elseif ($score -ge 40) { "TRUNG BÌNH" } else { "CHƯA TỐI ƯU" })
        Checks    = $checks
        Missing   = $missing
        Timestamp = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    }

    $Global:LatencyDiagnosticsCache = @{ At = (Get-Date); Data = $result }
    return $result
}

# Danh mục 22 module — nguồn dữ liệu duy nhất cho cả TUI và web UI.
function Get-OptimizerModuleCatalog {
    return @(
        [pscustomobject]@{ Name = "CPU";            Title = "CPU & lập lịch";        Category = "Hệ thống";      Risk = "low";    Description = "Win32PrioritySeparation, ưu tiên CPU/IO cho tiến trình Valorant." }
        [pscustomobject]@{ Name = "GPU";            Title = "GPU & đồ họa";          Category = "Đồ họa";        Risk = "medium"; Description = "HAGS, shader cache, tắt fullscreen optimization, bật MSI mode." }
        [pscustomobject]@{ Name = "RAM";            Title = "Bộ nhớ RAM";            Category = "Hệ thống";      Risk = "medium"; Description = "LargeSystemCache, DisablePagingExecutive, SysMain." }
        [pscustomobject]@{ Name = "Storage";        Title = "Ổ đĩa & TRIM";          Category = "Hệ thống";      Risk = "low";    Description = "NTFS last access, 8.3 name, gửi TRIM cho SSD." }
        [pscustomobject]@{ Name = "PowerPlan";      Title = "Nguồn điện";            Category = "Hệ thống";      Risk = "low";    Description = "Tạo và kích hoạt VieX Ultimate Performance." }
        [pscustomobject]@{ Name = "Timer";          Title = "Timer hệ thống";        Category = "Độ trễ";        Risk = "medium"; Description = "Tắt dynamic tick, yêu cầu timer độ phân giải cao." }
        [pscustomobject]@{ Name = "MMCSS";          Title = "MMCSS";                 Category = "Độ trễ";        Risk = "low";    Description = "SystemResponsiveness, NetworkThrottlingIndex, tác vụ Games." }
        [pscustomobject]@{ Name = "Services";       Title = "Dịch vụ Windows";       Category = "Hệ thống";      Risk = "high";   Description = "Tắt các dịch vụ không cần thiết theo profile." }
        [pscustomobject]@{ Name = "Network";        Title = "Mạng";                  Category = "Mạng & Input";  Risk = "medium"; Description = "TCPNoDelay, TcpAckFrequency, RSS, tắt EEE/FlowControl." }
        [pscustomobject]@{ Name = "Mouse";          Title = "Chuột";                 Category = "Mạng & Input";  Risk = "low";    Description = "Xoá gia tốc chuột, tỷ lệ di chuyển 1:1." }
        [pscustomobject]@{ Name = "Keyboard";       Title = "Bàn phím";              Category = "Mạng & Input";  Risk = "low";    Description = "KeyboardDelay=0, KeyboardSpeed=31, tắt Sticky/Filter/Toggle Keys." }
        [pscustomobject]@{ Name = "Input";          Title = "Hàng đợi Input";        Category = "Mạng & Input";  Risk = "low";    Description = "MouseDataQueueSize, KeyboardDataQueueSize." }
        [pscustomobject]@{ Name = "Audio";          Title = "Âm thanh";              Category = "Độ trễ";        Risk = "low";    Description = "Exclusive mode, MMCSS Audio task." }
        [pscustomobject]@{ Name = "Security";       Title = "Bảo mật";               Category = "Hệ thống";      Risk = "high";   Description = "Tắt VBS/HVCI khi được yêu cầu rõ ràng; Defender giữ nguyên." }
        [pscustomobject]@{ Name = "Telemetry";      Title = "Telemetry";             Category = "Hệ thống";      Risk = "low";    Description = "Tắt telemetry và dịch vụ báo cáo." }
        [pscustomobject]@{ Name = "Xbox";           Title = "Xbox & Game DVR";       Category = "Game";          Risk = "low";    Description = "Tắt Game DVR và dịch vụ Xbox không dùng." }
        [pscustomobject]@{ Name = "GameMode";       Title = "Game Mode";             Category = "Game";          Risk = "low";    Description = "Bật Game Mode, tắt policy Game DVR." }
        [pscustomobject]@{ Name = "GameStart";      Title = "Khởi động Valorant";    Category = "Game";          Risk = "low";    Description = "Dọn log, crash dump và cache web của game." }
        [pscustomobject]@{ Name = "BackgroundApps"; Title = "Ứng dụng nền";          Category = "Game";          Risk = "medium"; Description = "Tắt ứng dụng UWP chạy ngầm." }
        [pscustomobject]@{ Name = "Visual";         Title = "Hiệu ứng hình ảnh";     Category = "Hệ thống";      Risk = "low";    Description = "Tắt animation Windows, giữ ClearType." }
        [pscustomobject]@{ Name = "Process";        Title = "Ưu tiên tiến trình";    Category = "Game";          Risk = "low";    Description = "ForegroundLockTimeout, nâng ưu tiên VALORANT." }
        [pscustomobject]@{ Name = "Cleanup";        Title = "Dọn dẹp tệp rác";       Category = "Dọn dẹp";       Risk = "low";    Description = "Xoá Temp và crash dump." }
    )
}

# Toàn bộ năng lực đã mở — không còn tầng VIP/khoá.
function Get-OptimizerCapabilities {
    return @(
        [pscustomobject]@{ Title = "22/22 module tối ưu";        Detail = "Áp dụng riêng lẻ hoặc theo profile, không module nào bị khoá." }
        [pscustomobject]@{ Title = "3/3 profile";                Detail = "Balanced, Competitive và Extreme đều dùng được đầy đủ." }
        [pscustomobject]@{ Title = "Chẩn đoán độ trễ 100 điểm";  Detail = "Chấm điểm thật theo 5 hạng mục, không còn mức trần." }
        [pscustomobject]@{ Title = "MSI mode cho GPU";           Detail = "Trước đây chỉ quảng cáo ở bản VIP, nay nằm trong module GPU." }
        [pscustomobject]@{ Title = "Timer độ phân giải cao";     Detail = "GlobalTimerResolutionRequests + tắt dynamic tick." }
        [pscustomobject]@{ Title = "Tắt VBS/HVCI theo yêu cầu";  Detail = "Mở cho mọi phiên bản Windows khi bạn chủ động bật." }
        [pscustomobject]@{ Title = "Chỉnh mọi tham số profile";  Detail = "Sửa trực tiếp JSON cấu hình trong web UI." }
        [pscustomobject]@{ Title = "Sao lưu & khôi phục";        Detail = "Snapshot trước mỗi lần áp dụng, khôi phục một chạm." }
        [pscustomobject]@{ Title = "Nhật ký đầy đủ";             Detail = "Mọi thay đổi được ghi vào logs\\ValorantOptimize.log." }
        [pscustomobject]@{ Title = "Điều khiển bằng web";        Detail = "Local API trên 127.0.0.1, không phụ thuộc dịch vụ ngoài." }
    )
}

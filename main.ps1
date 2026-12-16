# main.ps1
# Main Entrypoint cho Valorant Optimize v1.2.1

# 0. Xac dinh duong dan tuyet doi va thu muc lam viec
$scriptPath = $PSCommandPath
if (-not $scriptPath) {
    if ($MyInvocation.MyCommand.Path) {
        $scriptPath = $MyInvocation.MyCommand.Path
    } elseif ($MyInvocation.MyCommand.Definition) {
        $scriptPath = $MyInvocation.MyCommand.Definition
    } else {
        $scriptPath = Join-Path $PWD.Path "main.ps1"
    }
}
$PSScriptRoot = Split-Path -Parent $scriptPath
if (-not $PSScriptRoot) { $PSScriptRoot = $PWD.Path }
Set-Location -Path $PSScriptRoot

# 0.5 Console character pipeline — PHẢI chạy trước mọi ký tự xuất ra (kể cả banner UAC).
#     Không có bước này, powershell.exe 5.1 ghi chuỗi qua code page OEM (850/437/1258) và
#     toàn bộ dấu tiếng Việt biến thành '?'.
$encodingBootstrap = Join-Path $PSScriptRoot "core\Encoding.ps1"
if (Test-Path $encodingBootstrap) {
    . $encodingBootstrap
    Initialize-ConsoleEncoding | Out-Null
}

# 1. Kiem tra quyen Administrator
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[!] Automatically requesting Administrator privileges..." -ForegroundColor Yellow
    try {
        Start-Process powershell.exe -WorkingDirectory "$PSScriptRoot" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`"" -Verb RunAs
        Exit
    } catch {
        Write-Host "[X] FATAL ERROR: Administrator privileges not granted!" -ForegroundColor Red
        Write-Host "Press any key to exit..." -ForegroundColor Gray
        try { [Console]::ReadKey($true) | Out-Null } catch { Read-Host }
        Exit
    }
}

try {
    # 2. Nap Loader va khoi tao du an
    . (Join-Path $PSScriptRoot "core\Loader.ps1")
    Initialize-Project

# 3. Man hinh mo au (Loading & Logo)
Draw-StartupLogo

# 4. Vong lap giao dien chinh
$menuItems = @(
    "Dashboard",
    "Optimize Mode",
    "One Click Optimize",
    "Latency Diagnostics",
    "Restore",
    "Log",
    "Web Control Panel",
    "About",
    "Exit"
)

$activeMenu = 0
$sysInfo = Get-SystemInfo # Thu thap thong tin ban au

function Show-Dashboard {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ SYSTEM STATUS DASHBOARD ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    # Ve cac cot thong tin
    Move-Cursor 28 5
    Write-Ansi "HARDWARE INFO" -Color "BrightWhite" -Underline
    
    Move-Cursor 28 7
    Write-Ansi "CPU: " -Color "Gray" -NoNewLine
    Write-Ansi $sysInfo.CPUModel -Color "BrightCyan"
    
    Move-Cursor 28 8
    Write-Ansi "GPU: " -Color "Gray" -NoNewLine
    Write-Ansi $sysInfo.GPUModel -Color "BrightCyan"
    
    Move-Cursor 28 9
    Write-Ansi "RAM: " -Color "Gray" -NoNewLine
    Write-Ansi "$($sysInfo.RAMSizeGB) GB" -Color "BrightCyan"
    
    Move-Cursor 28 10
    Write-Ansi "OS:  " -Color "Gray" -NoNewLine
    Write-Ansi $sysInfo.OSName -Color "BrightCyan"
    
    Move-Cursor 28 12
    Write-Ansi "CURRENT CONFIGURATION" -Color "BrightWhite" -Underline
    
    # Trang thai Game Mode
    Move-Cursor 28 14
    Write-Ansi "Game Mode: " -Color "Gray" -NoNewLine
    if ($sysInfo.GameMode) {
        Write-Ansi "[V] Enabled" -Color "BrightGreen"
    } else {
        Write-Ansi "[X] Disabled" -Color "BrightRed"
    }
    
    # Trang thai VBS
    Move-Cursor 28 15
    Write-Ansi "Virtualization-Based Security (VBS): " -Color "Gray" -NoNewLine
    if ($sysInfo.VBS) {
        Write-Ansi "[!] Enabled (Reduces Gaming Performance)" -Color "BrightRed"
    } else {
        Write-Ansi "[V] Disabled (Optimized)" -Color "BrightGreen"
    }
    
    # Trang thai Memory Integrity
    Move-Cursor 28 16
    Write-Ansi "Memory Integrity (HVCI): " -Color "Gray" -NoNewLine
    if ($sysInfo.MemoryIntegrity) {
        Write-Ansi "[!] Enabled" -Color "BrightRed"
    } else {
        Write-Ansi "[V] Disabled" -Color "BrightGreen"
    }
    
    # Trang thai Power Plan
    Move-Cursor 28 17
    Write-Ansi "Power Plan: " -Color "Gray" -NoNewLine
    if ($sysInfo.PowerPlanName -match "Ultimate") {
        Write-Ansi "[V] $($sysInfo.PowerPlanName)" -Color "BrightGreen" -Bold
    } else {
        Write-Ansi "[i] $($sysInfo.PowerPlanName) (Ultimate is Recommended)" -Color "BrightYellow"
    }
    
    # Trang thai Valorant
    Move-Cursor 28 18
    Write-Ansi "Valorant: " -Color "Gray" -NoNewLine
    if ($sysInfo.ValorantInstalled) {
        Write-Ansi "[V] Installed" -Color "BrightGreen"
    } else {
        Write-Ansi "[X] Not Installed" -Color "BrightRed"
    }
    
    Move-Cursor 28 20
    Write-Ansi "Riot Vanguard: " -Color "Gray" -NoNewLine
    if ($sysInfo.VanguardInstalled) {
        Write-Ansi "[V] Running" -Color "BrightGreen"
    } else {
        Write-Ansi "[X] Not Running/Installed" -Color "BrightRed"
    }
    
    Move-Cursor 28 22
    Write-Ansi "Profile Classification: " -Color "Gray" -NoNewLine
    Write-Ansi $sysInfo.DeviceProfile -Color "BrightYellow" -Bold
    
    Move-Cursor 28 24
    Write-Ansi "[*] EDITION: " -Color "BrightGreen" -Bold -NoNewLine
    Write-Ansi "Full Access — 22/22 module, 3/3 profile, không giới hạn" -Color "BrightWhite"

    # Diem do tre thuc te (cache 20s trong Diagnostics.ps1)
    $dashDiag = Get-LatencyDiagnostics
    $scoreColor = if ($dashDiag.Score -ge 80) { "BrightGreen" } elseif ($dashDiag.Score -ge 40) { "BrightYellow" } else { "BrightRed" }
    Move-Cursor 28 25
    Write-Ansi "Latency Score: " -Color "Gray" -NoNewLine
    Write-Ansi "$($dashDiag.Score)/100 " -Color $scoreColor -Bold -NoNewLine
    Write-Ansi "($($dashDiag.Grade))" -Color "BrightCyan"

    # Footer nho huong dan
    Move-Cursor 28 27
    Write-Ansi "[i] Tip: Use Up/Down arrows to navigate and Enter to select!" -Color "Gray"
}

function Show-OptimizePage {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ OPTIMIZE MODE ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    $optItems = @(
        "[V] Competitive (Recommended for Tryharders)",
        "[~] Balanced (Smooth, keeps battery stable)",
        "[!] Extreme (Max performance, disables security)",
        "< Go back to Main Menu"
    )
    
    $sel = 0
    $subLoop = $true
    
    while ($subLoop) {
        # Ve danh sach che o
        for ($i = 0; $i -lt $optItems.Count; $i++) {
            Move-Cursor 30 (6 + $i * 2)
            if ($i -eq $sel) {
                Write-Ansi "> $($optItems[$i])" -Color "BrightCyan" -Bold
            } else {
                Write-Ansi "  $($optItems[$i])" -Color "White"
            }
            # Them khoang trang em
            Write-Host (" " * 15) -NoNewLine
        }
        
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            "UpArrow" {
                if ($sel -gt 0) { $sel-- } else { $sel = $optItems.Count - 1 }
            }
            "DownArrow" {
                if ($sel -lt ($optItems.Count - 1)) { $sel++ } else { $sel = 0 }
            }
            "Enter" {
                if ($sel -eq 3) {
                    $subLoop = $false
                } else {
                    $profileName = "Balanced"
                    $configObj = $Global:ConfigBalanced
                    
                    if ($sel -eq 0) {
                        $profileName = "Competitive"
                        $configObj = $Global:ConfigCompetitive
                    } elseif ($sel -eq 2) {
                        $profileName = "Extreme"
                        $configObj = $Global:ConfigExtreme
                    }
                    
                    # Xac nhan truoc khi ap dung
                    $msg = "Are you sure you want to apply the $profileName profile?"
                    if ($profileName -eq "Extreme") {
                        $msg = "[!] WARNING: Extreme mode may weaken system security. Proceed anyway?"
                    }
                    
                    $confirm = Get-Confirmation -PromptMessage $msg -Row 15
                    if ($confirm) {
                        Clear-ContentArea
                        Move-Cursor 28 5
                        Write-Ansi "Optimizing profile: $profileName..." -Color "BrightCyan"
                        Start-BackupSession
                        
                        # Chay Apply cho tat ca module
                        $successCount = 0
                        $results = New-Object System.Collections.ArrayList
                        $modules = @("CPU", "GPU", "RAM", "Storage", "PowerPlan", "Timer", "MMCSS", "Services", "Network", "Mouse", "Keyboard", "Input", "Audio", "Security", "Telemetry", "Xbox", "GameMode", "GameStart", "BackgroundApps", "Visual", "Process", "Cleanup")
                        
                        for ($mIdx = 0; $mIdx -lt $modules.Count; $mIdx++) {
                            $mName = $modules[$mIdx]
                            $p = [int](($mIdx + 1) / $modules.Count * 100)
                            Draw-ProgressBar 28 7 $p "Đang tối ưu module: $mName..."
                            $applyFunc = "Apply-$mName"
                            $ok = $false
                            if (Get-Command $applyFunc -ErrorAction SilentlyContinue) {
                                try {
                                    Invoke-Expression "$applyFunc -Config `$configObj" | Out-Null
                                    $ok = $true
                                    $successCount++
                                } catch {}
                            }
                            [void]$results.Add([pscustomobject]@{ Name = $mName; Ok = $ok })
                            Start-Sleep -Milliseconds 100
                        }
                        
                        Save-BackupSession
                        $Global:LatencyDiagnosticsCache = $null
                        $afterDiag = Get-LatencyDiagnostics -Force
                        
                        Clear-ContentArea
                        Move-Cursor 28 2
                        Write-Ansi "[ KẾT QUẢ TỐI ƯU — PROFILE $($profileName.ToUpper()) ]" -Color "BrightCyan" -Bold
                        Draw-HorizontalLine 28 3 85 "-" "Gray"
                        
                        Move-Cursor 28 5
                        Write-Ansi "[V] Đã áp dụng $successCount/$($modules.Count) module." -Color "BrightGreen" -Bold
                        
                        # Luoi ket qua 3 cot
                        for ($i = 0; $i -lt $results.Count; $i++) {
                            $col = $i % 3
                            $rowIdx = [int][math]::Floor($i / 3)
                            $x = 30 + ($col * 27)
                            $y = 7 + $rowIdx
                            Move-Cursor $x $y
                            $label = "{0,-14}" -f $results[$i].Name
                            if ($results[$i].Ok) {
                                Write-Ansi "[V] " -Color "BrightGreen" -NoNewLine
                                Write-Ansi $label -Color "White"
                            } else {
                                Write-Ansi "[x] " -Color "BrightRed" -NoNewLine
                                Write-Ansi $label -Color "Gray"
                            }
                        }
                        
                        $scoreRow = 7 + [int][math]::Ceiling($results.Count / 3) + 1
                        Draw-HorizontalLine 28 $scoreRow 85 "-" "Gray"
                        
                        Move-Cursor 28 ($scoreRow + 1)
                        Write-Ansi "Điểm độ trễ sau tối ưu: " -Color "BrightWhite" -Bold -NoNewLine
                        $sc = if ($afterDiag.Score -ge 80) { "BrightGreen" } elseif ($afterDiag.Score -ge 40) { "BrightYellow" } else { "BrightRed" }
                        Write-Ansi "$($afterDiag.Score)/100 " -Color $sc -Bold -NoNewLine
                        Write-Ansi "($($afterDiag.Grade))" -Color "BrightCyan"
                        
                        Move-Cursor 28 ($scoreRow + 2)
                        if ($afterDiag.Missing.Count -gt 0) {
                            Write-Ansi "Còn thiếu: " -Color "Gray" -NoNewLine
                            Write-Ansi ($afterDiag.Missing -join ", ") -Color "BrightYellow"
                        } else {
                            Write-Ansi "Toàn bộ 5 hạng mục độ trễ đã đạt chuẩn." -Color "BrightGreen"
                        }
                        
                        Move-Cursor 28 ($scoreRow + 4)
                        Write-Ansi "[i] Khuyến nghị: khởi động lại PC để các thay đổi có hiệu lực." -Color "BrightWhite"
                        Move-Cursor 28 ($scoreRow + 6)
                        Write-Ansi "Nhấn phím bất kỳ để quay lại menu..." -Color "Gray"
                        [Console]::ReadKey($true) | Out-Null
                    }
                    $subLoop = $false
                }
            }
            "Escape" {
                $subLoop = $false
            }
        }
    }
    
    # Reload lai thong tin
    $Global:sysInfo = Get-SystemInfo
    Show-Dashboard
}

function Show-RestorePage {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ RESTORE SYSTEM CONFIGURATION ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    $backups = Get-BackupList
    if ($backups.Count -eq 0) {
        Move-Cursor 28 5
        Write-Ansi "No backup snapshots found in the system!" -Color "BrightRed"
        Move-Cursor 28 7
        Write-Ansi "Press any key to continue..." -Color "Gray"
        [Console]::ReadKey($true) | Out-Null
        Show-Dashboard
        return
    }
    
    Move-Cursor 28 5
    Write-Ansi "Select a backup to restore:" -Color "BrightWhite"
    
    $sel = 0
    $subLoop = $true
    
    while ($subLoop) {
        for ($i = 0; $i -lt $backups.Count; $i++) {
            Move-Cursor 30 (7 + $i)
            $folderName = $backups[$i].Name
            if ($i -eq $sel) {
                Write-Ansi "> $folderName" -Color "BrightCyan" -Bold
            } else {
                Write-Ansi "  $folderName" -Color "White"
            }
        }
        
        Move-Cursor 30 (7 + $backups.Count + 1)
        if ($sel -eq $backups.Count) {
            Write-Ansi "> < Go back" -Color "BrightCyan" -Bold
        } else {
            Write-Ansi "  Go back" -Color "White"
        }
        
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            "UpArrow" {
                if ($sel -gt 0) { $sel-- } else { $sel = $backups.Count }
            }
            "DownArrow" {
                if ($sel -lt $backups.Count) { $sel++ } else { $sel = 0 }
            }
            "Enter" {
                if ($sel -eq $backups.Count) {
                    $subLoop = $false
                } else {
                    $selectedBackup = $backups[$sel].FullName
                    $confirm = Get-Confirmation -PromptMessage "Do you want to restore this snapshot?" -Row 16
                    if ($confirm) {
                        Clear-ContentArea
                        Move-Cursor 28 5
                        Write-Ansi "Restoring configuration..." -Color "BrightCyan"
                        
                        # Chay khoi phuc
                        Restore-Snapshot -BackupDir $selectedBackup
                        
                        Move-Cursor 28 10
                        Write-Ansi "[V] Restore completed! Please restart your PC." -Color "BrightGreen" -Bold
                        Move-Cursor 28 12
                        Write-Ansi "Press any key to continue..." -Color "Gray"
                        [Console]::ReadKey($true) | Out-Null
                    }
                    $subLoop = $false
                }
            }
            "Escape" {
                $subLoop = $false
            }
        }
    }
    
    $Global:sysInfo = Get-SystemInfo
    Show-Dashboard
}

function Show-LogPage {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ ACTIVITY LOG ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    if (Test-Path $Global:LogFilePath) {
        $logs = Get-Content -Path $Global:LogFilePath -Tail 20 -Encoding UTF8
        $row = 5
        foreach ($line in $logs) {
            Move-Cursor 28 $row
            if ([string]::IsNullOrWhiteSpace($line)) {
                $row++
                continue
            }
            # Cat bot dong dai
            $trimmed = if ($line.Length -gt 88) { $line.Substring(0, 85) + "..." } else { $line }
            
            # To mau log line
            if ($trimmed -match "\[SUCCESS\]") {
                Write-Ansi $trimmed -Color "BrightGreen"
            } elseif ($trimmed -match "\[WARNING\]") {
                Write-Ansi $trimmed -Color "BrightYellow"
            } elseif ($trimmed -match "\[ERROR\]") {
                Write-Ansi $trimmed -Color "BrightRed"
            } else {
                Write-Ansi $trimmed -Color "Gray"
            }
            $row++
        }
    } else {
        Move-Cursor 28 5
        Write-Ansi "No log file found." -Color "Gray"
    }
    
    Move-Cursor 28 27
    Write-Ansi "Press any key to return to menu..." -Color "Gray"
    [Console]::ReadKey($true) | Out-Null
}

function Show-LatencyDiagnosticsPage {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ LATENCY DIAGNOSTICS — 5 HẠNG MỤC x 20 ĐIỂM ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    Move-Cursor 28 5
    Write-Ansi "Đang đọc timer, GPU, nguồn, MMCSS và bộ nhớ..." -Color "BrightWhite"
    
    $diag = Get-LatencyDiagnostics -Force
    
    Move-Cursor 28 5
    Write-Ansi (" " * 80) -NoNewLine
    Move-Cursor 28 5
    Write-Ansi "[OK] Chấm điểm xong lúc $($diag.Timestamp)" -Color "BrightGreen"
    
    $row = 7
    foreach ($c in $diag.Checks) {
        Move-Cursor 28 $row
        $markColor = if ($c.Passed) { "BrightGreen" } else { "BrightRed" }
        $mark = if ($c.Passed) { "[V]" } else { "[ ]" }
        Write-Ansi "$mark " -Color $markColor -Bold -NoNewLine
        Write-Ansi $c.Label -Color "BrightWhite" -Bold -NoNewLine
        Write-Ansi "  $($c.Points)/$($c.Max)" -Color $markColor -Bold
        
        Move-Cursor 32 ($row + 1)
        Write-Ansi "Hiện tại: " -Color "Gray" -NoNewLine
        Write-Ansi $c.Current -Color "BrightYellow"
        
        Move-Cursor 32 ($row + 2)
        Write-Ansi "Mục tiêu: " -Color "Gray" -NoNewLine
        Write-Ansi $c.Target -Color "Cyan" -NoNewLine
        Write-Ansi "  •  $($c.Impact)" -Color "Gray"
        
        $row += 3
        Start-Sleep -Milliseconds 40
    }
    
    Draw-HorizontalLine 28 $row 85 "-" "Gray"
    
    $scoreColor = if ($diag.Score -ge 80) { "BrightGreen" } elseif ($diag.Score -ge 40) { "BrightYellow" } else { "BrightRed" }
    Move-Cursor 28 ($row + 1)
    Write-Ansi "ĐIỂM TỐI ƯU ĐỘ TRỄ: " -Color "BrightWhite" -Bold -NoNewLine
    Write-Ansi "$($diag.Score) / 100 " -Color $scoreColor -Bold -NoNewLine
    Write-Ansi "— $($diag.Grade)" -Color "BrightCyan" -Bold
    
    Move-Cursor 28 ($row + 2)
    if ($diag.Missing.Count -gt 0) {
        Write-Ansi "Module cần chạy để đạt 100: " -Color "Gray" -NoNewLine
        Write-Ansi ($diag.Missing -join ", ") -Color "BrightYellow"
    } else {
        Write-Ansi "Toàn bộ 5 hạng mục đã đạt chuẩn — không còn gì để tối ưu." -Color "BrightGreen" -Bold
    }
    
    Move-Cursor 28 ($row + 4)
    Write-Ansi "[Esc] Quay lại menu chính" -Color "Gray"
    
    while ($true) {
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq "Escape" -or $key.Key -eq "Enter") { break }
    }
}

function Show-WebControlPage {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ WEB CONTROL PANEL — ĐIỀU KHIỂN BẰNG TRÌNH DUYỆT ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    Move-Cursor 28 5
    Write-Ansi "Toàn bộ 22 module, 3 profile và chẩn đoán đã mở khóa — không còn tầng VIP." -Color "BrightWhite"
    
    $row = 7
    foreach ($cap in (Get-OptimizerCapabilities)) {
        Move-Cursor 28 $row
        Write-Ansi "[V] " -Color "BrightGreen" -Bold -NoNewLine
        Write-Ansi $cap.Title -Color "BrightWhite" -Bold -NoNewLine
        Write-Ansi " — $($cap.Detail)" -Color "Gray"
        $row++
    }
    
    Draw-HorizontalLine 28 $row 85 "-" "Gray"
    Move-Cursor 28 ($row + 1)
    Write-Ansi "-> Nhấn [W] để khởi động web UI (localhost), [Esc] để quay lại." -Color "BrightYellow" -Bold
    Move-Cursor 28 ($row + 2)
    Write-Ansi "   Web UI mở trên trình duyệt, dùng cùng module API với menu này." -Color "Gray"
    
    $key = [Console]::ReadKey($true)
    if ($key.Key -eq "W") {
        $webStart = Join-Path $Global:ProjectRoot "web\start-web.ps1"
        if (Test-Path $webStart) {
            try {
                Start-Process powershell.exe -WorkingDirectory $Global:ProjectRoot -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$webStart`""
                Move-Cursor 28 ($row + 4)
                Write-Ansi "[OK] Đã mở cửa sổ web server. Địa chỉ mặc định: http://localhost:8686/" -Color "BrightGreen"
            } catch {
                Move-Cursor 28 ($row + 4)
                Write-Ansi "[X] Không khởi động được web server: $_" -Color "BrightRed"
            }
        } else {
            Move-Cursor 28 ($row + 4)
            Write-Ansi "[X] Không tìm thấy web\start-web.ps1" -Color "BrightRed"
        }
        Start-Sleep -Milliseconds 1200
    }
}

function Show-AboutPage {
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[ ABOUT ]" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    Move-Cursor 30 6
    Write-Ansi "[*] Valorant Optimize 1.2.1" -Color "BrightWhite" -Bold
    Move-Cursor 30 8
    Write-Ansi "- Author: " -Color "Gray" -NoNewLine
    Write-Ansi "VieX Digital & VieX Studio" -Color "BrightCyan" -Bold
    
    Move-Cursor 30 10
    Write-Ansi "- Goal: " -Color "Gray" -NoNewLine
    Write-Ansi "Provide a smooth FPS experience and reduce input lag" -Color "BrightWhite"
    Move-Cursor 32 11
    Write-Ansi "so you can climb ranks in Valorant without stuttering." -Color "BrightWhite"
    
    Move-Cursor 30 13
    Write-Ansi "- License: " -Color "Gray" -NoNewLine
    Write-Ansi "MIT License — dùng, sửa, chia sẻ và thương mại tự do." -Color "BrightWhite"
    Move-Cursor 32 14
    Write-Ansi "22/22 module và 3/3 profile mở hoàn toàn, không có bản giới hạn." -Color "Gray"
    
    Move-Cursor 30 16
    Write-Ansi "- Web Control Panel: " -Color "Gray" -NoNewLine
    Write-Ansi "web\start-web.ps1 (localhost:8686)" -Color "BrightCyan" -Bold
    Move-Cursor 32 17
    Write-Ansi "Bảng điều khiển HTML đầy đủ 22 module, 3 profile, sao lưu và nhật ký." -Color "Gray"
    
    Move-Cursor 30 19
    Write-Ansi "- Log: " -Color "Gray" -NoNewLine
    Write-Ansi "logs\ValorantOptimize.log" -Color "BrightWhite"
    
    Move-Cursor 28 23
    Write-Ansi "[i] Tip: Video games are for entertainment, remember to take care of your health!" -Color "BrightYellow"
    
    Move-Cursor 28 26
    Write-Ansi "Press any key to return to menu..." -Color "Gray"
    [Console]::ReadKey($true) | Out-Null
}

# Khoi tao ve layout chinh
Draw-Layout
Show-Dashboard

# Vong lap menu chinh
$running = $true
while ($running) {
    # Ve lai menu sidebar e highlight muc hien tai
    $sel = Get-MenuSelection $menuItems $activeMenu
    
    if ($sel -eq -1) {
        # Neu nhan ESC ngoai menu chinh
        continue
    }
    
    $activeMenu = $sel
    
    switch ($sel) {
        0 { Show-Dashboard }
        1 { Show-OptimizePage; $activeMenu = 0 }
        2 { Start-OneClickOptimize; $Global:sysInfo = Get-SystemInfo; Show-Dashboard; $activeMenu = 0 }
        3 { Show-LatencyDiagnosticsPage; Show-Dashboard; $activeMenu = 0 }
        4 { Show-RestorePage; $activeMenu = 0 }
        5 { Show-LogPage; Show-Dashboard; $activeMenu = 0 }
        6 { Show-WebControlPage; Show-Dashboard; $activeMenu = 0 }
        7 { Show-AboutPage; Show-Dashboard; $activeMenu = 0 }
        8 {
            # Thoat ung dung
            Clear-Screen
            Move-Cursor 0 0
            [Console]::CursorVisible = $true
            Write-Ansi "Exiting Valorant Optimize..." -Color "BrightYellow"
            $running = $false
        }
    }
}
} catch {
    Write-Host ""
    Write-Host "==========================================================" -ForegroundColor Red
    Write-Host "[X] UNHANDLED EXCEPTION IN VALORANT OPTIMIZE:" -ForegroundColor Red
    Write-Host "==========================================================" -ForegroundColor Red
    Write-Host $_.Exception.ToString() -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Press any key to exit..." -ForegroundColor Gray
    try { [Console]::ReadKey($true) | Out-Null } catch { Read-Host }
}








# core/OptimizeEngine.ps1
# Bo may Optimizing thong minh One Click cho Valorant Optimize 1.0.0

function Start-OneClickOptimize {
    Clear-ContentArea
    
    # Tieu e con tro
    Move-Cursor 28 2
    Write-Ansi "[*] ONE CLICK SMART OPTIMIZE ENGINE" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    Move-Cursor 28 5
    Write-Ansi "Đang phân tích hệ thống..." -Color "BrightWhite"
    Start-Sleep -Milliseconds 300
    
    # 1. Thu thap thong tin phan cung
    $sys = Get-SystemInfo
    
    $itemsToCheck = @(
        @{ Label = "CPU Model"; Value = $sys.CPUModel }
        @{ Label = "GPU Model"; Value = $sys.GPUModel }
        @{ Label = "RAM Size"; Value = "$($sys.RAMSizeGB) GB" }
        @{ Label = "Windows"; Value = $sys.OSName }
        @{ Label = "Device Type"; Value = if ($sys.IsLaptop) { "Laptop" } else { "Desktop" } }
        @{ Label = "Secure Boot"; Value = if ($sys.SecureBoot) { "Bật" } else { "Tắt" } }
        @{ Label = "Game Mode"; Value = if ($sys.GameMode) { "Bật" } else { "Tắt" } }
        @{ Label = "Memory Integrity"; Value = if ($sys.MemoryIntegrity) { "Bật" } else { "Tắt" } }
    )
    
    $row = 7
    foreach ($item in $itemsToCheck) {
        Move-Cursor 28 $row
        $dotCount = [Math]::Max(1, 30 - $item.Label.Length)
        $dots = "." * $dotCount
        Write-Ansi "$($item.Label) $dots " -Color "Gray" -NoNewLine
        $valText = if ($null -ne $item.Value) { "$($item.Value)" } else { "N/A" }
        Write-Ansi $valText -Color "BrightCyan"
        $row++
        Start-Sleep -Milliseconds 100
    }
    
    # 2. Phan loai Configuring va chon Profile toi uu phu hop
    $recommendedProfile = "Balanced"
    $configObject = $Global:ConfigBalanced
    
    if ($sys.DeviceProfile -eq "High-End PC") {
        $recommendedProfile = "Extreme"
        $configObject = $Global:ConfigExtreme
    } elseif ($sys.DeviceProfile -eq "Mid-End PC") {
        $recommendedProfile = "Competitive"
        $configObject = $Global:ConfigCompetitive
    }
    
    Move-Cursor 28 ($row + 1)
    Write-Ansi "Đã xác định hồ sơ thiết bị: " -Color "BrightWhite" -NoNewLine
    Write-Ansi "$($sys.DeviceProfile)" -Color "BrightGreen" -Bold
    
    Move-Cursor 28 ($row + 2)
    Write-Ansi "Profile tối ưu đề xuất: " -Color "BrightWhite" -NoNewLine
    Write-Ansi "$recommendedProfile" -Color "BrightYellow" -Bold
    
    # Neu phat hien laptop -> WARNING nhe nhang Gen Z
    if ($sys.IsLaptop) {
        Move-Cursor 28 ($row + 4)
        Write-Ansi "[PC] Đã phát hiện Laptop chơi game. Đang cấu hình nguồn bảo vệ quạt và pin nhà anh em!" -Color "BrightCyan"
        Start-Sleep -Milliseconds 500
    }
    
    # Xac nhan truoc khi toi uu
    $confirm = Get-Confirmation -PromptMessage "Bạn có muốn bắt đầu tối ưu ngay không?" -Row ($row + 6)
    if (-not $confirm) {
        Clear-ContentArea
        Move-Cursor 28 10
        Write-Ansi "Đã huỷ tối ưu. Hãy chọn lại menu bên trái nhà anh em! " -Color "BrightYellow"
        return
    }
    
    # 3. Chay Optimizing
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[*] TIẾN TRÌNH tối ưu hệ thống" -Color "BrightCyan" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    # Bat dau sao luu
    Move-Cursor 28 5
    Write-Ansi "Đang khởi tạo bản sao lưu..." -Color "BrightWhite"
    Start-BackupSession
    Start-Sleep -Milliseconds 500
    
    Move-Cursor 28 5
    Write-Ansi "Đang tiến hành tối ưu hoá các module hệ thống...               " -Color "BrightWhite"
    
    # Danh sach cac module chay
    $modules = @(
        @{ Name = "CPU"; Func = "Apply-CPU"; Verify = "Verify-CPU" }
        @{ Name = "GPU"; Func = "Apply-GPU"; Verify = "Verify-GPU" }
        @{ Name = "RAM"; Func = "Apply-RAM"; Verify = "Verify-RAM" }
        @{ Name = "Storage"; Func = "Apply-Storage"; Verify = "Verify-Storage" }
        @{ Name = "PowerPlan"; Func = "Apply-PowerPlan"; Verify = "Verify-PowerPlan" }
        @{ Name = "Timer"; Func = "Apply-Timer"; Verify = "Verify-Timer" }
        @{ Name = "MMCSS"; Func = "Apply-MMCSS"; Verify = "Verify-MMCSS" }
        @{ Name = "Services"; Func = "Apply-Services"; Verify = "Verify-Services" }
        @{ Name = "Network"; Func = "Apply-Network"; Verify = "Verify-Network" }
        @{ Name = "Mouse"; Func = "Apply-Mouse"; Verify = "Verify-Mouse" }
        @{ Name = "Keyboard"; Func = "Apply-Keyboard"; Verify = "Verify-Keyboard" }
        @{ Name = "Input"; Func = "Apply-Input"; Verify = "Verify-Input" }
        @{ Name = "Audio"; Func = "Apply-Audio"; Verify = "Verify-Audio" }
        @{ Name = "Security"; Func = "Apply-Security"; Verify = "Verify-Security" }
        @{ Name = "Telemetry"; Func = "Apply-Telemetry"; Verify = "Verify-Telemetry" }
        @{ Name = "Xbox"; Func = "Apply-Xbox"; Verify = "Verify-Xbox" }
        @{ Name = "GameMode"; Func = "Apply-GameMode"; Verify = "Verify-GameMode" }
        @{ Name = "GameStart"; Func = "Apply-GameStart"; Verify = "Verify-GameStart" }
        @{ Name = "BackgroundApps"; Func = "Apply-BackgroundApps"; Verify = "Verify-BackgroundApps" }
        @{ Name = "Visual"; Func = "Apply-Visual"; Verify = "Verify-Visual" }
        @{ Name = "Process"; Func = "Apply-Process"; Verify = "Verify-Process" }
        @{ Name = "Cleanup"; Func = "Apply-Cleanup"; Verify = "Verify-Cleanup" }
    )
    
    $successCount = 0
    $skipCount = 0
    $results = New-Object System.Collections.ArrayList
    
    for ($idx = 0; $idx -lt $modules.Count; $idx++) {
        $mod = $modules[$idx]
        $percent = [int](($idx + 1) / $modules.Count * 100)
        
        # Ve thanh tien trinh
        Draw-ProgressBar 28 6 $percent "Đang tối ưu module: $($mod.Name)..."
        
        # Chay ham apply tuong ung
        $ok = $false
        if (Get-Command $mod.Func -ErrorAction SilentlyContinue) {
            try {
                Invoke-Expression "$($mod.Func) -Config `$configObject" | Out-Null
                
                # Xac minh
                $verified = $true
                if (Get-Command $mod.Verify -ErrorAction SilentlyContinue) {
                    $verified = Invoke-Expression "$($mod.Verify) -Config `$configObject"
                }
                
                if ($verified) {
                    $successCount++
                    $ok = $true
                } else {
                    $skipCount++
                }
            } catch {
                Write-Log "ERROR Applying module $($mod.Name): $_" "ERROR"
                $skipCount++
            }
        } else {
            Write-Log "Bỏ qua module $($mod.Name) (Không tìm thấy lệnh thực thi)" "WARNING"
            $skipCount++
        }
        [void]$results.Add([pscustomobject]@{ Name = $mod.Name; Ok = $ok })
        
        Start-Sleep -Milliseconds 200
    }
    
    # Luu Backup snapshot
    Save-BackupSession
    
    # 4. Hien thi bao cao thuc te
    Clear-ContentArea
    Move-Cursor 28 2
    Write-Ansi "[*] TỐI ƯU HOÀN TẤT" -Color "BrightGreen" -Bold
    Draw-HorizontalLine 28 3 85 "-" "Gray"
    
    Move-Cursor 28 5
    Write-Ansi "Đã áp dụng $successCount/$($modules.Count) module — profile $recommendedProfile." -Color "BrightCyan" -Bold
    
    # Luoi ket qua 3 cot
    for ($i = 0; $i -lt $results.Count; $i++) {
        $col = $i % 3
        $rowIdx = [int][math]::Floor($i / 3)
        Move-Cursor (30 + ($col * 27)) (8 + $rowIdx)
        $label = "{0,-14}" -f $results[$i].Name
        if ($results[$i].Ok) {
            Write-Ansi "[V] " -Color "BrightGreen" -NoNewLine
            Write-Ansi $label -Color "White"
        } else {
            Write-Ansi "[x] " -Color "BrightRed" -NoNewLine
            Write-Ansi $label -Color "Gray"
        }
    }
    
    $diagRow = 8 + [int][math]::Ceiling($results.Count / 3) + 1
    Draw-HorizontalLine 28 $diagRow 85 "-" "Gray"
    
    $afterDiag = Get-LatencyDiagnostics -Force
    $scoreColor = if ($afterDiag.Score -ge 80) { "BrightGreen" } elseif ($afterDiag.Score -ge 40) { "BrightYellow" } else { "BrightRed" }
    Move-Cursor 28 ($diagRow + 1)
    Write-Ansi "Điểm độ trễ sau tối ưu: " -Color "BrightWhite" -Bold -NoNewLine
    Write-Ansi "$($afterDiag.Score)/100 " -Color $scoreColor -Bold -NoNewLine
    Write-Ansi "($($afterDiag.Grade))" -Color "BrightCyan"
    
    Move-Cursor 28 ($diagRow + 2)
    if ($afterDiag.Missing.Count -gt 0) {
        Write-Ansi "Hạng mục còn thiếu: " -Color "Gray" -NoNewLine
        Write-Ansi ($afterDiag.Missing -join ", ") -Color "BrightYellow"
    } else {
        Write-Ansi "Toàn bộ 5 hạng mục độ trễ đã đạt chuẩn tối đa." -Color "BrightGreen"
    }
    
    Move-Cursor 28 ($diagRow + 4)
    Write-Ansi "[i] Khuyến nghị: Hãy khởi động lại PC để các thay đổi hoạt động tốt nhất." -Color "BrightWhite"
    Move-Cursor 28 ($diagRow + 5)
    Write-Ansi "Chúc ae có những pha ACE thật cháy, giữ aim dính như keo 502 nha!" -Color "BrightYellow"
    
    Draw-HorizontalLine 28 ($diagRow + 7) 85 "-" "Gray"
    Move-Cursor 28 ($diagRow + 8)
    Write-Ansi "Nhấn phím bất kỳ để quay lại menu chính..." -Color "Gray"
    [Console]::ReadKey($true) | Out-Null
}









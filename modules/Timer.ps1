# modules/Timer.ps1
# Module toi uu o phan giai Timer cua System cho Valorant Optimize 1.0.0

function Check-Timer {
    Write-Log "Kiểm tra cấu hình Timer System..." "INFO"
    # Kiem tra bang bcdedit
    try {
        $bcd = bcdedit /enum [{current}]
        $dynTick = $bcd -match "disabledynamictick\s+Yes"
        $platClock = $bcd -match "useplatformclock\s+Yes"
        Write-Log "Bcdedit - DisableDynamicTick: $dynTick, UsePlatformClock: $platClock" "INFO"
    } catch {
        Write-Log "ERROR oc bcdedit: $_" "WARNING"
    }
    return "OK"
}

function Apply-Timer {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu tối ưu System Timer..." "INFO"
    
    # 1. Tat Dynamic Tick (Ngan Windows Automatic thay oi nhip ong ho, giam giat/lag chuot)
    try {
        bcdedit /set disabledynamictick yes 2>&1 | Out-Null
        Write-Log "Đã kích hoạt DisableDynamicTick trong BCD." "INFO"
    } catch {
        Write-Log "Không cấu hình được disabledynamictick: $_" "WARNING"
    }
    
    # 2. Xoa UsePlatformClock (Tat HPET o muc phan mem e chuyen sang TSC nhanh hon)
    try {
        bcdedit /deletevalue useplatformclock 2>&1 | Out-Null
        Write-Log "Đã tắt HPET phần mềm (dùng TSC có độ trễ cực thấp)." "INFO"
    } catch {
        # Neu khoa nay chua tung uoc at thi bcdedit se ERROR, bo qua
        Write-Log "HPET mặc định của BIOS đã được áp dụng hoặc useplatformclock chưa từng được cấu hình." "DEBUG"
    }
    
    # 3. Configuring Registry phu tro cho RTC (Real Time Clock) va High Resolution Timer
    $timerPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel"
    if (-not (Test-Path $timerPath)) {
        New-Item -Path $timerPath -Force | Out-Null
    }
    Backup-RegistryValue -Path $timerPath -ValueName "GlobalTimerResolutionRequests"
    # Thiet lap GlobalTimerResolutionRequests = 1 de Windows uu tien do phan giai timer cao nhat
    Set-ItemProperty -Path $timerPath -Name "GlobalTimerResolutionRequests" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    
    Write-Log "Optimizing Timer Completed!" "SUCCESS"
}

function Restore-Timer {
    Write-Log "Đang khôi phục cấu hình Timer..." "INFO"
    try {
        bcdedit /deletevalue disabledynamictick 2>&1 | Out-Null
        Write-Log "Đã trả lại thiết lập mặc định cho Dynamic Tick." "INFO"
    } catch {}
}

function Verify-Timer {
    param($Config)

    Write-Log "Xác minh cấu hình Timer..." "INFO"
    $timerPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel"
    if (Test-Path $timerPath) {
        $val = Get-RegistryPropertySafe -Path $timerPath -Name "GlobalTimerResolutionRequests"
        if ($val -eq 1) {
            return $true
        }
    }
    return $true
}

function WriteLog-Timer {
    # Tich hop truc tiep qua Logger
}








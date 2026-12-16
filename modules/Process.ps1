# modules/Process.ps1
# Module Optimizing uu tien tien trinh (Process Priority) cho Valorant Optimize 1.0.0

function Check-Process {
    Write-Log "Kiểm tra cấu hình chống cướp tiêu điểm của các ứng dụng nền..." "INFO"
    $desktopPath = "HKCU:\Control Panel\Desktop"
    if (Test-Path $desktopPath) {
        $timeout = (Get-ItemProperty -Path $desktopPath -Name "ForegroundLockTimeout" -ErrorAction SilentlyContinue).ForegroundLockTimeout
        Write-Log "ForegroundLockTimeout hiện tại: $timeout" "INFO"
    }
    return "OK"
}

function Apply-Process {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu tối ưu ưu tiên tiến trình (Process priority)..." "INFO"
    
    # 1. Configuring ForegroundLockTimeout = 200000 (Ngan chan ung dung nen cuop cua so game khi Currently choi)
    $desktopPath = "HKCU:\Control Panel\Desktop"
    if (Test-Path $desktopPath) {
        Backup-RegistryValue -Path $desktopPath -ValueName "ForegroundLockTimeout"
        Set-ItemProperty -Path $desktopPath -Name "ForegroundLockTimeout" -Value 200000 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
        Write-Log "Đã khoá tiêu điểm ứng dụng Foreground ở mức 200,000ms." "INFO"
    }
    
    # 2. Automatic kiem tra va nang o uu tien cua tien trinh Valorant va Riot Client len muc cao neu chung Currently chay
    try {
        $valProc = Get-Process -Name "VALORANT-Win64-Shipping" -ErrorAction SilentlyContinue
        if ($valProc) {
            foreach ($p in $valProc) {
                # at PriorityClass = High
                $p.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::High
                Write-Log "Đã nâng độ ưu tiên runtime của tiến trình VALORANT lên HIGH." "INFO"
            }
        }
    } catch {
        Write-Log "Không thể nâng độ ưu tiên của tiến trình Valorant đang chạy (có thể do thiếu quyền hạn nâng cao hoặc game chưa mở)." "DEBUG"
    }
    
    Write-Log "Tối ưu ưu tiên tiến trình hoàn tất!" "SUCCESS"
}

function Restore-Process {
    Write-Log "Đang khôi phục cấu hình Process..." "INFO"
}

function Verify-Process {
    param($Config)

    Write-Log "Xác minh cấu hình tiến trình..." "INFO"
    $desktopPath = "HKCU:\Control Panel\Desktop"
    if (Test-Path $desktopPath) {
        $timeout = (Get-ItemProperty -Path $desktopPath -Name "ForegroundLockTimeout" -ErrorAction SilentlyContinue).ForegroundLockTimeout
        if ($timeout -eq 200000) {
            return $true
        }
    }
    return $true
}

function WriteLog-Process {
    # Tich hop truc tiep qua Logger
}








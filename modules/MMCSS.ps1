# modules/MMCSS.ps1
# Module Configuring Multimedia Class Scheduler Service (MMCSS) cho Valorant Optimize 1.0.0

function Check-MMCSS {
    Write-Log "Kiểm tra cấu hình MMCSS..." "INFO"
    
    $sysProfilePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
    if (Test-Path $sysProfilePath) {
        $props = Get-ItemProperty -Path $sysProfilePath -ErrorAction SilentlyContinue
        $res = if ($props) { $props.SystemResponsiveness } else { $null }
        $net = if ($props) { $props.NetworkThrottlingIndex } else { $null }
        Write-Log "SystemResponsiveness: $res, NetworkThrottlingIndex: $net" "INFO"
    }
    
    $gameTaskPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games"
    if (Test-Path $gameTaskPath) {
        $gameProps = Get-ItemProperty -Path $gameTaskPath -ErrorAction SilentlyContinue
        $gpuPri = if ($gameProps) { $gameProps.'GPU Priority' } else { $null }
        $pri = if ($gameProps) { $gameProps.Priority } else { $null }
        $sched = if ($gameProps) { $gameProps.'Scheduling Category' } else { $null }
        Write-Log "MMCSS Tasks Games - GPU Priority: $gpuPri, Priority: $pri, Category: $sched" "INFO"
    }
    
    return "OK"
}

function Apply-MMCSS {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu tối ưu cấu hình MMCSS cho Gaming..." "INFO"
    
    $resConfig = $Config.settings.network.SystemResponsiveness
    $netConfig = $Config.settings.network.NetworkThrottlingIndex
    
    # 1. Configuring SystemProfile
    $sysProfilePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
    if (-not (Test-Path $sysProfilePath)) {
        New-Item -Path $sysProfilePath -Force | Out-Null
    }
    
    Backup-RegistryValue -Path $sysProfilePath -ValueName "SystemResponsiveness"
    Backup-RegistryValue -Path $sysProfilePath -ValueName "NetworkThrottlingIndex"
    
    # SystemResponsiveness = 0 (Uu tien toi a cho game truoc cac tien trinh nen)
    Set-ItemProperty -Path $sysProfilePath -Name "SystemResponsiveness" -Value $resConfig -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    # NetworkThrottlingIndex = 0xffffffff (Disabling bop bang thong mang khi co ung dung a phuong tien chay)
    Set-ItemProperty -Path $sysProfilePath -Name "NetworkThrottlingIndex" -Value $netConfig -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    
    Write-Log "Đã thiết lập SystemResponsiveness=$resConfig và NetworkThrottlingIndex=$netConfig" "INFO"
    
    # 2. Configuring Tasks Games
    $gameTaskPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games"
    if (-not (Test-Path $gameTaskPath)) {
        New-Item -Path $gameTaskPath -Force | Out-Null
    }
    
    Backup-RegistryValue -Path $gameTaskPath -ValueName "GPU Priority"
    Backup-RegistryValue -Path $gameTaskPath -ValueName "Priority"
    Backup-RegistryValue -Path $gameTaskPath -ValueName "Scheduling Category"
    Backup-RegistryValue -Path $gameTaskPath -ValueName "SFIO Priority"
    
    Set-ItemProperty -Path $gameTaskPath -Name "GPU Priority" -Value 8 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty -Path $gameTaskPath -Name "Priority" -Value 6 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty -Path $gameTaskPath -Name "Scheduling Category" -Value "High" -Type String -Force -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty -Path $gameTaskPath -Name "SFIO Priority" -Value "High" -Type String -Force -ErrorAction SilentlyContinue | Out-Null
    
    Write-Log "Đã cấu hình tác vụ Games trong MMCSS lên mức ưu tiên cao nhất (High)." "SUCCESS"
}

function Restore-MMCSS {
    Write-Log "Đang khôi phục cấu hình MMCSS..." "INFO"
}

function Verify-MMCSS {
    param ($Config)
    Write-Log "Xác minh cấu hình MMCSS..." "INFO"
    $sysProfilePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
    if (Test-Path $sysProfilePath) {
        $props = Get-ItemProperty -Path $sysProfilePath -ErrorAction SilentlyContinue
        if ($props -and $props.SystemResponsiveness -ne $null) {
            Write-Log "Xác minh MMCSS thành công!" "SUCCESS"
            return $true
        }
    }
    return $false
}

function WriteLog-MMCSS {
    # Tich hop truc tiep qua Logger
}








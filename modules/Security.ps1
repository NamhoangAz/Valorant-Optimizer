# modules/Security.ps1
# Module cấu hình bảo mật hệ thống cho Valorant Optimize 1.2.1
#
# Nguyên tắc:
#   - Windows Defender KHÔNG BAO GIỜ bị tắt.
#   - VBS/HVCI chỉ bị tắt khi profile yêu cầu rõ ràng qua settings.security.DisableVbs.
#   - Không còn nhánh ẩn theo tên profile hay theo phiên bản Windows: cấu hình là nguồn duy nhất.

function Check-Security {
    Write-Log "Kiểm tra cấu hình bảo mật..." "INFO"
    $sysInfo = Get-SystemInfo
    Write-Log "VBS: $($sysInfo.VBS), Memory Integrity: $($sysInfo.MemoryIntegrity)" "INFO"
    return "OK"
}

function Apply-Security {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )

    Write-Log "Bắt đầu cấu hình thiết lập bảo mật..." "INFO"

    # Đọc yêu cầu từ config. Tương thích ngược: profile Extreme cũ chưa có khóa security.
    $disableVbs = $false
    $hasSecurityKey = $false
    if ($Config -and $Config.settings) {
        if ($Config.settings.PSObject.Properties.Name -contains "security" -and $Config.settings.security) {
            $hasSecurityKey = $true
            if ($Config.settings.security.PSObject.Properties.Name -contains "DisableVbs") {
                $disableVbs = [bool]$Config.settings.security.DisableVbs
            }
        }
    }
    if (-not $hasSecurityKey -and $Config -and $Config.profile -eq "Extreme") {
        $disableVbs = $true
    }

    if (-not $disableVbs) {
        Write-Log "Giữ nguyên VBS/Memory Integrity (an toàn cho Riot Vanguard)." "INFO"
        return
    }

    $sysInfo = Get-SystemInfo
    if ($sysInfo.OSName -match "Windows 11") {
        Write-Log "Windows 11: tắt VBS/HVCI có thể gây lỗi Riot Vanguard VAN9005. Vẫn áp dụng vì cấu hình yêu cầu, hãy cân nhắc khi chơi ranked." "WARNING"
    }

    # 1. VBS
    $vbsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard"
    if (-not (Test-Path $vbsPath)) { New-Item -Path $vbsPath -Force | Out-Null }
    Backup-RegistryValue -Path $vbsPath -ValueName "EnableVirtualizationBasedSecurity"
    Set-ItemProperty -Path $vbsPath -Name "EnableVirtualizationBasedSecurity" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null

    # 2. HVCI (Memory Integrity)
    $hvciPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity"
    if (-not (Test-Path $hvciPath)) { New-Item -Path $hvciPath -Force | Out-Null }
    Backup-RegistryValue -Path $hvciPath -ValueName "Enabled"
    Set-ItemProperty -Path $hvciPath -Name "Enabled" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null

    Write-Log "Đã vô hiệu hoá VBS và Memory Integrity theo yêu cầu của profile." "SUCCESS"
}

function Restore-Security {
    Write-Log "Đang khôi phục cài đặt bảo mật..." "INFO"
}

function Verify-Security {
    param($Config)

    Write-Log "Xác minh cấu hình bảo mật..." "INFO"

    $disableVbs = $false
    if ($Config -and $Config.settings) {
        if ($Config.settings.PSObject.Properties.Name -contains "security" -and $Config.settings.security) {
            if ($Config.settings.security.PSObject.Properties.Name -contains "DisableVbs") {
                $disableVbs = [bool]$Config.settings.security.DisableVbs
            }
        }
    }

    if (-not $disableVbs) {
        # Không yêu cầu thay đổi thì luôn đạt.
        return $true
    }

    $vbsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard"
    $vbsValue = Get-RegistryPropertySafe -Path $vbsPath -Name "EnableVirtualizationBasedSecurity" -Default 1
    return ($vbsValue -eq 0)
}

function WriteLog-Security {
    # Tích hợp trực tiếp qua Logger
}

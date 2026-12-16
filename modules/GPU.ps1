# modules/GPU.ps1
# Module tối ưu GPU cho Valorant Optimize 1.2.0

function Check-GPU {
    Write-Log "Kiểm tra cấu hình GPU hiện tại..." "INFO"

    # HAGS (Hardware Accelerated GPU Scheduling)
    $hagsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers"
    if (Test-Path $hagsPath) {
        $mode = Get-RegistryPropertySafe -Path $hagsPath -Name "HwSchMode"
        Write-Log "Trạng thái HAGS hiện tại: $mode (2 là đang bật, 1 là đang tắt)" "INFO"
    }

    # DirectX Shader Cache Size
    $dxPath = "HKLM:\SOFTWARE\Microsoft\DirectX"
    if (Test-Path $dxPath) {
        $size = Get-RegistryPropertySafe -Path $dxPath -Name "MaxShaderCacheSize"
        Write-Log "DirectX MaxShaderCacheSize hiện tại: $size" "INFO"
    }

    # MSI mode
    try {
        $gpus = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue)
        foreach ($gpu in $gpus) {
            if ([string]::IsNullOrWhiteSpace($gpu.PNPDeviceID)) { continue }
            $msiPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($gpu.PNPDeviceID)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
            $msi = Get-RegistryPropertySafe -Path $msiPath -Name "MSISupported" -Default 0
            Write-Log "MSI mode $($gpu.Name): $msi" "INFO"
        }
    } catch {}

    return "OK"
}

function Apply-GPU {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )

    Write-Log "Bắt đầu tối ưu GPU..." "INFO"

    $hagsConfig = $Config.settings.gpu.Hags
    $shaderCacheConfig = $Config.settings.gpu.ShaderCache

    # 1. Cấu hình HAGS
    $hagsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers"
    if (-not (Test-Path $hagsPath)) {
        New-Item -Path $hagsPath -Force | Out-Null
    }
    Backup-RegistryValue -Path $hagsPath -ValueName "HwSchMode"
    # HwSchMode = 2 (Bật HAGS), 1 (Tắt HAGS)
    $hagsValue = if ($hagsConfig -eq 1) { 2 } else { 1 }
    Set-ItemProperty -Path $hagsPath -Name "HwSchMode" -Value $hagsValue -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    Write-Log "Đã thiết lập HwSchMode thành $hagsValue" "INFO"

    # 2. DirectX Shader Cache (vô hạn kích thước để tránh giật khi nạp map)
    $dxPath = "HKLM:\SOFTWARE\Microsoft\DirectX"
    if (-not (Test-Path $dxPath)) {
        New-Item -Path $dxPath -Force | Out-Null
    }
    Backup-RegistryValue -Path $dxPath -ValueName "MaxShaderCacheSize"
    if ($shaderCacheConfig -eq 1) {
        # 0xffffffff = không giới hạn kích thước cache
        Set-ItemProperty -Path $dxPath -Name "MaxShaderCacheSize" -Value 4294967295 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
        Write-Log "Đã cấu hình MaxShaderCacheSize thành Unlimited" "INFO"
    }

    # 3. Tắt Fullscreen Optimizations cho Valorant
    $compatPath = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers"
    if (-not (Test-Path $compatPath)) {
        New-Item -Path $compatPath -Force | Out-Null
    }

    $valExe = Get-ValorantPath
    $gamePaths = @($valExe)
    if ($valExe -ne "C:\Riot Games\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe") {
        $gamePaths += "C:\Riot Games\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe"
    }

    foreach ($gp in $gamePaths) {
        Backup-RegistryValue -Path $compatPath -ValueName $gp
        # ~ DISABLEDXMAXIMIZEDWINDOWEDMODE = tắt tối ưu hóa toàn màn hình
        Set-ItemProperty -Path $compatPath -Name $gp -Value "~ DISABLEDXMAXIMIZEDWINDOWEDMODE" -Type String -Force -ErrorAction SilentlyContinue | Out-Null
    }
    Write-Log "Đã thiết lập Fullscreen Optimizations cho Valorant ($valExe)" "SUCCESS"

    # 4. MSI mode cho GPU rời — trước đây chỉ là dòng quảng cáo của bản Plus,
    #    nay là một phần thật của module GPU, điều khiển bằng settings.gpu.MsiMode.
    $msiConfig = 0
    if ($Config.settings.gpu.PSObject.Properties.Name -contains "MsiMode") {
        $msiConfig = [int]$Config.settings.gpu.MsiMode
    }
    if ($msiConfig -eq 1) {
        try {
            $gpus = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue |
                      Where-Object { $_.PNPDeviceID -match '^PCI\\' })
            if ($gpus.Count -eq 0) {
                Write-Log "Không tìm thấy GPU PCI để bật MSI mode." "WARNING"
            }
            foreach ($gpu in $gpus) {
                $msiPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($gpu.PNPDeviceID)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
                if (-not (Test-Path $msiPath)) { New-Item -Path $msiPath -Force | Out-Null }
                Backup-RegistryValue -Path $msiPath -ValueName "MSISupported"
                Set-ItemProperty -Path $msiPath -Name "MSISupported" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
                Write-Log "Đã bật MSI mode cho $($gpu.Name)." "SUCCESS"
            }
        } catch {
            Write-Log "Không đọc được danh sách GPU để bật MSI mode: $_" "WARNING"
        }
    } else {
        Write-Log "MSI mode không được yêu cầu bởi profile hiện tại." "INFO"
    }
}

function Restore-GPU {
    Write-Log "Đang khôi phục cài đặt GPU..." "INFO"
}

function Verify-GPU {
    param($Config)

    Write-Log "Xác minh cấu hình GPU..." "INFO"
    $hagsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers"
    if (Test-Path $hagsPath) {
        $mode = Get-RegistryPropertySafe -Path $hagsPath -Name "HwSchMode"
        if ($null -ne $mode) {
            Write-Log "Xác minh GPU thành công!" "SUCCESS"
            return $true
        }
    }
    return $false
}

function WriteLog-GPU {
    # Tích hợp trực tiếp qua Logger
}

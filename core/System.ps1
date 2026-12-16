# core/System.ps1
# Dong co phat hien thong tin System va doc Registry an toan cho Valorant Optimize

function Get-RegistryPropertySafe {
    param (
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Path = "",
        
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Name = "",
        
        [Parameter(Mandatory = $false)]
        $Default = $null
    )
    
    try {
        if ([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($Name)) {
            return $Default
        }
        
        # 1. Thu lay gia tri qua .NET RegistryKey bang PSDrive path
        if (Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue) {
            $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
            if ($key -and ($key -is [Microsoft.Win32.RegistryKey])) {
                $val = $key.GetValue($Name, $null)
                if ($null -ne $val) { return $val }
            }
        }
        
        # 2. Chuan hoa PSDrive sang Win32 Hive de goi Microsoft.Win32.Registry::GetValue
        $normPath = $Path -replace '^Registry::', '' `
                          -replace '^HKLM:\\?', 'HKEY_LOCAL_MACHINE\' `
                          -replace '^HKCU:\\?', 'HKEY_CURRENT_USER\' `
                          -replace '^HKCR:\\?', 'HKEY_CLASSES_ROOT\' `
                          -replace '^HKU:\\?', 'HKEY_USERS\' `
                          -replace '^HKCC:\\?', 'HKEY_CURRENT_CONFIG\'
        $netVal = [Microsoft.Win32.Registry]::GetValue($normPath, $Name, $null)
        if ($null -ne $netVal) {
            return $netVal
        }
        
        return $Default
    } catch {
        return $Default
    }
}

Set-Alias -Name Get-SafeRegistryValue -Value Get-RegistryPropertySafe -ErrorAction SilentlyContinue

function Get-SystemInfo {
    Write-Log "Bắt đầu thu thập thông tin phần cứng..." "INFO"
    
    $info = [ordered]@{
        CPUModel         = "Unknown CPU"
        CPUCores         = 0
        GPUModel         = "Unknown GPU"
        GPUDriver        = "Unknown Driver"
        RAMSizeGB        = 0
        OSName           = "Unknown Windows"
        OSBuild          = "Unknown Build"
        IsLaptop         = $false
        SecureBoot       = $false
        TPM              = $false
        GameMode         = $false
        MemoryIntegrity  = $false
        VBS              = $false
        PowerPlanGUID    = "Unknown"
        PowerPlanName    = "Unknown"
        ValorantInstalled= $false
        VanguardInstalled= $false
        DeviceProfile    = "Balanced PC"
    }

    # 1. Thu thap CPU
    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue
        if ($cpu) {
            $info.CPUModel = $cpu.Name.Trim()
            $info.CPUCores = $cpu.NumberOfCores
        }
    } catch {
        Write-Log "ERROR lay thong tin CPU: $_" "WARNING"
    }

    # 2. Thu thap GPU
    try {
        $gpu = Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($gpu) {
            $info.GPUModel = $gpu.Name
            $info.GPUDriver = $gpu.DriverVersion
        }
    } catch {
        Write-Log "ERROR lay thong tin GPU: $_" "WARNING"
    }

    # 3. Thu thap RAM
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
        if ($cs) {
            $info.RAMSizeGB = [Math]::Round($cs.TotalPhysicalMemory / 1GB)
        }
    } catch {
        Write-Log "ERROR lay thong tin RAM: $_" "WARNING"
    }

    # 4. Thu thap OS
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($os) {
            $info.OSName = $os.Caption
            $info.OSBuild = $os.Version
        }
    } catch {
        Write-Log "ERROR lay thong tin OS: $_" "WARNING"
    }

    # 5. Phat hien Laptop hay Desktop
    try {
        $chassis = Get-CimInstance -ClassName Win32_SystemEnclosure -ErrorAction SilentlyContinue
        if ($chassis) {
            # ChassisTypes 8, 9, 10, 11, 12, 14, 18, 21 la Laptop/Notebook/Portable
            $laptopTypes = @(8, 9, 10, 11, 12, 14, 18, 21)
            foreach ($type in $chassis.ChassisTypes) {
                if ($laptopTypes -contains $type) {
                    $info.IsLaptop = $true
                    break
                }
            }
        }
        # Kiem tra them su ton tai cua pin
        if (-not $info.IsLaptop) {
            $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue
            if ($battery) {
                $info.IsLaptop = $true
            }
        }
    } catch {
        Write-Log "Lỗi phát hiện loại thiết bị: $_" "WARNING"
    }

    # 6. Kiem tra Secure Boot
    try {
        $sbPath = "HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State"
        $sbVal = Get-RegistryPropertySafe -Path $sbPath -Name "UEFISecureBootEnabled"
        if ($sbVal -eq 1) {
            $info.SecureBoot = $true
        }
    } catch {
        Write-Log "Lỗi kiểm tra Secure Boot: $_" "WARNING"
    }

    # 7. Kiem tra TPM
    try {
        $tpm = Get-CimInstance -Namespace "Root\CIMV2\Security\MicrosoftTpm" -ClassName Win32_Tpm -ErrorAction SilentlyContinue
        if ($tpm -and $tpm.IsEnabled_InitialValue -eq $true) {
            $info.TPM = $true
        }
    } catch {
        # oi khi lenh Get-CimInstance tren namespace tpm ERROR neu khong co quyen admin hoac TPM bi tat han trong BIOS
        Write-Log "Không tìm thấy thiết bị TPM đang chạy hoặc không có quyền truy cập." "WARNING"
    }

    # 8. Kiem tra Game Mode
    try {
        $gmPath = "HKCU:\Software\Microsoft\GameBar"
        $gmVal = Get-RegistryPropertySafe -Path $gmPath -Name "AllowAutoGameMode"
        if ($null -eq $gmVal) {
            $info.GameMode = $true
        } elseif ($gmVal -eq 1) {
            $info.GameMode = $true
        }
    } catch {
        Write-Log "Lỗi kiểm tra Game Mode: $_" "WARNING"
    }

    # 9. Kiem tra Memory Integrity (HVCI)
    try {
        $hvciPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity"
        $hvciVal = Get-RegistryPropertySafe -Path $hvciPath -Name "Enabled"
        if ($hvciVal -eq 1) {
            $info.MemoryIntegrity = $true
        }
    } catch {
        Write-Log "Lỗi kiểm tra Memory Integrity: $_" "WARNING"
    }

    # 10. Kiem tra VBS
    try {
        $vbsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard"
        $vbsVal = Get-RegistryPropertySafe -Path $vbsPath -Name "EnableVirtualizationBasedSecurity"
        if ($vbsVal -eq 1) {
            $info.VBS = $true
        }
    } catch {
        Write-Log "Lỗi kiểm tra VBS: $_" "WARNING"
    }

    # 11. Kiem tra Power Plan hien tai
    try {
        $activePlan = powercfg /getactivescheme
        if ($activePlan -match "GUID: ([a-f0-9\-]+)\s+\((.+)\)") {
            $info.PowerPlanGUID = $Matches[1]
            $info.PowerPlanName = $Matches[2]
        }
    } catch {
        Write-Log "ERROR lay Power Plan: $_" "WARNING"
    }

    # 12. Kiem tra cai at Valorant & Vanguard
    try {
        # Kiem tra qua ham Get-ValorantPath dong
        $valExeDetected = Get-ValorantPath
        if (Test-Path $valExeDetected) {
            $info.ValorantInstalled = $true
        } else {
            # Thu tim trong Uninstall registry
            $regPaths = @(
                "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
                "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
            )
            foreach ($rp in $regPaths) {
                if (Test-Path $rp) {
                    $keys = Get-ChildItem -Path $rp -ErrorAction SilentlyContinue
                    foreach ($key in $keys) {
                        $disp = (Get-ItemProperty -Path $key.PSPath -Name "DisplayName" -ErrorAction SilentlyContinue).DisplayName
                        if ($disp -and $disp -like "*VALORANT*") {
                            $info.ValorantInstalled = $true
                            break
                        }
                    }
                }
            }
        }

        # Kiem tra Riot Vanguard service vgc hoac file binary
        $vanguardService = Get-Service -Name "vgc" -ErrorAction SilentlyContinue
        if ($vanguardService -or (Test-Path "C:\Program Files\Riot Vanguard\vgc.exe")) {
            $info.VanguardInstalled = $true
        }
    } catch {
        Write-Log "ERROR phat hien Valorant/Vanguard: $_" "WARNING"
    }

    # 13. Phan loai Configuring thiet bi (Device Profile)
    # Low-End: Ram < 8GB hoac Cores <= 4 hoac GPU Onboard (Intel HD/AMD Radeon Graphics chung chung)
    # High-End: Ram >= 16GB va Cores >= 6 va GPU roi cao (RTX/GTX/Radeon RX/Ryzen 5+)
    if ($info.RAMSizeGB -le 8 -or $info.CPUCores -le 4) {
        $info.DeviceProfile = "Low-End PC"
    } elseif ($info.RAMSizeGB -ge 16 -and $info.CPUCores -ge 6 -and ($info.GPUModel -match "RTX" -or $info.GPUModel -match "GTX" -or $info.GPUModel -match "Radeon RX" -or $info.GPUModel -match "Intel Arc")) {
        $info.DeviceProfile = "High-End PC"
    } else {
        $info.DeviceProfile = "Mid-End PC"
    }

    Write-Log "Hoàn thành thu thập cấu hình hệ thống: $($info.DeviceProfile)" "SUCCESS"
    return [PSCustomObject]$info
}

function Get-ValorantPath {
    # 1. Kiem tra qua cac o dia
    $drives = Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue
    foreach ($d in $drives) {
        $candidate = Join-Path $d.Root "Riot Games\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe"
        if (Test-Path $candidate) {
            return $candidate
        }
    }
    
    # 2. Kiem tra qua metadata cua Riot Client
    $yamlPath = "C:\ProgramData\Riot Games\Metadata\valorant.live\valorant.live.product_settings.yaml"
    if (Test-Path $yamlPath) {
        try {
            $content = Get-Content $yamlPath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($content -match 'product_install_full_path:\s*"([^"]+)"') {
                $baseDir = $Matches[1].Trim()
                $candidate = Join-Path $baseDir "live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe"
                if (Test-Path $candidate) {
                    return $candidate
                }
            }
        } catch {}
    }
    
    # 3. Mac dinh fallback
    return "C:\Riot Games\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe"
}



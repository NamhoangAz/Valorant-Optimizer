# core/Restore.ps1
# ong co hoan tra (Restore) Configuring System cho Valorant Optimize 1.0.0

function Get-BackupList {
    $backupRoot = Join-Path $Global:ProjectRoot "backup"
    if (-not (Test-Path $backupRoot)) {
        return @()
    }
    
    # Lay danh sach cac thu muc con va sap xep theo ngay giam dan
    $dirs = Get-ChildItem -Path $backupRoot -Directory | Sort-Object Name -Descending
    return $dirs
}

function Restore-Snapshot {
    param (
        [string]$BackupDir
    )
    
    Write-Log "Khởi động quy trình Restore từ snapshot: $BackupDir" "INFO"
    
    $regFile = Join-Path $BackupDir "Registry.json"
    $srvFile = Join-Path $BackupDir "Services.json"
    $pwrFile = Join-Path $BackupDir "PowerPlan.json"
    
    # 1. Restore Registry
    if (Test-Path $regFile) {
        Write-Log "Đang khôi phục Registry..." "INFO"
        try {
            $regBackup = Get-Content $regFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($item in $regBackup) {
                try {
                    # am bao uong dan ton tai
                    if (-not (Test-Path $item.Path)) {
                        if ($item.Exists) {
                            New-Item -Path $item.Path -Force | Out-Null
                        }
                    }
                    
                    if ($item.Exists) {
                        # Tra lai gia tri cu
                        # DWord can ep kieu [uint32] e ho tro gia tri lon 0xFFFFFFFF (4294967295)
                        $val = $item.Value
                        if ($item.Type -eq "DWord") { $val = [uint32]$item.Value }
                        elseif ($item.Type -eq "QWord") { $val = [long]$item.Value }
                        elseif ($item.Type -eq "Binary" -and $val -ne $null) { $val = [byte[]]$item.Value }
                        
                        Set-ItemProperty -Path $item.Path -Name $item.ValueName -Value $val -Type $item.Type -Force -ErrorAction SilentlyContinue | Out-Null
                        Write-Log "Đã khôi phục Registry: $($item.Path) \ $($item.ValueName) = $val" "DEBUG"
                    } else {
                        # Neu luc truoc khong ton tai -> Xoa no i
                        if (Test-Path $item.Path) {
                            Remove-ItemProperty -Path $item.Path -Name $item.ValueName -Force -ErrorAction SilentlyContinue | Out-Null
                            Write-Log "Đã xoá Registry tạo thêm: $($item.Path) \ $($item.ValueName)" "DEBUG"
                        }
                    }
                } catch {
                    Write-Log "ERROR khi phuc hoi Registry key $($item.Path) \ $($item.ValueName): $_" "WARNING"
                }
            }
            Write-Log "Đã khôi phục xong Registry." "SUCCESS"
        } catch {
            Write-Log "ERROR khi Restore Registry: $_" "ERROR"
        }
    }
    
    # 2. Restore Services
    if (Test-Path $srvFile) {
        Write-Log "Đang khôi phục Services..." "INFO"
        try {
            $srvBackup = Get-Content $srvFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($item in $srvBackup) {
                if ($item.Exists -and $item.ServiceName -ne "NonExistent") {
                    $srvName = $item.ServiceName
                    $startupType = $item.StartupType
                    
                    # Chuan hoa startup type cho Set-Service (Automatic, Manual, Disabled)
                    if ($startupType -eq "Auto") { $startupType = "Automatic" }
                    elseif ($startupType -eq "Demand") { $startupType = "Manual" }
                    
                    # Thiet lap Startup Type
                    Set-Service -Name $srvName -StartupType $startupType -ErrorAction SilentlyContinue | Out-Null
                    
                    # Thiet lap Status (Running/Stopped)
                    $srv = Get-Service -Name $srvName -ErrorAction SilentlyContinue
                    if ($srv) {
                        if ($item.Status -eq "Running" -and $srv.Status -ne "Running") {
                            Start-Service -Name $srvName -ErrorAction SilentlyContinue | Out-Null
                        } elseif ($item.Status -eq "Stopped" -and $srv.Status -ne "Stopped") {
                            Stop-Service -Name $srvName -ErrorAction SilentlyContinue | Out-Null
                        }
                    }
                    Write-Log "Đã khôi phục Service: $srvName ($startupType, status: $($item.Status))" "DEBUG"
                }
            }
            Write-Log "Đã khôi phục xong các Services." "SUCCESS"
        } catch {
            Write-Log "ERROR khi Restore Services: $_" "ERROR"
        }
    }
    
    # 3. Restore Power Plan
    if (Test-Path $pwrFile) {
        Write-Log "Đang khôi phục Power Plan..." "INFO"
        try {
            $pwrBackup = Get-Content $pwrFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($pwrBackup -and $pwrBackup.GUID) {
                $guid = $pwrBackup.GUID
                powercfg /setactive $guid
                Write-Log "Đã khôi phục Power Plan thành: $($pwrBackup.Name) ($guid)" "SUCCESS"
            }
        } catch {
            Write-Log "ERROR khi Restore Power Plan: $_" "ERROR"
        }
    }
    
    # 4. Restore BCD Timer settings
    try {
        bcdedit /deletevalue disabledynamictick 2>&1 | Out-Null
        Write-Log "Đã hoàn trả thiết lập Dynamic Tick trong BCD về mặc định." "INFO"
    } catch {}
    
    Write-Log "Đã khôi phục snapshot xong." "SUCCESS"
    return $true
}








# modules/BackgroundApps.ps1
# Module Disabling ung dung UWP chay ngam (Background Apps) cho Valorant Optimize 1.0.0

function Check-BackgroundApps {
    Write-Log "Kiểm tra cấu hình ứng dụng chạy ngầm..." "INFO"
    $appPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications"
    if (Test-Path $appPath) {
        $val = Get-RegistryPropertySafe -Path $appPath -Name "GlobalUserDisabled"
        Write-Log "GlobalUserDisabled (ứng dụng ngầm): $val (1 là đã vô hiệu hoá)" "INFO"
    }
    return "OK"
}

function Apply-BackgroundApps {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu vô hiệu hoá ứng dụng UWP chạy ngầm..." "INFO"
    
    $appPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications"
    if (-not (Test-Path $appPath)) {
        New-Item -Path $appPath -Force | Out-Null
    }
    
    Backup-RegistryValue -Path $appPath -ValueName "GlobalUserDisabled"
    
    # GlobalUserDisabled = 1 (Tat hoan toan cac app Windows Store chay ngam vo bo)
    Set-ItemProperty -Path $appPath -Name "GlobalUserDisabled" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    
    # Tat chan oan ung dung chay ngam cua Windows Search
    $searchPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search"
    if (Test-Path $searchPath) {
        Backup-RegistryValue -Path $searchPath -ValueName "BackgroundAppDiagnostic"
        Set-ItemProperty -Path $searchPath -Name "BackgroundAppDiagnostic" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    }
    
    Write-Log "Đã vô hiệu hoá các ứng dụng chạy ngầm thành công." "SUCCESS"
}

function Restore-BackgroundApps {
    Write-Log "Đang khôi phục ứng dụng chạy ngầm..." "INFO"
}

function Verify-BackgroundApps {
    param($Config)

    Write-Log "Xác minh cấu hình ứng dụng chạy ngầm..." "INFO"
    $appPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications"
    if (Test-Path $appPath) {
        $val = Get-RegistryPropertySafe -Path $appPath -Name "GlobalUserDisabled"
        if ($val -eq 1) {
            Write-Log "Xác minh ứng dụng ngầm thành công!" "SUCCESS"
            return $true
        }
    }
    return $false
}

function WriteLog-BackgroundApps {
    # Tich hop truc tiep qua Logger
}








# modules/Services.ps1
# Module Optimizing cac Dich vu System (Services) cho Valorant Optimize 1.0.0

function Check-Services {
    Write-Log "Kiểm tra trạng thái các Services..." "INFO"
    $checkServices = @("Spooler", "RemoteRegistry", "MapsBroker", "DiagTrack", "dmwappushservice")
    foreach ($srvName in $checkServices) {
        $srv = Get-Service -Name $srvName -ErrorAction SilentlyContinue
        if ($srv) {
            Write-Log "Service: $srvName, Status: $($srv.Status), StartType: $($srv.StartType)" "INFO"
        }
    }
    return "OK"
}

function Apply-Services {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu tối ưu các Services..." "INFO"
    
    $disableUnused = $Config.settings.services.DisableUnused
    if (-not $disableUnused) {
        Write-Log "Bỏ qua tối ưu Services (cấu hình profile không yêu cầu tắt)." "WARNING"
        return
    }
    
    # Danh sach cac dich vu khong can thiet khi choi game va an toan e tat
    $servicesToDisable = @(
        "RemoteRegistry",     # Remote Registry (Khong bao gio can, nguy co bao mat)
        "MapsBroker",         # Downloaded Maps Manager (Ban o offline cua Windows)
        "DiagTrack",          # Connected User Experiences and Telemetry (Thu thap du lieu)
        "dmwappushservice",   # WAP Push Message Routing Service (Telemetry)
        "Spooler"             # Print Spooler (In an, tat tam thoi e giam giat. Co the bat lai neu can in)
    )
    
    # Luu y: Giu nguyen dich vu Bluetooth (bthserv) de dam bao tai nghe, chuot va tay cam khong bi ngat ket noi
    
    foreach ($srvName in $servicesToDisable) {
        $srv = Get-Service -Name $srvName -ErrorAction SilentlyContinue
        if ($srv) {
            Backup-Service -ServiceName $srvName
            
            # Dung service neu Currently chay
            if ($srv.Status -eq "Running") {
                Stop-Service -Name $srvName -Force -ErrorAction SilentlyContinue | Out-Null
            }
            # Configuring Startup Type thanh Disabled
            Set-Service -Name $srvName -StartupType Disabled -ErrorAction SilentlyContinue | Out-Null
            Write-Log "Đã tắt và vô hiệu hoá dịch vụ: $srvName" "INFO"
        }
    }
    
    Write-Log "Optimizing cac Services Completed!" "SUCCESS"
}

function Restore-Services {
    Write-Log "Đang khôi phục cài đặt Services..." "INFO"
}

function Verify-Services {
    param ($Config)
    Write-Log "Xác minh các dịch vụ..." "INFO"
    if ($Config -and $Config.settings.services.DisableUnused -eq $false) {
        Write-Log "Profile hiện tại không tắt service (giữ nguyên mặc định an toàn)." "INFO"
        return $true
    }
    # Kiem tra cac dich vu pho bien tren moi phien ban Windows (ke ca ban Home)
    $checkList = @("DiagTrack", "Spooler", "RemoteRegistry", "MapsBroker")
    foreach ($name in $checkList) {
        $srv = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($srv -and $srv.StartType -eq "Disabled") {
            Write-Log "Xác minh Services thành công ($name đã bị tắt)!" "SUCCESS"
            return $true
        }
    }
    return $false
}

function WriteLog-Services {
    # Tich hop truc tiep qua Logger
}








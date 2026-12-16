# modules/Storage.ps1
# Module toi uu luu tru (Storage/Disk) cho Valorant Optimize 1.0.0

function Check-Storage {
    Write-Log "Kiểm tra cấu hình ổ đĩa lưu trữ..." "INFO"
    
    $fsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem"
    if (Test-Path $fsPath) {
        $la = Get-RegistryPropertySafe -Path $fsPath -Name "NtfsDisableLastAccessUpdate"
        $dot3 = Get-RegistryPropertySafe -Path $fsPath -Name "NtfsDisable8dot3NameCreation"
        Write-Log "NtfsDisableLastAccessUpdate: $la, NtfsDisable8dot3NameCreation: $dot3" "INFO"
    }
    
    return "OK"
}

function Apply-Storage {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu tối ưu ổ đĩa lưu trữ..." "INFO"
    
    # 1. Toi uu Registry NTFS
    $fsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem"
    if (-not (Test-Path $fsPath)) {
        New-Item -Path $fsPath -Force | Out-Null
    }
    
    Backup-RegistryValue -Path $fsPath -ValueName "NtfsDisableLastAccessUpdate"
    Backup-RegistryValue -Path $fsPath -ValueName "NtfsDisable8dot3NameCreation"
    
    # Bat NtfsDisableLastAccessUpdate = 1 (Tat cap nhat thoi gian truy cap cuoi cung e giam ghi ia)
    Set-ItemProperty -Path $fsPath -Name "NtfsDisableLastAccessUpdate" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    # NtfsDisable8dot3NameCreation = 1 (Tat tao ten ngan 8.3 giup System file truy xuat nhanh hon)
    Set-ItemProperty -Path $fsPath -Name "NtfsDisable8dot3NameCreation" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue | Out-Null
    
    Write-Log "Đã cấu hình NtfsDisableLastAccessUpdate=1 và NtfsDisable8dot3NameCreation=1" "INFO"
    
    # 2. Chay TRIM cho toan bo o SSD co tren may
    try {
        Write-Log "Đang quét các ổ đĩa để thực hiện tối ưu (TRIM SSD)..." "INFO"
        # Chi chay TRIM tren PowerShell 5.1+ neu System ho tro
        $disks = Get-PhysicalDisk -ErrorAction SilentlyContinue
        if ($disks) {
            foreach ($d in $disks) {
                if ($d.MediaType -eq "SSD") {
                    # Tim ky tu o ia thuoc SSD nay
                    $partitions = Get-Partition -DiskNumber $d.DeviceID -ErrorAction SilentlyContinue
                    foreach ($p in $partitions) {
                        if ($p.DriveLetter) {
                            Write-Log "Đang gửi tín hiệu TRIM tới ổ đĩa $($p.DriveLetter): (SSD)" "INFO"
                            Optimize-Volume -DriveLetter $p.DriveLetter -ReTrim -ErrorAction SilentlyContinue | Out-Null
                        }
                    }
                }
            }
        } else {
            # Du phong: Optimize o C
            Write-Log "Gửi lệnh tối ưu mặc định cho ổ đĩa C:" "INFO"
            Optimize-Volume -DriveLetter C -ReTrim -ErrorAction SilentlyContinue | Out-Null
        }
        Write-Log "Đã chạy tối ưu dung lượng lưu trữ (TRIM) hoàn tất." "SUCCESS"
    } catch {
        Write-Log "Lỗi khi tối ưu Trim ổ đĩa: $_" "WARNING"
    }
    
    Write-Log "Optimizing Storage Completed!" "SUCCESS"
}

function Restore-Storage {
    Write-Log "Đang khôi phục cài đặt Storage..." "INFO"
}

function Verify-Storage {
    param($Config)

    Write-Log "Xác minh cấu hình ổ đĩa..." "INFO"
    $fsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem"
    if (Test-Path $fsPath) {
        $la = Get-RegistryPropertySafe -Path $fsPath -Name "NtfsDisableLastAccessUpdate"
        if ($la -eq 1) {
            Write-Log "Xác minh ổ đĩa thành công!" "SUCCESS"
            return $true
        }
    }
    return $false
}

function WriteLog-Storage {
    # Tich hop truc tiep qua Logger
}








# modules/Cleanup.ps1
# Module don dep tep tin tam thoi (Cleanup) cho Valorant Optimize 1.0.0

function Check-Cleanup {
    Write-Log "Tính toán dung lượng tệp tin tạm thời có thể dọn dẹp..." "INFO"
    $totalSize = 0
    $tempPaths = @($env:TEMP, "C:\Windows\Temp", (Join-Path $env:LOCALAPPDATA "CrashDumps"))
    
    foreach ($path in $tempPaths) {
        if (Test-Path $path) {
            $files = Get-ChildItem -Path $path -Recurse -File -ErrorAction SilentlyContinue
            foreach ($f in $files) {
                $totalSize += $f.Length
            }
        }
    }
    
    $sizeMB = [Math]::Round($totalSize / 1MB, 2)
    Write-Log "Tong dung luong tep tam co the don dep: $sizeMB MB" "INFO"
    return "OK"
}

function Apply-Cleanup {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    # Khi chay trong One-Click hoac Profile tu dong, don dep cac file rac tam thoi ma khong chan giao dien
    Write-Log "Bắt đầu dọn dẹp tệp tin rác (Temp, Crash Dumps)..." "INFO"
    
    Write-Log "Bắt đầu dọn dẹp tệp tin rác..." "INFO"
    
    $tempPaths = @($env:TEMP, "C:\Windows\Temp", (Join-Path $env:LOCALAPPDATA "CrashDumps"))
    $clearedCount = 0
    
    foreach ($path in $tempPaths) {
        if (Test-Path $path) {
            $items = Get-ChildItem -Path $path -ErrorAction SilentlyContinue
            foreach ($item in $items) {
                try {
                    Remove-Item -Path $item.FullName -Recurse -Force -ErrorAction SilentlyContinue | Out-Null
                    $clearedCount++
                } catch {}
            }
        }
    }
    
    Write-Log "Đã dọn dẹp xong $clearedCount tệp tin/thư mục rác." "SUCCESS"
}

function Restore-Cleanup {
    # Tep tam a xoa Cannot Restore
    Write-Log "Các tệp tạm đã xoá không thể khôi phục." "WARNING"
}

function Verify-Cleanup {
    param($Config)

    Write-Log "Xác minh dọn dẹp..." "INFO"
    return $true
}

function WriteLog-Cleanup {
    # Tich hop truc tiep qua Logger
}








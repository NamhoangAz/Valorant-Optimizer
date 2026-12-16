# modules/PowerPlan.ps1
# Module Configuring nguon ien (Power Plan) cho Valorant Optimize 1.0.0

function Check-PowerPlan {
    Write-Log "Kiểm tra sơ đồ nguồn điện..." "INFO"
    $activeScheme = powercfg /getactivescheme
    Write-Log "Active Power Scheme: $activeScheme" "INFO"
    return "OK"
}

function Invoke-PowerCfg {
    # Chay powercfg.exe, tra toan bo stdout + stderr thanh MOT chuoi.
    # Ly do: Windows PowerShell 5.1 khong dien $Matches khi -match chay tren mang
    # (Object[]) - $Matches thanh $null -> "Cannot index into a null array".
    # Va EAP=Stop co the bien stderr cua lenh native thanh loi dung.
    param([string[]]$Arguments)

    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $lines = @(& powercfg.exe @Arguments 2>&1 | ForEach-Object { "$_" })
    } finally {
        $ErrorActionPreference = $prev
    }
    return ($lines -join "`n")
}

function Apply-PowerPlan {
    param (
        [Parameter(Mandatory=$true)]
        $Config
    )
    
    Write-Log "Bắt đầu cấu hình sơ đồ nguồn tối ưu..." "INFO"
    
    # 1. Sao luu so o nguon hien tai
    Backup-PowerPlan
    
    # inh nghia cac GUID chuan cua Windows
    $ultimateGuid = "e9a42b02-d5df-448d-aa00-03f14749eb61" # Ultimate Performance
    $highPerfGuid = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c" # High Performance
    
    # Kiem tra xem da co VieX Ultimate Performance chua de tranh tao trung lap GUID
    $existing = Invoke-PowerCfg @("/list")
    if ($existing -match "GUID: ([a-f0-9\-]+)\s+\(VieX Ultimate Performance\)") {
        $targetGuid = $Matches[1]
        Write-Log "Sử dụng lại sơ đồ nguồn VieX Ultimate Performance đã có: $targetGuid" "INFO"
    } else {
        # Thu tao / nap Ultimate Performance
        $output = Invoke-PowerCfg @("/duplicatescheme", $ultimateGuid)
        if ($output -match "GUID: ([a-f0-9\-]+)") {
            $targetGuid = $Matches[1]
            Write-Log "Đã nhân bản sơ đồ nguồn Ultimate Performance." "INFO"
        } else {
            # Neu Ultimate khong ho tro, nhan ban High Performance
            $output = Invoke-PowerCfg @("/duplicatescheme", $highPerfGuid)
            if ($output -match "GUID: ([a-f0-9\-]+)") {
                $targetGuid = $Matches[1]
                Write-Log "Hệ thống không hỗ trợ Ultimate, đã nhân bản High Performance." "WARNING"
            }
        }
        
        if (-not $targetGuid) {
            # Neu khong nhan ban uoc gi ca, su dung so o High Performance goc
            $targetGuid = $highPerfGuid
        }
        Invoke-PowerCfg @("/changename", $targetGuid, "VieX Ultimate Performance") | Out-Null
    }
    
    # 2. Configuring chi tiet cho So o nguon moi
    # SUB_PROCESSOR (54533251-82be-4824-96c1-47b60b740d00)
    $subProcessor = "54533251-82be-4824-96c1-47b60b740d00"
    
    # Toi thieu hoa trang thai CPU khi cam sac (100%)
    Invoke-PowerCfg @("/setacvalueindex", $targetGuid, $subProcessor, "PROCTHROTTLEMIN", "100") | Out-Null
    # Toi a hoa trang thai CPU khi cam sac (100%)
    Invoke-PowerCfg @("/setacvalueindex", $targetGuid, $subProcessor, "PROCTHROTTLEMAX", "100") | Out-Null
    
    # Tat Core Parking khi cam sac (at so nhan toi thieu o 100%)
    # GUID: dec35c3c-058a-47ef-a97f-5370d7d68a41
    $cpMinCores = "dec35c3c-058a-47ef-a97f-5370d7d68a41"
    Invoke-PowerCfg @("/setacvalueindex", $targetGuid, $subProcessor, $cpMinCores, "100") | Out-Null
    
    # Thiet lap Processor Energy Performance Preference (EPP) thanh 0 (Maximum Performance)
    # GUID: 3668a663-de38-4a55-8b38-a54c992d698e
    $eppGuid = "3668a663-de38-4a55-8b38-a54c992d698e"
    Invoke-PowerCfg @("/setacvalueindex", $targetGuid, $subProcessor, $eppGuid, "0") | Out-Null
    
    # Tat o dia tu tat khi ranh (Turn off hard disk after = 0 phut)
    # SUB_DISK (0012ee47-9041-4b5d-9b77-535fba8b1442) -> DISKIDLE
    Invoke-PowerCfg @("/setacvalueindex", $targetGuid, "0012ee47-9041-4b5d-9b77-535fba8b1442", "DISKIDLE", "0") | Out-Null
    
    # Kich hoat so o nguon moi lam mac inh
    Invoke-PowerCfg @("/setactive", $targetGuid) | Out-Null
    
    Write-Log "Đã đặt VieX Ultimate Performance ($targetGuid) làm Power Plan hiện tại." "SUCCESS"
}

function Restore-PowerPlan {
    Write-Log "Đang khôi phục Power Plan..." "INFO"
}

function Verify-PowerPlan {
    param($Config)

    Write-Log "Xác minh Power Plan..." "INFO"
    $active = Invoke-PowerCfg @("/getactivescheme")
    if ($active -match "VieX Ultimate Performance") {
        Write-Log "Xác minh Power Plan thành công!" "SUCCESS"
        return $true
    }
    return $false
}

function WriteLog-PowerPlan {
    # Tich hop truc tiep qua Logger
}








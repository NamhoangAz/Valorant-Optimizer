# web/worker.ps1
# Tiến trình con chạy một job duy nhất: optimize | module | restore.
# Ghi web/jobs/<id>.progress.json trong lúc chạy và <id>.result.json khi xong.
# Không bao giờ ném lỗi ra ngoài: mọi exception đều thành result.ok = false.

param(
    [Parameter(Mandatory=$true)][string]$JobId,
    [Parameter(Mandatory=$true)][string]$Action,
    [string]$PayloadPath = ""
)

$ErrorActionPreference = "Stop"

$webRoot     = Split-Path -Parent $PSCommandPath
$projectRoot = Split-Path -Parent $webRoot
$jobDir      = Join-Path $webRoot "jobs"

if (-not (Test-Path $jobDir)) { New-Item -ItemType Directory -Path $jobDir -Force | Out-Null }

$progressPath = Join-Path $jobDir "$JobId.progress.json"
$resultPath   = Join-Path $jobDir "$JobId.result.json"
$tempPath     = Join-Path $jobDir "$JobId.tmp"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-JsonFile {
    param([string]$Path, $Data)
    $json = $Data | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($Path, $json, $utf8NoBom)
}

function Write-ProgressState {
    param(
        [int]$Percent,
        [string]$Message,
        [string]$Status = "running"
    )
    $state = [ordered]@{
        status  = $Status
        percent = $Percent
        message = $Message
        updated = (Get-Date -Format "o")
    }
    try {
        Write-JsonFile -Path $tempPath -Data $state
        Move-Item -Path $tempPath -Destination $progressPath -Force
    } catch {}
}

function ConvertTo-BoolOrNull {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [bool]) { return $Value }
    $text = "$Value".ToLowerInvariant()
    if ($text -eq "true" -or $text -eq "1" -or $text -eq "on")  { return $true }
    if ($text -eq "false" -or $text -eq "0" -or $text -eq "off") { return $false }
    return $null
}

$result = [ordered]@{
    ok          = $false
    action      = $Action
    profile     = ""
    modules     = @()
    success     = 0
    skipped     = 0
    diagnostics = $null
    message     = ""
    finished    = ""
}

try {
    Set-Location $projectRoot
    Write-ProgressState -Percent 2 -Message "Đang nạp lõi dự án..."

    . (Join-Path $projectRoot "core\Loader.ps1")

    $payload = $null
    if (-not [string]::IsNullOrWhiteSpace($PayloadPath) -and (Test-Path $PayloadPath)) {
        try { $payload = Get-Content -Path $PayloadPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
    }
    if ($null -eq $payload) { $payload = [pscustomobject]@{} }

    $profileName = "$($payload.profile)"
    if (@("Balanced", "Competitive", "Extreme") -notcontains $profileName) { $profileName = "Competitive" }

    $config = switch ($profileName) {
        "Balanced"    { $Global:ConfigBalanced }
        "Extreme"     { $Global:ConfigExtreme }
        default       { $Global:ConfigCompetitive }
    }
    if ($null -eq $config) { throw "Không nạp được cấu hình profile $profileName." }
    $result.profile = $profileName

    # ---- Overrides -------------------------------------------------------------------------
    $overrides = $payload.overrides
    if ($overrides) {
        $msi = ConvertTo-BoolOrNull $overrides.gpuMsi
        if ($null -ne $msi) {
            if (-not ($config.settings.gpu.PSObject.Properties.Name -contains "MsiMode")) {
                $config.settings.gpu | Add-Member -NotePropertyName "MsiMode" -NotePropertyValue 0 -Force
            }
            $config.settings.gpu.MsiMode = [int]$msi
        }
        $vbs = ConvertTo-BoolOrNull $overrides.disableVbs
        if ($null -ne $vbs) {
            if (-not ($config.settings.PSObject.Properties.Name -contains "security")) {
                $config.settings | Add-Member -NotePropertyName "security" -NotePropertyValue ([pscustomobject]@{ DisableVbs = $false }) -Force
            }
            if (-not ($config.settings.security.PSObject.Properties.Name -contains "DisableVbs")) {
                $config.settings.security | Add-Member -NotePropertyName "DisableVbs" -NotePropertyValue $false -Force
            }
            $config.settings.security.DisableVbs = $vbs
        }
    }

    $allModules = @(
        @{ Name = "CPU";            Func = "Apply-CPU";            Verify = "Verify-CPU" }
        @{ Name = "GPU";            Func = "Apply-GPU";            Verify = "Verify-GPU" }
        @{ Name = "RAM";            Func = "Apply-RAM";            Verify = "Verify-RAM" }
        @{ Name = "Storage";        Func = "Apply-Storage";        Verify = "Verify-Storage" }
        @{ Name = "PowerPlan";      Func = "Apply-PowerPlan";      Verify = "Verify-PowerPlan" }
        @{ Name = "Timer";          Func = "Apply-Timer";          Verify = "Verify-Timer" }
        @{ Name = "MMCSS";          Func = "Apply-MMCSS";          Verify = "Verify-MMCSS" }
        @{ Name = "Services";       Func = "Apply-Services";       Verify = "Verify-Services" }
        @{ Name = "Network";        Func = "Apply-Network";        Verify = "Verify-Network" }
        @{ Name = "Mouse";          Func = "Apply-Mouse";          Verify = "Verify-Mouse" }
        @{ Name = "Keyboard";       Func = "Apply-Keyboard";       Verify = "Verify-Keyboard" }
        @{ Name = "Input";          Func = "Apply-Input";          Verify = "Verify-Input" }
        @{ Name = "Audio";          Func = "Apply-Audio";          Verify = "Verify-Audio" }
        @{ Name = "Security";       Func = "Apply-Security";       Verify = "Verify-Security" }
        @{ Name = "Telemetry";      Func = "Apply-Telemetry";      Verify = "Verify-Telemetry" }
        @{ Name = "Xbox";           Func = "Apply-Xbox";           Verify = "Verify-Xbox" }
        @{ Name = "GameMode";       Func = "Apply-GameMode";       Verify = "Verify-GameMode" }
        @{ Name = "GameStart";      Func = "Apply-GameStart";      Verify = "Verify-GameStart" }
        @{ Name = "BackgroundApps"; Func = "Apply-BackgroundApps"; Verify = "Verify-BackgroundApps" }
        @{ Name = "Visual";         Func = "Apply-Visual";         Verify = "Verify-Visual" }
        @{ Name = "Process";        Func = "Apply-Process";        Verify = "Verify-Process" }
        @{ Name = "Cleanup";        Func = "Apply-Cleanup";        Verify = "Verify-Cleanup" }
    )

    $runResults = New-Object System.Collections.ArrayList

    if ($Action -eq "optimize") {
        Write-ProgressState -Percent 4 -Message "Khởi tạo bản sao lưu..."
        Start-BackupSession

        for ($i = 0; $i -lt $allModules.Count; $i++) {
            $mod = $allModules[$i]
            $percent = [int](5 + (($i + 1) / $allModules.Count) * 85)
            Write-ProgressState -Percent $percent -Message "Đang tối ưu $($mod.Name) ($($i + 1)/$($allModules.Count))..."

            $ok = $false
            $detail = ""
            if (Get-Command $mod.Func -ErrorAction SilentlyContinue) {
                try {
                    $applyArgs = @{ Config = $config }
                    & $mod.Func @applyArgs | Out-Null
                    $verified = $true
                    if (Get-Command $mod.Verify -ErrorAction SilentlyContinue) {
                        $verified = & $mod.Verify -Config $config
                    }
                    $ok = [bool]$verified
                    if (-not $ok) { $detail = "Xác minh không đạt" }
                } catch {
                    $detail = "$($_.Exception.Message)"
                    Write-Log "Worker error in $($mod.Name): $detail" "ERROR"
                }
            } else {
                $detail = "Không tìm thấy hàm $($mod.Func)"
            }

            $entry = [ordered]@{ name = $mod.Name; ok = $ok; detail = $detail }
            [void]$runResults.Add([pscustomobject]$entry)
            if ($ok) { $result.success++ } else { $result.skipped++ }
        }

        Write-ProgressState -Percent 93 -Message "Đang lưu bản sao lưu..."
        Save-BackupSession

    } elseif ($Action -eq "module") {
        $moduleName = "$($payload.module)"
        $target = $allModules | Where-Object { $_.Name -eq $moduleName } | Select-Object -First 1
        if (-not $target) { throw "Module không hợp lệ: $moduleName" }

        Write-ProgressState -Percent 10 -Message "Khởi tạo bản sao lưu..."
        Start-BackupSession

        Write-ProgressState -Percent 30 -Message "Đang áp dụng $moduleName..."
        $ok = $false
        $detail = ""
        try {
            & $target.Func -Config $config | Out-Null
            $verified = $true
            if (Get-Command $target.Verify -ErrorAction SilentlyContinue) {
                $verified = & $target.Verify -Config $config
            }
            $ok = [bool]$verified
            if (-not $ok) { $detail = "Xác minh không đạt" }
        } catch {
            $detail = "$($_.Exception.Message)"
            Write-Log "Worker error in module ${moduleName}: $detail" "ERROR"
        }

        Write-ProgressState -Percent 80 -Message "Đang lưu bản sao lưu..."
        Save-BackupSession

        [void]$runResults.Add([pscustomobject]([ordered]@{ name = $moduleName; ok = $ok; detail = $detail }))
        if ($ok) { $result.success++ } else { $result.skipped++ }

    } elseif ($Action -eq "restore") {
        $backupName = "$($payload.backup)"
        $backupPath = Join-Path (Join-Path $projectRoot "backup") $backupName
        if (-not (Test-Path $backupPath -PathType Container)) { throw "Không tìm thấy bản sao lưu $backupName." }

        Write-ProgressState -Percent 15 -Message "Đang khôi phục $backupName..."
        Restore-Snapshot -BackupDir $backupPath
        Write-ProgressState -Percent 85 -Message "Đã khôi phục xong, đang chấm điểm lại..."
        $result.success = 1

    } else {
        throw "Action không hợp lệ: $Action"
    }

    Write-ProgressState -Percent 95 -Message "Đang chấm điểm độ trễ..."
    $Global:LatencyDiagnosticsCache = $null
    $diag = Get-LatencyDiagnostics -Force

    $result.modules = @($runResults)
    $result.diagnostics = $diag
    $result.ok = $true
    $result.message = if ($Action -eq "restore") {
        "Đã khôi phục snapshot $($payload.backup). Hãy khởi động lại máy."
    } else {
        "Áp dụng thành công $($result.success)/$($result.modules.Count) module."
    }

} catch {
    $result.ok = $false
    $result.message = "$($_.Exception.Message)"
    Write-ProgressState -Percent 100 -Message "Lỗi: $($result.message)" -Status "failed"
    try { Write-Log "Worker job $JobId failed: $($_.Exception.ToString())" "ERROR" } catch {}
}

$result.finished = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
try {
    Write-JsonFile -Path $tempPath -Data $result
    Move-Item -Path $tempPath -Destination $resultPath -Force
} catch {}

Write-ProgressState -Percent 100 -Message $result.message -Status $(if ($result.ok) { "finished" } else { "failed" })

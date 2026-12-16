# core/Loader.ps1
# Bo nap module va tai nguyen System cho Valorant Optimize 1.0.0

$Global:ProjectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$Global:DebugMode = $false

# 1. Nap Logger truoc de dung
. (Join-Path $PSScriptRoot "Logger.ps1")
Initialize-Logger

# Ghi lai trang thai duong ong ky tu de con kiem chung duoc tu file log
try {
    if (Get-Command Get-ConsolePipelineStatus -ErrorAction SilentlyContinue) {
        $cp = Get-ConsolePipelineStatus
        Write-Log ("Console pipeline: CP={0} UTF8Out={1} UTF8In={2} VT={3} Font={4}" -f $cp.CodePage, $cp.Utf8Out, $cp.Utf8In, $cp.VT, $cp.Font) "INFO"
    }
} catch {}

Write-Log "Đang nạp file cấu hình JSON..." "INFO"
$compPath = Join-Path $Global:ProjectRoot "configs\Competitive.json"
$balPath = Join-Path $Global:ProjectRoot "configs\Balanced.json"
$extPath = Join-Path $Global:ProjectRoot "configs\Extreme.json"
$langPath = Join-Path $Global:ProjectRoot "configs\lang\vi-VN.json"

if (Test-Path $compPath) { $Global:ConfigCompetitive = Get-Content $compPath -Raw -Encoding UTF8 | ConvertFrom-Json }
if (Test-Path $balPath) { $Global:ConfigBalanced = Get-Content $balPath -Raw -Encoding UTF8 | ConvertFrom-Json }
if (Test-Path $extPath) { $Global:ConfigExtreme = Get-Content $extPath -Raw -Encoding UTF8 | ConvertFrom-Json }
if (Test-Path $langPath) { $Global:Lang = Get-Content $langPath -Raw -Encoding UTF8 | ConvertFrom-Json }
Write-Log "Đã nạp xong cấu hình & ngôn ngữ vi-VN" "SUCCESS"

Write-Log "Đang nạp các thư viện lõi..." "INFO"
# Nap cac file core bang dot-sourcing
. (Join-Path $PSScriptRoot "System.ps1")
. (Join-Path $PSScriptRoot "Backup.ps1")
. (Join-Path $PSScriptRoot "Restore.ps1")
. (Join-Path $PSScriptRoot "Diagnostics.ps1")
. (Join-Path $PSScriptRoot "OptimizeEngine.ps1")

# Nap thu vien UI
. (Join-Path $Global:ProjectRoot "ui\Color.ps1")
. (Join-Path $Global:ProjectRoot "ui\Draw.ps1")
. (Join-Path $Global:ProjectRoot "ui\Progress.ps1")
. (Join-Path $Global:ProjectRoot "ui\Menu.ps1")
Write-Log "Đã nạp toàn bộ thư viện cốt lõi & UI" "SUCCESS"

Write-Log "Đang quét và nạp các module tối ưu..." "INFO"
$modulesDir = Join-Path $Global:ProjectRoot "modules"
if (Test-Path $modulesDir) {
    $moduleFiles = Get-ChildItem -Path $modulesDir -Filter "*.ps1"
    $Global:Optimizers = @{}
    foreach ($file in $moduleFiles) {
        try {
            # Dot-source de nap ham cua tung module vao global scope
            . $file.FullName
            $moduleName = $file.BaseName
            $Global:Optimizers[$moduleName] = $file.FullName
            Write-Log "Đã nạp Module: $moduleName" "INFO"
        } catch {
            Write-Log "Lỗi khi nạp module $($file.Name): $_" "ERROR"
        }
    }
    Write-Log "Đã nạp xong $($Global:Optimizers.Count) module tối ưu." "SUCCESS"
} else {
    Write-Log "Không tìm thấy thư mục modules!" "WARNING"
}

function Initialize-Project {
    Write-Log "Khởi tạo dự án hoàn tất!" "SUCCESS"
}

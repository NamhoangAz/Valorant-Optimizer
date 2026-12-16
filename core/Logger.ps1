# core/Logger.ps1
# System ghi log cho Valorant Optimize 1.0.0
# File log luon la UTF-8 co BOM: Add-Content mac inh cua PS 5.1 la ANSI, se lam hong
# moi thong diep tieng Viet trong trang Log cua giao dien.

$Global:LogFilePath = Join-Path $PSScriptRoot "..\logs\ValorantOptimize.log"

function Initialize-Logger {
    $logDir = Split-Path $Global:LogFilePath -Parent
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    # Tao file log moi neu chua ton tai
    if (-not (Test-Path $Global:LogFilePath)) {
        New-Item -ItemType File -Path $Global:LogFilePath -Force | Out-Null
    } else {
        Convert-LogFileToUtf8
    }
}

# Mot lan duy nhat: log cu sinh ra bang code page ANSI duoc doc lai dung theo ANSI roi ghi
# lai thanh UTF-8 (co BOM). Khong lam buoc nay thi file se tron hai bang ma va ky tu se hong.
function Convert-LogFileToUtf8 {
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Global:LogFilePath)
        if ($bytes.Length -eq 0) { return }
        $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        if ($hasBom) { return }

        $legacy = [System.IO.File]::ReadAllText($Global:LogFilePath, [System.Text.Encoding]::Default)
        $utf8Bom = New-Object System.Text.UTF8Encoding($true)
        [System.IO.File]::WriteAllText($Global:LogFilePath, $legacy, $utf8Bom)
    } catch {}
}

function Write-Log {
    param (
        [Parameter(Position=0, Mandatory=$false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Message = "",
        [Parameter(Position=1, Mandatory=$false)]
        [ValidateSet("INFO", "SUCCESS", "WARNING", "ERROR", "DEBUG")]
        [string]$Level = "INFO"
    )

    if ($null -eq $Message) { $Message = "" }

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logLine = "[$timestamp] [$Level] $Message"

    # Ghi log ra file — UTF8 de giu nguyen dau tieng Viet
    try {
        Add-Content -Path $Global:LogFilePath -Value $logLine -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch {}

    # Neu dang o Mode Debug hoac la ERROR/WARNING quan trong, co the in ra console tuy y.
    # Tuy nhien viec ve giao dien se do UI dieu phoi de khong lam hong layout.
}

# Export ham de su dung o ngoai

# ui/Color.ps1
# inh nghia bang mau ANSI cho Valorant Optimize 1.0.0

$esc = [char]27
$Global:Colors = @{
    Reset        = "$esc[0m"
    Bold         = "$esc[1m"
    Dim          = "$esc[2m"
    Underline    = "$esc[4m"
    
    # Foreground colors
    Black        = "$esc[30m"
    Red          = "$esc[31m"
    Green        = "$esc[32m"
    Yellow       = "$esc[33m"
    Blue         = "$esc[34m"
    Magenta      = "$esc[35m"
    Cyan         = "$esc[36m"
    White        = "$esc[37m"
    
    # Bright foreground colors
    Gray         = "$esc[90m"
    BrightRed    = "$esc[91m"
    BrightGreen  = "$esc[92m"
    BrightYellow = "$esc[93m"
    BrightBlue   = "$esc[94m"
    BrightMagenta= "$esc[95m"
    BrightCyan   = "$esc[96m"
    BrightWhite  = "$esc[97m"
    
    # Background colors
    BGBlack      = "$esc[40m"
    BGRed        = "$esc[41m"
    BGGreen      = "$esc[42m"
    BGYellow     = "$esc[43m"
    BGBlue       = "$esc[44m"
    BGMagenta    = "$esc[45m"
    BGCyan       = "$esc[46m"
    BGWhite      = "$esc[47m"
    BGGray       = "$esc[100m"
}

# Ham ghi van ban mau ra man hinh
function Write-Ansi {
    param (
        [Parameter(Position=0, Mandatory=$false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Text = "",
        [Parameter(Mandatory=$false)]
        [string]$Color = "White",
        [Parameter(Mandatory=$false)]
        [string]$BGColor = "",
        [Parameter(Mandatory=$false)]
        [switch]$NoNewLine,
        [Parameter(Mandatory=$false)]
        [switch]$Bold,
        [Parameter(Mandatory=$false)]
        [switch]$Underline
    )
    
    if ([string]::IsNullOrEmpty($Text)) {
        if (-not $NoNewLine) {
            Write-Host ""
        }
        return
    }
    
    # VT guard: nếu console chưa bật ENABLE_VIRTUAL_TERMINAL_PROCESSING thì mã màu ANSI sẽ
    # in ra nguyên xi dưới dạng "?[96m". Rơi về ConsoleColor gốc của Windows, không lộ mã.
    if (-not (Test-AnsiSupport)) {
        $fallback = Get-ConsoleColorName $Color
        if ($NoNewLine) {
            Write-Host $Text -NoNewline -ForegroundColor $fallback
        } else {
            Write-Host $Text -ForegroundColor $fallback
        }
        return
    }

    $colorCode = ""
    if ($Bold) { $colorCode += $Global:Colors['Bold'] }
    if ($Underline) { $colorCode += $Global:Colors['Underline'] }
    if ($Global:Colors -and $Global:Colors.ContainsKey($Color)) {
        $colorCode += $Global:Colors[$Color]
    }
    if ($BGColor -and $Global:Colors -and $Global:Colors.ContainsKey($BGColor)) {
        $colorCode += $Global:Colors[$BGColor]
    }
    
    $resetCode = if ($Global:Colors -and $Global:Colors.ContainsKey('Reset')) { $Global:Colors['Reset'] } else { "" }
    $outputText = "${colorCode}${Text}${resetCode}"
    
    if ($NoNewLine) {
        Write-Host $outputText -NoNewline
    } else {
        Write-Host $outputText
    }
}

# ANSI có được console hiểu hay không — do core\Encoding.ps1 quyết định lúc khởi động
function Test-AnsiSupport {
    try {
        if ($Global:ConsolePipeline -and $Global:ConsolePipeline.ContainsKey('Vt')) {
            return [bool]$Global:ConsolePipeline.Vt
        }
    } catch {}
    return $true
}

# Ánh xạ tên màu ANSI sang ConsoleColor để bản dự phòng vẫn có màu
function Get-ConsoleColorName {
    param ([string]$Color = 'White')
    $map = @{
        Black='Black'; Gray='Gray'; White='White'; Red='Red'; Green='Green'; Yellow='Yellow';
        Blue='Blue'; Magenta='Magenta'; Cyan='Cyan';
        BrightRed='Red'; BrightGreen='Green'; BrightYellow='Yellow'; BrightBlue='Blue';
        BrightMagenta='Magenta'; BrightCyan='Cyan'; BrightWhite='White'
    }
    if ($map.ContainsKey($Color)) { return $map[$Color] }
    return 'White'
}

# Tra ve chuoi mau thay vi in ra truc tiep (tien cho ve khung phuc tap)
function Get-AnsiStr {
    param (
        [Parameter(Position=0, Mandatory=$false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Text = "",
        [Parameter(Mandatory=$false)]
        [string]$Color = "White",
        [Parameter(Mandatory=$false)]
        [string]$BGColor = "",
        [Parameter(Mandatory=$false)]
        [switch]$Bold,
        [Parameter(Mandatory=$false)]
        [switch]$Underline
    )
    
    if ([string]::IsNullOrEmpty($Text)) {
        return ""
    }
    
    # Không có VT thì trả chuỗi trơn, tránh lộ mã điều khiển vào layout
    if (-not (Test-AnsiSupport)) {
        return $Text
    }
    
    $colorCode = ""
    if ($Bold) { $colorCode += $Global:Colors['Bold'] }
    if ($Underline) { $colorCode += $Global:Colors['Underline'] }
    if ($Global:Colors -and $Global:Colors.ContainsKey($Color)) {
        $colorCode += $Global:Colors[$Color]
    }
    if ($BGColor -and $Global:Colors -and $Global:Colors.ContainsKey($BGColor)) {
        $colorCode += $Global:Colors[$BGColor]
    }
    
    $resetCode = if ($Global:Colors -and $Global:Colors.ContainsKey('Reset')) { $Global:Colors['Reset'] } else { "" }
    return "${colorCode}${Text}${resetCode}"
}








# ui/Menu.ps1
# He thong ieu huong Menu Console bang ban phim cho Valorant Optimize 1.0.0

function Draw-SidebarMenu {
    param (
        [Parameter(Position=0, Mandatory=$false)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [array]$Items = @(),
        [Parameter(Position=1, Mandatory=$false)]
        [int]$SelectedIndex = 0
    )
    
    if (-not $Items -or $Items.Count -eq 0) { return }
    if ($SelectedIndex -lt 0) { $SelectedIndex = 0 }
    if ($SelectedIndex -ge $Items.Count) { $SelectedIndex = $Items.Count - 1 }
    
    $startRow = 4
    $col = 3
    
    for ($i = 0; $i -lt $Items.Count; $i++) {
        Move-Cursor $col ($startRow + $i)
        
        $itemText = if ($null -ne $Items[$i]) { [string]$Items[$i] } else { "" }
        
        if ($i -eq $SelectedIndex) {
            # Muc dang duoc chon: mui ten cyan, chu in dam
            Write-Ansi "> " -Color "BrightCyan" -NoNewLine
            if ($itemText -ne "") {
                Write-Ansi $itemText -Color "BrightCyan" -Bold -NoNewLine
            }
            $padding = 20 - $itemText.Length
            if ($padding -gt 0) { Write-Host (" " * $padding) -NoNewline }
        } else {
            # Muc thuong: chu trang
            Write-Ansi "  " -NoNewLine
            if ($itemText -ne "") {
                Write-Ansi $itemText -Color "White" -NoNewLine
            }
            $padding = 20 - $itemText.Length
            if ($padding -gt 0) { Write-Host (" " * $padding) -NoNewline }
        }
    }
}

function Get-MenuSelection {
    param (
        [Parameter(Position=0, Mandatory=$false)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [array]$Items = @(),
        [Parameter(Position=1, Mandatory=$false)]
        [int]$DefaultIndex = 0
    )
    
    if (-not $Items -or $Items.Count -eq 0) { return -1 }
    $selectedIndex = [Math]::Max(0, [Math]::Min($Items.Count - 1, $DefaultIndex))
    $running = $true
    
    # Ve menu lan au tien
    Draw-SidebarMenu $Items $selectedIndex
    
    while ($running) {
        # oi phim bam cua nguoi dung
        try {
            $key = [Console]::ReadKey($true)
        } catch {
            Start-Sleep -Milliseconds 100
            continue
        }
        
        switch ($key.Key) {
            "UpArrow" {
                if ($selectedIndex -gt 0) {
                    $selectedIndex--
                    Draw-SidebarMenu $Items $selectedIndex
                } else {
                    $selectedIndex = $Items.Count - 1
                    Draw-SidebarMenu $Items $selectedIndex
                }
            }
            "DownArrow" {
                if ($selectedIndex -lt ($Items.Count - 1)) {
                    $selectedIndex++
                    Draw-SidebarMenu $Items $selectedIndex
                } else {
                    $selectedIndex = 0
                    Draw-SidebarMenu $Items $selectedIndex
                }
            }
            "Enter" {
                $running = $false
                return $selectedIndex
            }
            "Escape" {
                $running = $false
                return -1 # -1 nghia la nhan ESC thoat hoac quay lai
            }
        }
    }
}

# Ham hien thi prompt xac nhan Y/N Gen Z
function Get-Confirmation {
    param (
        [Parameter(Position=0, Mandatory=$false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$PromptMessage = "Are you sure?",
        [Parameter(Mandatory=$false)]
        [int]$Col = 28,
        [Parameter(Mandatory=$false)]
        [int]$Row = 20
    )
    
    Move-Cursor $Col $Row
    # Xoa sach dong can viet
    Write-Ansi (" " * 85) -NoNewLine
    Move-Cursor $Col $Row
    Write-Ansi "$PromptMessage [Y/N]: " -Color "BrightYellow" -NoNewLine
    
    while ($true) {
        try {
            $key = [Console]::ReadKey($true)
            if ($key.KeyChar -eq 'y' -or $key.KeyChar -eq 'Y') {
                return $true
            }
            if ($key.KeyChar -eq 'n' -or $key.KeyChar -eq 'N') {
                return $false
            }
        } catch {
            return $false
        }
    }
}








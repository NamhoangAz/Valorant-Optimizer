<div align="center">
  <img src="https://raw.githubusercontent.com/NamhoangAz/Valorant-Optimizer/main/assets/banner.png" alt="Valorant Optimizer Banner" width="800"/>

  # 🎮 Valorant Optimizer

  *Bộ tối ưu hệ thống cho Valorant: TUI PowerShell + Web Control Panel.*

  ![Version](https://img.shields.io/badge/version-1.2.0-blue.svg)
  ![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)
  ![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-lightgrey)
  ![PowerShell](https://img.shields.io/badge/PowerShell-5.1+-blue.svg?logo=powershell)
  ![Status](https://img.shields.io/badge/status-active-brightgreen.svg)
</div>

---

## What's in 1.2.0

- **App `.exe` 1 click.** `Valorant Optimizer.exe` tự cài vào `%LOCALAPPDATA%\ValorantOptimizer`, tạo icon **Valorant Optimizer** ngoài Desktop + Start Menu, xin quyền Administrator rồi mở Web Control Panel.
- **Full Access, không tầng khoá.** 22/22 module và 3/3 profile dùng được ngay. Không license key, không validate từ xa, không cờ "VIP" ẩn trong code — đây là toàn bộ engine.
- **Web Control Panel.** Điều khiển mọi thứ bằng trình duyệt qua API cục bộ (`http://localhost:8686`), chạy trên `HttpListener` của PowerShell, không cần Node/Python, không gọi dịch vụ ngoài.
- **Latency Diagnostics 100 điểm.** 5 hạng mục × 20 điểm, chấm từ registry và thiết bị thật (`Get-LatencyDiagnostics` trong `core/Diagnostics.ps1`). Không còn điểm sàn 45 hay trần bản Free.
- **MSI mode thật.** Trước đây chỉ là dòng quảng cáo; nay `module/GPU.ps1` ghi `MSISupported=1` cho GPU PCI và sao lưu từng giá trị, điều khiển bằng `settings.gpu.MsiMode`.
- **Security theo cấu hình.** VBS/HVCI chỉ bị tắt khi profile khai báo `settings.security.DisableVbs`. Windows Defender không bao giờ bị chạm.
- **Ống ký tự UTF-8.** `core/Encoding.ps1` ép CP65001 hai chiều, bật VT processing, đặt font Consolas — hết lỗi dấu tiếng Việt thành `?` và ANSI lọt ra màn hình trên PowerShell 5.1.
- **Snapshot trước mỗi thay đổi.** Restore một chạm từ TUI hoặc tab Sao lưu trên web.

---

## Cài đặt

### Cách 1: Tải app `.exe` (khuyên dùng)

Tải **`Valorant Optimizer.exe`** từ [Releases](https://github.com/NamhoangAz/Valorant-Optimizer/releases) rồi bấm đúp:

- Lần đầu: app tự tải mã nguồn về `%LOCALAPPDATA%\ValorantOptimizer`, tạo icon **Valorant Optimizer** ngoài Desktop và Start Menu, xin quyền Administrator rồi mở Web Control Panel trên trình duyệt.
- Các lần sau: bấm icon ngoài Desktop là vào thẳng. Server đang chạy sẵn thì chỉ mở thêm tab, không hỏi UAC.
- File chưa ký số nên Windows SmartScreen có thể hỏi lần đầu: **More info → Run anyway**.

### Cách 2: Chạy trực tuyến

Mở **PowerShell với quyền Administrator** và dán:

```powershell
irm "https://raw.githubusercontent.com/NamhoangAz/Valorant-Optimizer/main/install.ps1" | iex
```

### Cách 3: Chạy từ mã nguồn

```powershell
git clone https://github.com/NamhoangAz/Valorant-Optimizer.git
cd Valorant-Optimizer
powershell.exe -ExecutionPolicy Bypass -File .\main.ps1
```

---

## Giao diện TUI

Dùng phím **Lên / Xuống** để di chuyển, **Enter** để chọn:

1. **Dashboard** — CPU, GPU, RAM, OS, Game Mode, VBS, Secure Boot, TPM, điểm tối ưu hiện tại.
2. **Optimize Mode** — chọn *Balanced* / *Competitive* / *Extreme*.
3. **One Click Optimize** — tạo snapshot rồi chạy đủ 22 module, in lưới kết quả từng module và điểm độ trễ sau tối ưu.
4. **Latency Diagnostics** — bảng 5 hạng mục × 20 điểm, hiện giá trị hiện tại, mục tiêu, module còn thiếu.
5. **Restore** — khôi phục từ snapshot.
6. **Log** — nhật ký UTF-8.
7. **Web Control Panel** — mở web UI (nhấn `W`).
8. **About** — phiên bản, license MIT, đường dẫn log.
9. **Exit**

---

## Web Control Panel

**Mở nhanh:** bấm đúp icon **Valorant Optimizer** ngoài Desktop (hoặc đúp `Valorant Optimizer.vbs` trong thư mục dự án). UAC hỏi quyền Administrator → server chạy ẩn nền → trình duyệt tự mở `http://localhost:8686/`. Bấm lần nữa khi server đang chạy thì chỉ mở thêm tab, không hỏi UAC.

Hoặc chạy tay trong PowerShell:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\web\start-web.ps1
```

Script tự yêu cầu quyền Administrator, chọn cổng trống trong dải 8686–8695, chạy `server.ps1` ẩn nền rồi mở trình duyệt. Tắt server bằng nút **Tắt server** trên giao diện web.

| Tab | Nội dung |
| --- | --- |
| **Tổng quan** | Vòng điểm 0–100, 5 hạng mục độ trễ, cấu hình máy, danh sách năng lực đã mở, nút áp dụng profile đề xuất |
| **Module** | 22 module, tìm kiếm, chọn profile để áp dụng riêng lẻ, cảnh báo theo mức rủi ro |
| **Profile** | 3 profile, ghi đè MSI mode và VBS trước khi chạy, chạy toàn bộ 22 module |
| **Sao lưu** | Liệt kê snapshot, khôi phục có xác nhận |
| **Nhật ký** | 100/200/400 dòng cuối của `logs\ValorantOptimize.log` |

Kiến trúc:

- `web/server.ps1` — `HttpListener` chỉ bind loopback; trang HTML phát cookie `vo_session` (`HttpOnly`, `SameSite=Strict`) và CSP `script-src 'self'`. Mọi POST kiểm tra cookie + `Origin`.
- `web/worker.ps1` — tiến trình con chạy một job (`optimize` / `module` / `restore`), ghi `web/jobs/<id>.progress.json` và `<id>.result.json`; lỗi trong một module không kéo sập server.
- `web/public/` — HTML/CSS/JS tĩnh, không CDN, không inline script, chạy offline.

Trạng thái máy được cache 25 giây vì `Get-SystemInfo` quét CIM và registry uninstall.

---

## Cơ chế hoạt động

- **Network** — RSS trên card mạng vật lý đang hoạt động, tắt Nagle (`TcpNoDelay`/`TcpAckFrequency`), bỏ nghẽn cửa sổ TCP.
- **Process Priority** — `Win32PrioritySeparation`, `ForegroundLockTimeout`, nâng ưu tiên tiến trình Valorant.
- **Timer & MMCSS** — `GlobalTimerResolutionRequests`, tắt dynamic tick, `SystemResponsiveness=0`, `NetworkThrottlingIndex=0xFFFFFFFF`, tác vụ Games ở mức High.
- **GPU** — HAGS, shader cache, tắt fullscreen optimization cho `VALORANT-Win64-Shipping.exe`, MSI mode.
- **Visuals & Memory** — giữ ClearType, tắt animation thừa; `LargeSystemCache`, `DisablePagingExecutive`, SysMain.

---

## Khôi phục & an toàn

`Start-BackupSession` ghi lại giá trị registry và trạng thái dịch vụ trước khi module đầu tiên chạy; `Save-BackupSession` đóng gói vào `backup\<timestamp>\`. Tab **Sao lưu** hoặc mục **Restore** trong TUI đưa máy về đúng trạng thái đó.

Chế độ **Extreme** có thể tắt VBS/HVCI nếu cấu hình yêu cầu — cân nhắc khi chơi ranked vì Vanguard có thể báo `VAN9005`.

---

## Yêu cầu

- Windows 10 / 11, PowerShell 5.1 trở lên.
- Quyền Administrator cho mọi thao tác ghi registry/dịch vụ.
- Không cần runtime ngoài: không Node, không Python, không package manager.

---

## Giấy phép

MIT. Dùng, sửa, chia sẻ và thương mại tự do — xem `LICENSE`.

---

<div align="center">
  <b>Powered by VieX Digital &copy; 2024 - 2026</b>
</div>

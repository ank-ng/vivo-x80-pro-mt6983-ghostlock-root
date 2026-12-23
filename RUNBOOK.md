# RUNBOOK — Agent / người thực hiện

## Trạng thái đúng (kiểm tra trước)

```powershell
$adb="adb"
& $adb shell "uname -r; getprop ro.build.display.id; getprop ro.boot.flash.locked; getprop ro.boot.verifiedbootstate; id; cat /sys/fs/selinux/enforce; grep -w kernelsu /proc/modules || echo no-ksu"
```

- Kernel phải là `5.10.233-android12-9-g207f104a9682-dirty`, build `PD2186B_A_15.3.19.1.W10` (Android 15). Khác → **dừng** (Android 16/kernel mới hơn không dùng).
- Sạch: `no-ksu`, `enforce=1`, `boot_id` là UUID.
- Bootloader: `flash.locked=1`, `verifiedbootstate=green` (bình thường, không unlock được).

## Cổng dừng — nhờ người dùng thao tác tay (đừng tự mò)

| # | Khi nào | Người dùng làm gì |
|---|---|---|
| G1 | Hộp thoại cài APK / `INSTALL_FAILED_ABORTED` | Bấm **Cho phép** trên điện thoại |
| G2 | “Allow USB debugging?” | Bấm **Allow** |
| G3 | Cần bật **ADB Root** / cấp **Superuser** / “Lệnh su truyền thống” trong SakiSU | Thao tác trong app trên điện thoại |
| G4 | Chạy exploit thật (rủi ro panic ~10%) | Xác nhận đồng ý; pin >50% |
| G5 | `fastboot flashing unlock` / flash / wipe `/data` | **Không thử** — vivo từ chối `unknown command` |
| G6 | Chưa bật cổng ADB 5555 cố định (mất sau khi cài lại) | Chạy trên máy có root: `runcon u:r:init:s0 setprop persist.adb.tcp.port 5555`; nếu chưa có thì bật Wireless debugging + pair một lần |
| G7 | Máy không nhận adb/fastboot, bootloop, panic liên tục | Dừng mọi thao tác, báo lại |

## Cây quyết định

- **Root lại sau reboot**: nếu `kernelsu` chưa có → chạy `root/scripts/onekey_root.ps1` (PC) hoặc `phone_adb_connect.sh` + `phone_root.sh` (điện thoại, Termux F-Droid; cổng 5555 nếu đã bật). Trong lúc chạy chỉ mở 1 `tail -f`, không polling adb. KSU load xong → G3.
- **Unlock bootloader**: không có lệnh fastboot nào dùng được (xem [docs/UNLOCK_NOTES.md](docs/UNLOCK_NOTES.md)). Không thử lại.
- **Root vĩnh viễn**: không thể khi bootloader khóa.
- **Máy tự reboot khi exploit**: bình thường (~10%); chờ boot, chạy lại từ đầu.

## Bẫy & tiết kiệm token

- Không cào lại offset; đã có trong `root/target.h` + docs.
- Không thử lại `fastboot flashing unlock`, `oem unlock`, `oem getinfo` (treo).
- Không dùng tool `ghostlock-*` cũ (6.6.127), không flash/factory reset.
- Chỉ 1 attempt/boot. Fire command: env + `nohup` + đường dẫn tuyệt đối + `</dev/null &` (không `cd && ... &`).
- Tránh quét toàn workspace, tránh đọc lại file lớn; dùng `findstr`/`Select-String` có mục tiêu.
- File `.sh` dùng LF; kiểm tra `sha256sum` sau khi push.

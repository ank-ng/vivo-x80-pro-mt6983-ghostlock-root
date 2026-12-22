# Hướng dẫn từ con số 0 — vivo X80 Pro (MT6983) root tạm

## 0. Kết quả dự án

| Câu hỏi | Trả lời |
|---|---|
| Máy | vivo X80 Pro CN `V2186A / PD2186B`, chip MediaTek Dimensity 9000 (MT6983) |
| Phiên bản áp dụng | **Android 15**, build `PD2186B_A_15.3.19.1.W10`, kernel `5.10.233-android12-9-g207f104a9682-dirty` |
| Bootloader | **Không mở khóa được** (vivo gỡ lệnh fastboot; chỉ còn `veify/seed_auth`) |
| Root | **Tạm**, mất sau reboot, chạy lại mỗi lần boot |
| Firmware mới hơn | **Không áp dụng** (Android 16 / kernel mới hơn cần port lại offset) |

## 1. Chuẩn bị

- PC: `adb`/`fastboot`, Python 3, dây USB data.
- Điện thoại: bật **USB debugging**, **Stop restricting child processes**, **Disable adb timeout** trong Tùy chọn nhà phát triển.
- `adb devices` phải thấy `device` (nếu `unauthorized` → bấm Allow trên máy).

## 2. Xác định kernel/build (bắt buộc)

```powershell
adb shell "uname -r; getprop ro.build.display.id; getprop ro.build.version.release; getprop ro.boot.flash.locked"
```

Phải ra đúng bảng ở mục 0. Khác → **dừng**.

## 3. Vì sao không unlock được bootloader

Settings không có mục OEM unlocking (`ro.oem_unlock_supported` bị khóa), vivo gỡ HAL oemlock, FRP chỉ là byte cờ, LK vivo không có lệnh `flashing unlock` — mọi lệnh fastboot chuẩn trả `unknown command`. Chi tiết: [docs/UNLOCK_NOTES.md](docs/UNLOCK_NOTES.md).

## 4. Root tạm

- Exploit **GhostLock** (CVE-2026-43499): lỗi futex PI `rtmutex` có ở kernel 5.10.233 (< 5.10.261).
- Chạy bằng `root/scripts/onekey_root.ps1` (PC) hoặc `phone_root.sh` (điện thoại) — xem [root/README.md](root/README.md).
- Sau khi KSU load: mở SakiSU → **Cho phép** → bật **ADB Root** → `adb shell id` = `uid=0 context=u:r:ksu:s0`.

> Rủi ro: `PANIC_ON_OOPS=y` → race xấu có thể panic/reboot (~10%), không mất dữ liệu. Pin >50%, 1 attempt/boot.

## 5. Những hướng không hoạt động (đừng làm lại)

- Settings OEM unlocking / `setprop ro.oem_unlock_supported` / `settings put` — không tác dụng.
- Binder `persistent_data_block` txn 6 + `oem_lock` txn 4 — ghi được FRP nhưng bootloader vẫn locked.
- `fastboot flashing unlock`, `oem unlock`, `flashing unlock_critical`, `oem device-info`, `oem help` — `unknown command`; `oem getinfo` treo.
- HAL `vivoem` — shell không gọi được do SELinux.

## 6. Lỗi thường gặp

| Hiện tượng | Xử lý |
|---|---|
| `stage failed` | Race không land; reboot rồi chạy lại |
| Máy tự reboot | Bình thường (~10%); mở máy chạy lại |
| `kernelsu` không có | Xem `ksu_stage2.log` (`INSMOD_DONE rc=?`), vermagic, `ksu_ready` |
| `adb root` từ chối | Bật ADB Root trong SakiSU |
| Mất wireless adb sau `adb root` | Chạy lại `phone_adb_connect.sh` (port đổi) |

# Phiên bản áp dụng

## Chỉ chạy khi khớp cả hai

| Mục | Giá trị đúng |
|---|---|
| Máy | vivo X80 Pro `V2186A / PD2186B` (MT6983, `k6983v1_64`) |
| Android | **15** |
| Build | **`PD2186B_A_15.3.19.1.W10`** |
| Security patch | `2025-11-01` |
| Kernel | **`5.10.233-android12-9-g207f104a9682-dirty`** |

## Không áp dụng

- **Android 16** (build mới hơn) — kernel mới hơn, offset đã khác.
- Mọi kernel khác `5.10.233-android12-9-g207f104a9682-dirty` (kể cả cùng 5.10.233 nhưng build khác).
- Máy khác mã (PD2186C, iQOO Neo7, ...).

> Firmware mới nhất của X80 Pro hiện là Android 16 / kernel mới hơn — **không dùng repo này**. Cần port lại `target.h` (offset `init_task`, `init_cred`, `selinux_state`, `boot_id`, carrier geometry...) từ đúng `vmlinux` của bản mới rồi build binary mới.

## Lệnh kiểm tra

```powershell
$adb = "adb"
& $adb shell "uname -r; getprop ro.build.display.id; getprop ro.build.version.release; getprop ro.build.version.security_patch"
```

Kết quả phải khớp bảng trên. Nếu không, **dừng**.

# Root tạm X80 Pro (MT6983)

Chỉ dùng cho đúng phiên bản: Android 15 `PD2186B_A_15.3.19.1.W10`, kernel `5.10.233-android12-9-g207f104a9682-dirty` (xem [../docs/VERSIONS.md](../docs/VERSIONS.md)).

## Nội dung

| File | Việc |
|---|---|
| `bin/gl_pd2186_a15` | Exploit đã chạy thành công (sha256 `d9df8999…`) |
| `ksu/sakisu_raw.ko`, `SakiSU.apk` | Module KernelSU (SakiSU) + manager |
| `ksu/patch_vermagic.py`, `patch_shnabs.py`, `unknown_syms.txt` | Patch module cho kernel này |
| `ksu/ksu_loader.sh` | Loader 2 pha (kallsyms → insmod) |
| `scripts/onekey_root.ps1`, `onekey_root.bat` | Chạy root từ PC (Windows + adb) |
| `scripts/phone_root.sh`, `phone_adb_connect.sh` | Chạy root hoàn toàn trên điện thoại (Termux + ADB Wireless Debugging) |
| `scripts/fix_ashmem.sh` | Dự phòng sửa ashmem |
| `target.h` | Offset kernel X80 Pro (tham chiếu) |

## Cách A — PC (Windows)

1. Bật USB debugging + “Stop restricting child processes” trên máy; cắm USB; `adb devices` thấy máy.
2. Trong `scripts/`: chạy `onekey_root.bat` (hoặc `powershell -ExecutionPolicy Bypass -File scripts\onekey_root.ps1 -Adb "C:\path\adb.exe"`).
3. Script tự kiểm tra, chạy exploit, patch module, `insmod`; khi mở SakiSU trên điện thoại, bấm **Cho phép** + bật **ADB Root**.

## Cách B — Chỉ điện thoại

1. Cài Termux: `pkg update && pkg install android-tools python`
2. Copy nội dung `root/` vào `/sdcard/ghostroot/` (đúng tên file), copy `phone_*.sh` vào `~`.
3. Bật Wi-Fi + Wireless debugging; pair lần đầu: `adb pair 127.0.0.1:<port>`.
4. Mỗi lần reboot:

   ```sh
   bash ~/phone_adb_connect.sh
   bash ~/phone_root.sh
   ```

5. Khi script mở SakiSU: bấm **Cho phép**, vào Cài đặt bật **ADB Root**.

## Kiểm tra thành công

```sh
adb shell id                          # uid=0(root) context=u:r:ksu:s0
adb shell "grep -w kernelsu /proc/modules"
adb shell cat /sys/fs/selinux/enforce # 1
```

## Lưu ý

- Root tạm **mất sau reboot** — chạy lại từ đầu.
- ~10% rủi ro panic/reboot khi chạy exploit; pin >50%; chỉ 1 lần/boot.
- Không chạy lệnh adb khác trong lúc exploit đang chạy.
- Nếu `adb root` xong mất kết nối wireless: chạy lại `phone_adb_connect.sh` (port có thể đổi).

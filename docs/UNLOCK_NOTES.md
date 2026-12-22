# Vì sao không unlock được bootloader (tóm tắt)

- vivo ẩn/khóa `ro.oem_unlock_supported`; Settings không có mục OEM unlocking.
- vivo gỡ HAL `android.hardware.oemlock`; `OemLockService` fallback sang Persistent Data Block (FRP).
- Có root, gọi binder `persistent_data_block` txn 6 + `oem_lock` txn 4 ghi được byte FRP (offset cuối `1048575` = `01`) nhưng bootloader **vẫn báo `unlocked: no`**.
- LK của vivo **không có lệnh `flashing unlock`** (0 tham chiếu trong `lk.img`). Mọi lệnh fastboot chuẩn (`flashing unlock`, `oem unlock`, `flashing unlock_critical`...) trả `unknown command`.
- Bootloader chỉ còn giao thức riêng `veify` → `fb_do_verify` → `seed_auth` (token ký bởi vivo) + `seccfg`/TEE.

→ Chấp nhận **root tạm**, mỗi lần reboot chạy lại exploit. Không flash, không factory reset.

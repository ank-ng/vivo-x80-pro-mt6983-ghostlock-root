# vivo X80 Pro (MT6983) — GhostLock root tạm

Root tạm cho **vivo X80 Pro bản MediaTek Dimensity 9000 (MT6983)** — mã máy `V2186A / PD2186B` — dùng exploit GhostLock (CVE-2026-43499) + module KernelSU (SakiSU).

> ⚠️ **Chỉ áp dụng đúng phiên bản dưới đây.** Firmware mới hơn (Android 16 / kernel mới hơn) **không dùng được** — offset kernel đã khác, chạy sẽ panic. Xem [docs/VERSIONS.md](docs/VERSIONS.md).

| | |
|---|---|
| Máy | vivo X80 Pro (CN) `V2186A / PD2186B`, MT6983 |
| Android | **15** — build `PD2186B_A_15.3.19.1.W10`, patch `2025-11-01` |
| Kernel | **`5.10.233-android12-9-g207f104a9682-dirty`** |
| Bootloader | vẫn KHÓA (vivo không hỗ trợ unlock) |
| Root | **tạm**, mất sau reboot, phải chạy lại |

## Đọc gì

- [RUNBOOK.md](RUNBOOK.md) — hướng dẫn cho agent/người thực hiện (cổng dừng, cây quyết định, bẫy).
- [HUONG_DAN_TU_DAU.md](HUONG_DAN_TU_DAU.md) — hướng dẫn từ con số 0 cho người mới.
- [root/README.md](root/README.md) — chạy root tạm (PC hoặc điện thoại).
- [docs/VERSIONS.md](docs/VERSIONS.md) — phiên bản áp dụng và cách kiểm tra.
- [docs/UNLOCK_NOTES.md](docs/UNLOCK_NOTES.md) — vì sao không unlock được bootloader.
- [docs/OPTIMIZATION.md](docs/OPTIMIZATION.md) — tối ưu máy: 70 gói đã tắt, 18 gói tắt bằng root, việc cần làm lại sau reboot.

## Cảnh báo

Đọc [DISCLAIMER.md](DISCLAIMER.md) trước khi dùng. Chạy exploit có ~10% rủi ro panic/reboot (không mất dữ liệu, pin nên >50%). Không flash, không factory reset.

## Giấy phép

[Apache License 2.0](LICENSE). Ghi công thành phần bên thứ ba: [NOTICE.md](NOTICE.md).

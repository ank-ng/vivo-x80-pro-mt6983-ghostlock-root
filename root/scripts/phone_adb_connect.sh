#!/data/data/com.termux/files/usr/bin/bash
# Kết nối ADB wireless trên chính điện thoại sau reboot (không cần PC).
# Cách dùng: bash ~/phone_adb_connect.sh
# Yêu cầu: Termux đã cài android-tools; Wireless debugging đang bật;
#          đã từng pair (hoặc pair theo hướng dẫn khi script in ra).
set -u

ADB=adb

port_from_ui() {
  echo "Mở Settings → System → Developer options → Wireless debugging."
  echo "Xem mục 'IP address & Port' (vd 192.168.x.x:41234) rồi nhập phần port:"
  read -r PORT
  echo "$PORT"
}

try_connect() {
  local p="$1"
  $ADB connect "127.0.0.1:$p" >/dev/null 2>&1 || true
  for i in 1 2 3 4 5; do
    sleep 1
    if $ADB devices | grep -qE "127\.0\.0\.1:$p[[:space:]]+device"; then
      echo "Đã kết nối 127.0.0.1:$p"
      return 0
    fi
  done
  return 1
}

$ADB start-server >/dev/null 2>&1 || true
if $ADB devices | grep -qE '[[:space:]]device$'; then
  echo "ADB đã có thiết bị:"
  $ADB devices
  exit 0
fi

# 1) tự dò qua mDNS (adb mdns services)
found=""
if command -v $ADB >/dev/null 2>&1; then
  for i in 1 2 3 4 5 6; do
    out="$($ADB mdns services 2>/dev/null || true)"
    # dòng dạng: adb-XXXX-YYYY._adb-tls-connect._tcp   127.0.0.1:37129
    found="$(printf '%s\n' "$out" | awk '/_adb-tls-connect\._tcp/ {n=split($NF,a,":"); print a[n]; exit}')"
    [ -n "$found" ] && break
    sleep 2
  done
fi

if [ -n "$found" ]; then
  echo "Tìm thấy port wireless debugging qua mDNS: $found"
  try_connect "$found" && exit 0
fi

# 2) thử pair nếu người dùng muốn
echo "Chưa tự kết nối được. Nếu đây là lần đầu (hoặc pairing hết hạn):"
echo "  1. Trong Wireless debugging chọn 'Pair device with pairing code'"
echo "  2. Nhập port pairing và mã pairing bên dưới (để trống để bỏ qua)."
read -r -p "Pairing port (bỏ trống = skip): " PPORT
if [ -n "$PPORT" ]; then
  read -r -p "Pairing code: " PCODE
  $ADB pair "127.0.0.1:$PPORT" "$PCODE" || true
fi

PORT="$(port_from_ui)"
try_connect "$PORT" || {
  echo "Kết nối thất bại. Kiểm tra Wireless debugging bật, cùng Wi-Fi/mạng và thử lại."
  exit 1
}

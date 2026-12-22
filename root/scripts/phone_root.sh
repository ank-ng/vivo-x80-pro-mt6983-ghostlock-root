#!/data/data/com.termux/files/usr/bin/bash
# GhostLock X80 Pro (PD2186B, Android 15, 5.10.233) — chạy hoàn toàn trên điện thoại
# bằng Termux + ADB Wireless Debugging. Không cần PC sau khi cài đặt xong.
#
# Chuẩn bị (một lần):
#   1. Cài Termux (F-Droid / GitHub).
#   2. Trong Termux: pkg update && pkg install android-tools python
#   3. Bật Wi-Fi (Wireless debugging cần Wi-Fi), rồi Developer options →
#      Wireless debugging. Bấm "Allow" khi được hỏi.
#   4. Lần đầu: adb pair 127.0.0.1:<pair-port> (nhập pairing code)
#      Mỗi lần sau reboot: bash ~/phone_adb_connect.sh  (tự dò cổng qua mDNS,
#      hoặc nhập port hiển thị ở màn hình Wireless debugging)
#      Kiểm tra: adb devices  →  "127.0.0.1:<port>  device"
#   5. Đảm bảo /sdcard/ghostroot có đủ 8 file (xem KIT_DIR bên dưới).
#
# Khuyến nghị (một lần, trong Developer options): bật "Stop restricting child
# processes" / "Ngừng hạn chế tiến trình con" và "Disable adb timeout" để
# exploit không bị system kill giữa chừng.
#
# Dùng: bash ~/phone_root.sh
set -u

# Tự tìm bộ kit: ưu tiên /sdcard/ghostroot, fallback ~/ghostroot (khi Termux
# chưa được cấp quyền đọc bộ nhớ ngoài).
if [ -f /sdcard/ghostroot/gl_pd2186_a15 ]; then
  KIT=/sdcard/ghostroot
elif [ -f "$HOME/ghostroot/gl_pd2186_a15" ]; then
  KIT="$HOME/ghostroot"
elif [ -f /data/data/com.termux/files/home/ghostroot/gl_pd2186_a15 ]; then
  KIT=/data/data/com.termux/files/home/ghostroot
else
  KIT=/sdcard/ghostroot
fi
echo "KIT=$KIT"
ADB=adb
T=/data/local/tmp
MANAGER=com.sakisu.sakisu

log() { printf '\n===== %s =====\n' "$*"; }
die() { printf '\n[!] %s\n' "$*" >&2; exit 1; }
sh_() { $ADB shell "$@" 2>/dev/null; }

need() { [ -f "$KIT/$1" ] || die "Thiếu $KIT/$1 — hãy copy bộ kit vào /sdcard/ghostroot trước."; }
for f in gl_pd2186_a15 sakisu_raw.ko patch_vermagic.py patch_shnabs.py unknown_syms.txt ksu_loader.sh fix_ashmem.sh; do need "$f"; done

command -v $ADB >/dev/null 2>&1 || die "Không có adb. Trong Termux: pkg install android-tools"
command -v python >/dev/null 2>&1 || die "Không có python. Trong Termux: pkg install python"

log "1/9 Kiểm tra kết nối ADB (wireless)"
$ADB start-server >/dev/null 2>&1 || true
if ! sh_ "echo ok" | grep -q ok; then
  die "ADB chưa kết nối. Mở Wireless debugging trên điện thoại, rồi chạy:
  adb pair 127.0.0.1:<pair-port>
  adb connect 127.0.0.1:<port>
Xem lại hướng dẫn ở đầu file."
fi
sh_ "id"
DEV=$($ADB devices | awk 'NR==2 && $2=="device"{print $1}')
echo "ADB device: $DEV"

log "2/9 Kiểm tra trạng thái sạch"
bid=$(sh_ "cat /proc/sys/kernel/random/boot_id" | tr -d '\r')
enf=$(sh_ "cat /sys/fs/selinux/enforce" | tr -d '\r')
ksu=$(sh_ "grep -w kernelsu /proc/modules")
printf 'boot_id=%s enforce=%s kernelsu=%s\n' "$bid" "$enf" "$( [ -n "$ksu" ] && echo LOADED || echo none )"
if echo "$bid" | grep -qE '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' && [ "$enf" = "1" ] && [ -z "$ksu" ]; then
  :
else
  die "Không phải trạng thái sạch (boot_id/enforce/kernelsu). Hãy khởi động lại điện thoại rồi chạy lại."
fi

log "3/9 Kiểm tra kernel"
kr=$(sh_ "uname -r" | tr -d '\r')
printf 'kernel=%s\n' "$kr"
echo "$kr" | grep -q '^5.10.233' || die "Chỉ hỗ trợ kernel 5.10.233."
echo "$kr" | grep -q 'g207f104a9682' || die "Kernel không khớp build g207f104a9682 — offset exploit có thể sai, dừng."

log "4/9 Đẩy kit vào /data/local/tmp và chạy exploit"
RUNDIR="$T/rundir_$(date +%s)"
sh_ "mkdir -p $RUNDIR $T/p5"
$ADB push "$KIT/ksu_loader.sh" "$RUNDIR/ksu_loader.sh" >/dev/null || die "push ksu_loader.sh lỗi"
$ADB push "$KIT/gl_pd2186_a15" "$T/gl_pd2186_a15" >/dev/null || die "push exploit lỗi"
sh_ "chmod 755 $RUNDIR/ksu_loader.sh $T/gl_pd2186_a15"
sh_ "rm -f $T/ksu_ready $T/ksu_stage1.log $T/ksu_stage2.log $T/kallsyms.txt $T/run_phone.log; touch $T/run_phone.log"

# fire: env prefix + nohup + đường dẫn tuyệt đối + redirect + </dev/null
# (KHÔNG dùng cd && ... & — sẽ treo adb shell)
sh_ "KSU_RUNDIR=$RUNDIR KSU_LOADER=1 FLIP_PERMISSIVE=1 SYSCTL_WALK_ATTEMPTS=4 SLIDE_MCAST_SHIFT=21 SLIDE_MCAST_GAP_US=300 SLIDE_MCAST_ROUNDS=10000 GL_ANCHOR_SURVIVE=1 nohup $T/gl_pd2186_a15 > $T/run_phone.log 2>&1 < /dev/null &"
echo "Đã bắn exploit; theo dõi log (đừng chạy lệnh adb khác trong lúc chờ)..."
ok=0
for i in $(seq 1 90); do
  sleep 5
  if sh_ "grep -q 'exploit chain complete' $T/run_phone.log"; then ok=1; break; fi
  if sh_ "grep -q 'stage failed' $T/run_phone.log"; then break; fi
  if ! sh_ "echo ok" | grep -q ok; then
    echo "Thiết bị mất kết nối (có thể đang reboot)..."
    sleep 20
    $ADB connect "$DEV" >/dev/null 2>&1 || true
    break
  fi
done
if [ "$ok" != "1" ]; then
  echo "--- 40 dòng cuối run_phone.log ---"
  sh_ "tail -40 $T/run_phone.log"
  die "Exploit chưa thành công. Thường gặp: máy tự reboot (~10%) hoặc link abort — khởi động lại máy rồi chạy lại script."
fi
echo "exploit chain complete ✓"

log "5/9 Chờ kallsyms từ loader (kernel domain)"
for i in $(seq 1 40); do
  sleep 3
  if sh_ "grep -q KALLSYMS_DONE $T/ksu_stage1.log"; then break; fi
done
sh_ "cat $T/ksu_stage1.log"
sh_ "grep -q KALLSYMS_DONE $T/ksu_stage1.log" || die "Không thấy KALLSYMS_DONE — loader chưa chạy."
$ADB pull "$T/kallsyms.txt" "$HOME/kallsyms_phone.txt" >/dev/null || die "pull kallsyms lỗi"

log "6/9 Patch SakiSU module trên điện thoại"
mkdir -p "$HOME/ghostroot_work"
cp "$KIT/sakisu_raw.ko" "$KIT/unknown_syms.txt" "$KIT/patch_vermagic.py" "$KIT/patch_shnabs.py" "$HOME/ghostroot_work/"
cd "$HOME/ghostroot_work" || die "cd lỗi"
python patch_vermagic.py sakisu_raw.ko ksu_v.ko "$kr" || die "patch_vermagic lỗi"
python patch_shnabs.py ksu_v.ko ksu_final.ko unknown_syms.txt "$HOME/kallsyms_phone.txt" || die "patch_shnabs lỗi"
[ -f ksu_final.ko ] || die "Không tạo được ksu_final.ko"

log "7/9 Đẩy ksu_final.ko và kích hoạt insmod"
$ADB push "$HOME/ghostroot_work/ksu_final.ko" "$T/p5/ksu_final.ko" >/dev/null || die "push ksu_final.ko lỗi"
sh_ "touch $T/ksu_ready"
ins=0
for i in $(seq 1 15); do
  sleep 3
  if sh_ "grep -q 'INSMOD_DONE rc=0' $T/ksu_stage2.log"; then ins=1; break; fi
done
sh_ "cat $T/ksu_stage2.log"
if [ "$ins" != "1" ]; then
  sh_ "lsmod | grep kernelsu" && ins=1
fi
[ "$ins" = "1" ] || die "KSU module chưa load (INSMOD_DONE rc=0 không thấy). Khởi động lại và thử lại."
sh_ "grep -w kernelsu /proc/modules" || true
echo "KSU module đã load ✓"

log "8/9 Mở SakiSU để cấp quyền root cho ADB"
sh_ "monkey -p $MANAGER -c android.intent.category.LAUNCHER 1" >/dev/null 2>&1 || true
echo ">>> Trên điện thoại: mở SakiSU, bấm Cho phép (Allow) khi được hỏi,"
echo ">>> vào Cài đặt → bật ADB Root (nếu đang bật thì tắt rồi bật lại)."
echo ">>> (Tùy chọn: bật 'Lệnh su truyền thống' và cấp quyền Superuser cho Termux —"
echo ">>>  khi đó script sẽ thử su -c nếu ADB root không lên.)"
echo ">>> Đợi script tự kiểm tra..."
rooted=0
root_n=0
has_root_check() {
  # 1) ADB root — thử mỗi 3 vòng (vì có thể user bật ADB Root trong SakiSU sau)
  root_n=$((root_n + 1))
  if [ $((root_n % 3)) -eq 1 ]; then
    $ADB root >/dev/null 2>&1 || true
    sleep 2
  fi
  if ! $ADB devices | grep -qE "$DEV[[:space:]]+device"; then
    $ADB connect "$DEV" >/dev/null 2>&1 || true
    sleep 2
  fi
  if sh_ "id" | grep -q 'uid=0'; then return 0; fi
  # 2) su của SakiSU (nếu Termux được cấp quyền root)
  if command -v su >/dev/null 2>&1 && su -c id 2>/dev/null | grep -q 'uid=0'; then return 0; fi
  return 1
}
for i in $(seq 1 40); do
  if has_root_check; then rooted=1; break; fi
  sleep 3
done
[ "$rooted" = "1" ] || die "Chưa có root. Kiểm tra lại bước Cho phép/ADB Root trong SakiSU (hoặc cấp Superuser cho Termux + bật Lệnh su truyền thống) rồi chạy lại từ bước 8."
sh_ "id"
echo "Root ✓"

log "9/9 Sửa ashmem + network"
$ADB push "$KIT/fix_ashmem.sh" "$T/fix_ashmem.sh" >/dev/null || true
if sh_ "id" | grep -q 'uid=0'; then
  sh_ "sh $T/fix_ashmem.sh"
  sh_ "setenforce 0; echo 0 > /proc/sys/kernel/modules_disabled; setenforce 1; load_policy /sys/fs/selinux/policy; echo rc=\$?"
  sh_ "cat /sys/fs/selinux/enforce"
else
  su -c "sh $T/fix_ashmem.sh" 2>/dev/null || true
  su -c "setenforce 0; echo 0 > /proc/sys/kernel/modules_disabled; setenforce 1; load_policy /sys/fs/selinux/policy; echo rc=$?" 2>/dev/null || true
fi
sh_ "ping -c 2 -W 3 www.baidu.com" | tail -2
echo ""
echo "Hoàn tất. Từ giờ trên điện thoại: mở Termux, đảm bảo Wireless debugging bật + adb connect, rồi: bash ~/phone_root.sh"

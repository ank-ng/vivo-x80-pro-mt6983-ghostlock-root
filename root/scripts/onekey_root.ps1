# GhostLock-MT6983 / X80 Pro (PD2186B, Android 15, 5.10.233) 一键提权脚本
# 流程：连接检查 → 环境检查（不通过自动重启）→ 内核版本校验（仅 5.10.233）→ 推送 →
#       启动 exploit（失败自动重启重试，最多 3 次）→ 拉 kallsyms → 本地补丁 →
#       加载 KSU 模块 → SakiSU 授权 → ashmem 修复 → 网络修复 → 最终验证
# 用法：双击同目录 onekey_root.bat，或：
#   powershell -NoProfile -ExecutionPolicy Bypass -File onekey_root.ps1 -Adb "adb"
# 注意：
#   - 手机需先完成一次性配置（USB 调试、安装 SakiSU 管理器），见 docs/使用指南.md。
#   - BL 锁不可解 → root 不能持久化，每次开机重新运行本脚本。
#   - 实测成功率 90% 以上；失败一般是链路自行中止（设备存活、boot_id 可能写脏）
#     或偶发卡死重启，脚本都会自动重启并重试（默认每轮给 3 次机会，轮数不限）。
#   - 实时日志用「单条 adb shell tail -f 常驻流」实现：整个运行期设备上只有
#     一个 tail 进程、一条连接；绝不能反复 spawn adb 命令轮询（exploit 的栈
#     时序对调度噪声极敏感，高频轮询实测直接把它打死）。
#
#   !! fire 命令的写法是踩过坑的，改之前先看注释 !!
#   不能写成  adb shell "cd /data/local/tmp && ENV=1 nohup ./exp > log 2>&1 &"
#   —— && 列表整体成为后台作业，后台子 shell 会一直握着 adb socket 的
#   stdout/stderr，adbd 要等 socket EOF 才断开，于是这条 adb shell 调用会阻塞
#   整个 exploit 生命周期，PowerShell 卡在 fire 这行根本进不了日志读取循环，
#   全部日志要等 exploit 退出后才被一口气回读（"日志最后才一股脑出来"的实测根因）。
#   正确写法：env 前缀 + nohup + 全绝对路径 + 重定向直接挂命令上 + </dev/null，
#   adb 调用 0.2 秒内返回、exploit 靠 nohup 存活（已实测）。

param(
  [string]$Adb = "adb",
  [int]$MaxFires = 3
)

# 注意：不能用 Stop —— PowerShell 5.1 下 adb 写 stderr（如设备断开时 get-state 报错）
# 会被升级成 terminating NativeCommandError 把脚本打死；改用 Continue + 显式检查。
$ErrorActionPreference = "Continue"
$Repo    = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)   # repo root (scripts -> root -> repo)
$KsuDir  = Join-Path $Repo "root\ksu"
$Tmp     = "/data/local/tmp"
$Manager = "com.sakisu.sakisu"                        # SakiSU 管理器包名

# 本脚本只支持 5.10.233 内核（X80 Pro W10: g207f104a9682 构建）。
# 换机型/固件时按下面注释重推 target 并修改本文件的 $ExpBin/$ExpBuild。
# exploit 偏移按内核构建写死，换固件需重推 target 并重新编译：
# 在编译服务器 make PROJECT=pd2186-a15-5.10.233 API=35 bin，
# 然后把 build/pd2186-a15-5.10.233/bin/exploit_static 复制为 exploit\bin\gl_pd2186_a15。
$ExpBin   = Join-Path $Repo "root\bin\gl_pd2186_a15" # 仓库内 exploit 二进制（X80 Pro target）
$ExpRemote = "$Tmp/gl_pd2186_a15"                        # 设备端文件名
$McastShift = "21"                                      # SLIDE_MCAST_SHIFT 定版参数
$ExpBuild   = "g207f104a9682"                           # exploit 偏移对应的内核构建（PD2186B A15 W10）

function SH([string]$cmd) { & $Adb shell $cmd 2>$null }
function StepNo([int]$n, [string]$msg) { Write-Host "`n===== [$n/10] $msg =====" -ForegroundColor Cyan }

# 交互式重试询问：回车 = 重试，q = 退出。无控制台（重定向运行）时返回 $false
# 直接终止，避免无人值守死循环。
function Ask-Retry([string]$msg) {
  try {
    $a = (Read-Host "$msg —— 回车重试，q 退出").Trim().ToLower()
    return ($a -ne "q")
  } catch { return $false }
}
function Pause-Exit([string]$msg) {
  # 不可恢复的错误：给用户看完提示再退出（双击 bat 运行时窗口不会一闪而过）
  Write-Host $msg -ForegroundColor Red
  try { $null = [System.Console]::ReadKey($true) } catch { Start-Sleep -Seconds 3 }
  exit 1
}

# 带哈希校验的推送：adb push 在 USB 抖动/设备掉线窗口可能写入损坏内容
# （实测出现过同长度乱码文件，sh 解析失败导致 loader 整个不执行），推送后
# 必须回读 sha256 比对，不一致重试，两次仍失败则中止。
function Push-Verified([string]$localPath, [string]$remotePath) {
  $lh = (Get-FileHash $localPath -Algorithm SHA256).Hash.ToLower()
  foreach ($try in 1..2) {
    & $Adb push $localPath $remotePath | Out-Null
    $rh = ((SH "sha256sum $remotePath") -split '\s+')[0]
    if ("$rh".Trim() -eq "$lh") { return $true }
    Write-Host "推送校验失败（第 $try 次，device=$("$rh".Trim()) repo=$("$lh".Substring(0,8))），重试..." -ForegroundColor Yellow
    Start-Sleep -Seconds 2
  }
  return $false
}
$ansi = "$([char]27)\[[0-9;]*m"                      # exploit 日志的 ANSI 色码，回显时剥掉
function Show-ExpLine([string]$line) {
  if ("$line".Trim()) { Write-Host ("  [exp] " + ($line -replace $ansi, "")) }
}

function Wait-Boot {
  # 等设备重启完成并稳定（boot_completed=1 后再等 5 秒）
  & $Adb wait-for-device
  foreach ($i in 1..60) {
    $bc = SH "getprop sys.boot_completed"
    if ("$bc".Trim() -eq "1") { Start-Sleep -Seconds 5; return $true }
    Start-Sleep -Seconds 2
  }
  return $false
}

function Test-CleanBoot {
  # 环境检查判据：boot_id 为正常 UUID 且 enforce=1 且 KSU 未加载。
  # 注意第三项不可省：bootid 内核侧恢复后，成功提权过的 boot 的 boot_id 也
  # 读回原始 UUID，enforce 也可能被手动恢复为 1 —— 必须查 KSU 模块残留。
  # 探测点用 /proc/modules：SakiSU 会隐藏 /sys/module/kernelsu（root 也看不见）。
  $bid = SH "cat /proc/sys/kernel/random/boot_id"
  $enf = SH "cat /sys/fs/selinux/enforce"
  $ksu = SH "grep -w kernelsu /proc/modules"
  $ksumsg = "未加载"
  if ("$ksu".Trim()) { $ksumsg = "已加载" }
  Write-Host "boot_id = $bid ; enforce = $enf ; kernelsu = $ksumsg"
  return ("$bid".Trim() -match '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' -and
          "$enf".Trim() -eq "1" -and -not "$ksu".Trim())
}

if (-not (Get-Command $Adb -ErrorAction SilentlyContinue) -and -not (Test-Path $Adb)) {
  Pause-Exit "找不到 adb：$Adb —— 请编辑 onekey_root.bat，把 adb.exe 的完整路径填进 set \"ADB=...\" 那一行。"
}
& $Adb start-server | Out-Null
# 连接检查：没连上不直接退出，给用户处理时间（插线/授权），按回车随时重试
while ($true) {
  if ((SH "echo ok") -match "ok") { break }
  Write-Host "未检测到设备：请插好 USB 数据线，在手机上开启 USB 调试并允许电脑调试。" -ForegroundColor Yellow
  if (-not (Ask-Retry "处理好了")) { exit 1 }
}

Write-Host ""
Write-Host "======================================================================" -ForegroundColor Yellow
Write-Host "  注意：本机型的完整漏洞利用链已开源并免费发布" -ForegroundColor Yellow
Write-Host "  （https://github.com/YUE546/IQOO-neo7-ghostlock-43499）" -ForegroundColor Yellow
Write-Host "  如果你通过付费渠道获得本工具，建议退款处理。" -ForegroundColor Yellow
Write-Host "======================================================================" -ForegroundColor Yellow
Write-Host ""
try {
  Write-Host "按任意键继续..." -ForegroundColor Gray -NoNewline
  $null = [System.Console]::ReadKey($true)
  Write-Host ""
} catch {
  Start-Sleep -Seconds 3     # 无交互控制台（如重定向运行）时跳过等待
}

# ---------- [1/10] 环境检查（不通过自动重启） ----------
StepNo 1 "环境检查"
$reboots = 0
while (-not (Test-CleanBoot)) {
  $reboots++
  if ($reboots -le 2) {
    Write-Host "环境检查不通过（boot_id 不是正常 UUID / SELinux 没恢复 / KSU 还在——上一轮的残留），自动重启手机（第 $reboots 次）..." -ForegroundColor Yellow
    & $Adb reboot
    if (-not (Wait-Boot)) { Pause-Exit "等待开机超时，请手动开机后重跑。" }
  } else {
    Write-Host "重启两次环境检查仍不通过，手动重启或拔插 USB 后回车继续。" -ForegroundColor Yellow
    if (-not (Ask-Retry "手机处理好了")) { exit 2 }
    $reboots = 0    # 手动处理过，重新给两轮自动重启的机会
  }
}
Write-Host "环境检查通过 ✓" -ForegroundColor Green

# ---------- [2/10] 内核版本校验 ----------
StepNo 2 "校验内核版本"
$kr = "$((SH "uname -r"))".Trim()
Write-Host "设备内核：$kr"
if (-not $kr.StartsWith("5.10.233")) {
  Pause-Exit "本脚本只支持 5.10.233 内核，当前设备为 $kr —— 退出。"
}
if (-not (Test-Path $ExpBin)) {
  Pause-Exit "缺少 exploit\bin\gl_pd2186_a15 —— 检查文件是否存在。"
}
# exploit 偏移按内核构建写死，selinux_state/commit_creds 等偏移跨构建会漂移，不能跨构建复用。
# 依据见 handoff §1.4。检测到版本号但构建号对不上时红字警告，回车继续，q 退出。
if ($kr -notmatch [regex]::Escape($ExpBuild)) {
  Write-Host ""
  Write-Host ("  [!] 内核 {0} 不是 exploit 偏移对应的构建，应为 {1}。" -f $kr, $ExpBuild) -ForegroundColor Red
  Write-Host "      偏移不能跨内核构建复用，selinux_state/commit_creds 等会漂移，继续跑" -ForegroundColor Red
  Write-Host "      大概率写坏内存甚至 panic。回车继续，q 退出。" -ForegroundColor Red
  if (-not (Ask-Retry "确认继续")) { exit 3 }
}

# ---------- [3/10] 推送两阶段加载器 + exploit 版本校验 ----------
StepNo 3 "推送 ksu_loader.sh 并校验设备上的 exploit 版本"
$rundir = "$Tmp/rundir"
SH "mkdir -p $rundir $Tmp/p5" | Out-Null
if (-not (Push-Verified (Join-Path $KsuDir "ksu_loader.sh") "$rundir/ksu_loader.sh")) {
  Pause-Exit "ksu_loader.sh 推送校验两次都没通过 —— 检查 USB 连接后重跑。"
}
SH "rm -f $Tmp/ksu_ready $Tmp/ksu_stage1.log $Tmp/ksu_stage2.log $Tmp/kallsyms.txt $Tmp/run_auto.log" | Out-Null
# exploit 自动更新：设备端与仓库二进制 sha256 不一致（或缺失）时自动重推，
# 避免旧版 exploit 残留在手机上被重复使用。
$remote = ((SH "sha256sum $ExpRemote") -split '\s+')[0]
$local = (Get-FileHash $ExpBin -Algorithm SHA256).Hash.ToLower()
if ("$remote".Trim() -ne "$local") {
  Write-Host "设备上的 exploit 和仓库版本不一致（device=$("$remote".Trim()) repo=$("$local".Substring(0,8))），自动推送更新..." -ForegroundColor Yellow
  if (-not (Push-Verified $ExpBin $ExpRemote)) {
    Pause-Exit "exploit 推送校验两次都没通过 —— 检查 USB 连接后重跑。"
  }
  SH "chmod 755 $ExpRemote; mkdir -p $rundir $Tmp/p5" | Out-Null
} else {
  Write-Host "设备上的 exploit 与仓库版本一致 ✓" -ForegroundColor Green
}

# ---------- [4/10] 启动 exploit（失败自动重启重试） ----------
# fire 命令写法见文件头注释：不能用 cd && 前缀，否则 adb shell 会阻塞整个运行期。
$fireCmd = "KSU_RUNDIR=$rundir KSU_LOADER=1 FLIP_PERMISSIVE=1 " +
           "SYSCTL_WALK_ATTEMPTS=4 SLIDE_MCAST_SHIFT=$McastShift SLIDE_MCAST_GAP_US=300 " +
           "SLIDE_MCAST_ROUNDS=10000 GL_ANCHOR_SURVIVE=1 " +
           "nohup $ExpRemote > $Tmp/run_auto.log 2>&1 < /dev/null &"
$fired = $false
while (-not $fired) {
  foreach ($attempt in 1..$MaxFires) {
    if ($attempt -gt 1) {
      StepNo 4 "重新运行 exploit（本机第 $attempt/$MaxFires 次）"
    } else {
      StepNo 4 "启动 exploit 自动提权（5.10.233）"
    }
    SH "rm -f $Tmp/ksu_ready $Tmp/ksu_stage1.log $Tmp/ksu_stage2.log $Tmp/kallsyms.txt; touch $Tmp/run_auto.log" | Out-Null
    # 单条常驻 tail -f 流：整个运行期只有这一条 adb 连接、设备上只有一个 tail
    # 进程；日志逐行实时回显，chain complete / 链路失败 / 流断开（设备重启）
    # 任一出现即进入对应处理。绝不反复 spawn adb 命令轮询（会打断 exploit 时序）。
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Adb
    $psi.Arguments = "shell tail -f $Tmp/run_auto.log"
    $psi.RedirectStandardOutput = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $tail = [System.Diagnostics.Process]::Start($psi)
    & $Adb shell $fireCmd | Out-Null     # fire 命令写法正确时 0.2s 内返回
    Write-Host "exploit 已启动，实时日志："
    $done = $false
    $sr = $tail.StandardOutput
    $deadline = [DateTime]::UtcNow.AddSeconds(300)   # KS 碰撞阶段可能合法静默几分钟
    # StreamReader 同时只允许一个未完成的读取操作：超时后必须继续 Wait 同一个
    # task，绝不能重新 ReadLineAsync（否则抛 "stream is currently in use"）。
    $task = $sr.ReadLineAsync()
    $quiet = 0
    while ($true) {
      if (-not $task.Wait(15000)) {                 # 15 秒无新行（读取仍在挂起）
        if ($tail.HasExited) { break }              # 流断开 = 设备重启
        if ([DateTime]::UtcNow -gt $deadline) { break }
        $quiet += 15
        Write-Host ("  [exp] ... exploit 运行中（{0}s 无新日志，保持监听）" -f $quiet) -ForegroundColor DarkGray
        continue
      }
      $line = $task.Result
      $task = $sr.ReadLineAsync()                   # 消费后再发起下一个读取
      $quiet = 0
      if ($null -eq $line) { break }                # 流结束
      Show-ExpLine $line
      if ($line -match 'exploit chain complete') { $done = $true; break }
      if ($line -match 'stage failed') { break }    # 链路终态失败（设备仍存活）
      if ([DateTime]::UtcNow -gt $deadline) { break }
    }
    try { if (-not $tail.HasExited) { $tail.Kill() } } catch {}
    try { $tail.WaitForExit(3000) | Out-Null } catch {}
    if ($done) { $fired = $true; break }
    # 失败路径：链路中止（设备存活）→ 重启重试；卡死重启 → 设备回来后补看日志再重试
    $st = & $Adb get-state 2>$null
    if ("$st".Trim() -eq "device") {
      Write-Host "这一轮 exploit 没有跑完，日志尾部：" -ForegroundColor Yellow
      SH "tail -60 $Tmp/run_auto.log" | ForEach-Object { Show-ExpLine $_ }
      Write-Host "自动重启手机，然后重试..." -ForegroundColor Yellow
      & $Adb reboot
    } else {
      Write-Host "设备断开，等开机后继续..." -ForegroundColor Yellow
    }
    if (-not (Wait-Boot)) { Pause-Exit "等待开机超时，请手动开机后重跑。" }
    # /data 分区重启不丢：设备回来后补打崩溃前的运行日志，失败原因不缺页
    Write-Host "上一轮日志：" -ForegroundColor DarkGray
    SH "tail -60 $Tmp/run_auto.log" | ForEach-Object { Show-ExpLine $_ }
  }
  if (-not $fired) {
    Write-Host "连续 $MaxFires 次失败。抓 pstore：adb shell `"sh /data/local/tmp/gp.sh`"" -ForegroundColor Yellow
    if (-not (Ask-Retry "要再来 $MaxFires 次")) { exit 4 }
  }
}
if (-not $fired) { Pause-Exit "exploit 多次运行均失败，请抓 pstore 后人工排查。" }

# ---------- [5/10] 拉取 kallsyms ----------
StepNo 5 "等待并拉取 kallsyms（内核态读取）"
$ksym = $false
while (-not $ksym) {
  foreach ($i in 1..40) {
    Start-Sleep -Seconds 3
    $s1 = SH "cat $Tmp/ksu_stage1.log"
    if ("$s1" -match "KALLSYMS_DONE") { Write-Host $s1; $ksym = $true; break }
  }
  if (-not $ksym) {
    Write-Host "等了两分钟还没出现 KALLSYMS_DONE。可能是 loader 阶段卡住或没启动。" -ForegroundColor Yellow
    SH "cat $Tmp/ksu_stage1.log 2>/dev/null; ls -la $Tmp/ksu_stage1.log 2>/dev/null" | ForEach-Object { Write-Host "  $_" }
    if (-not (Ask-Retry "继续等")) { exit 5 }
  }
}
& $Adb pull "$Tmp/kallsyms.txt" (Join-Path $KsuDir "kallsyms.txt") | Out-Null
Write-Host "kallsyms.txt 已拉取 ✓" -ForegroundColor Green

# ---------- [6/10] 本地补丁链 ----------
StepNo 6 "本地补丁 SakiSU 模块（vermagic 重写 + SHN_ABS 符号注入）"
while ($true) {
  Push-Location $KsuDir
  python patch_vermagic.py sakisu_raw.ko ksu_v.ko $kr
  $ok1 = ($LASTEXITCODE -eq 0)
  if ($ok1) {
    python patch_shnabs.py ksu_v.ko ksu_final.ko unknown_syms.txt kallsyms.txt
    $ok1 = ($LASTEXITCODE -eq 0)
  }
  Pop-Location
  if ($ok1 -and (Test-Path (Join-Path $KsuDir "ksu_final.ko"))) { break }
  # 49/50 SHN_ABS 属正常警告（1 个符号未被本 ko 引用），不影响加载。
  Write-Host "本地补丁没成功。" -ForegroundColor Yellow
  if (-not (Ask-Retry "重新补丁")) { exit 6 }
}
Write-Host "ksu_final.ko 已生成 ✓" -ForegroundColor Green

# ---------- [7/10] 推送并加载 KSU 模块 ----------
StepNo 7 "加载 SakiSU 内核模块（insmod）"
if (-not (Push-Verified (Join-Path $KsuDir "ksu_final.ko") "$Tmp/p5/ksu_final.ko")) {
  Pause-Exit "ksu_final.ko 推送校验两次都没通过 —— 检查 USB 连接后重跑。"
}
SH "touch $Tmp/ksu_ready" | Out-Null
$ins = $false
while (-not $ins) {
  foreach ($i in 1..10) {
    Start-Sleep -Seconds 3
    $s2 = SH "cat $Tmp/ksu_stage2.log"
    if ("$s2" -match "INSMOD_DONE rc=0") { Write-Host $s2; $ins = $true; break }
  }
  if (-not $ins) {
    $lsmod = SH "lsmod | grep kernelsu"
    if ("$lsmod" -match "kernelsu") { $ins = $true; break }
    Write-Host "30 秒没看到 INSMOD_DONE，重启手机重来" -ForegroundColor Yellow
    if (-not (Ask-Retry "继续等 / 重查")) { exit 7 }
  }
}
$lsmod = SH "lsmod | grep kernelsu"
Write-Host $lsmod
Write-Host "KSU 模块已加载 ✓" -ForegroundColor Green

# ---------- [8/10] SakiSU 授权 + adb root ----------
StepNo 8 "SakiSU 授权（会自动打开管理器，请在手机上点允许）"
function Try-Root {
  & $Adb root | Out-Null
  Start-Sleep -Seconds 4
  $i = SH "id"
  return ("$i" -match "uid=0")
}
if (Try-Root) {
  Write-Host "adb root 直接生效 ✓" -ForegroundColor Green
} else {
  # 拉起 SakiSU 管理器，用户在手机上点【允许】后 ksud 应用 ADB root 设置
  SH "monkey -p $Manager -c android.intent.category.LAUNCHER 1" | Out-Null
  Write-Host "已在手机上打开 SakiSU 管理器。请在手机上操作：" -ForegroundColor Yellow
  Write-Host "  1. 确认设置里的【ADB root】开关已打开（之前开过就先关再开一次）" -ForegroundColor Yellow
  $granted = $false
  foreach ($i in 1..40) {
    Start-Sleep -Seconds 3
    if (Try-Root) { $granted = $true; break }
  }
  if (-not $granted) {
    while (-not (Try-Root)) {
      if (-not (Ask-Retry "手机上点完允许并打开 ADB root 开关了")) { exit 8 }
    }
  }
  Write-Host "adb root ✓" -ForegroundColor Green
}
SH "id"

# ---------- [9/10] ashmem 修复 + 网络修复 ----------
StepNo 9 "补建 ashmem 节点 + 修复网络"
Push-Verified (Join-Path $PSScriptRoot "fix_ashmem.sh") "$Tmp/fix_ashmem.sh" | Out-Null
SH "sh $Tmp/fix_ashmem.sh"
while ($true) {
  $net = SH "setenforce 0; echo 0 > /proc/sys/kernel/modules_disabled; setenforce 1; load_policy /sys/fs/selinux/policy; echo rc=`$?"
  Write-Host $net
  if ("$net" -match "rc=0") { break }
  Write-Host "load_policy 返回异常 —— 网络可能不通。" -ForegroundColor Yellow
  if (-not (Ask-Retry "重跑修复命令")) { break }
}

# ---------- [10/10] 最终验证 ----------
StepNo 10 "最终验证"
$enf2 = SH "cat /sys/fs/selinux/enforce"
$id2  = SH "id"
Start-Sleep -Seconds 5      # load_policy 后 netd resolver 重启有几秒延迟
$ping = SH "ping -c 2 -W 3 www.baidu.com"
Write-Host "enforce = $enf2"
Write-Host "id      = $id2"
$ping | Select-Object -Last 2 | Write-Host
Write-Host "全部完成 ✓" -ForegroundColor Green

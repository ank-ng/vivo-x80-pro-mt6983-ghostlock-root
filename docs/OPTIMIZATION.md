# Tối ưu hóa — danh sách gói đã tắt & trạng thái

Cập nhật: 2026-12-22 (sau nhiều lần reboot, đo bằng ADB).

## 1. Trạng thái hiện tại (sau reboot gần nhất)

| Mục | Giá trị |
|---|---|
| KernelSU | **không load** (root tạm mất sau reboot, `Enforcing`) |
| `persist.adb.tcp.port` | `5555` (sống qua reboot, adbd tự mở cổng 5555 — không cần Wireless Debugging/pairing) |
| Gói disabled | **72** (`pm list packages -d`; giữ `com.vivo.smartshot` để chụp/ghi màn hình) |
| Gói disabled | **70** (`pm list packages -d`) |
| HAL vân tay | `stopped` (không có cảm biến do thay màn hình) |
| `pemMonsterState` | `1` (bị `com.vivo.pem` ghi lại lúc boot — cần set `0` sau mỗi lần root) |
| `peak_refresh_rate` | `120.0` (bị system ghi lại lúc boot — cần set `90.0` sau mỗi lần root) |
| Logger `mobile_log_d`, `emdlogger`, `connsyslogger`, `bbk_atrace` | đang `running` (cần root để stop) |
| GMS / GSF | **giữ nguyên** (đang đăng nhập Google) |

### Việc cần làm lại sau mỗi lần root
```sh
settings put system pemMonsterState 0
settings put system peak_refresh_rate 90.0
settings put system vivo_gamethermal_switch 0
settings put global personalized_ad_enabled 0
settings put secure fingerprint_quick_launch 0
# tắt logger (cần root):
runcon u:r:init:s0 setprop ctl.stop mobile_log_d
runcon u:r:init:s0 setprop ctl.stop emdlogger
runcon u:r:init:s0 setprop ctl.stop connsyslogger
runcon u:r:init:s0 setprop ctl.stop bbk_atrace
```

## 2. Gói tắt bằng ROOT (shell uid 2000 bị vivo chặn — `SecurityException: no root permission`)

18 gói dưới đây phải chạy qua root (`runcon u:r:shell:s0` từ watcher, hoặc ADB root):

| Gói | Loại |
|---|---|
| `com.android.bbkmusic` | Nhạc BBK |
| `com.vivo.musicwidgetmix` | Widget nhạc |
| `com.vivo.videoeditor` | Trình chỉnh video |
| `com.vivo.email` | Email vivo |
| `com.vivo.weather.provider` | Nhà cung cấp thời tiết |
| `com.bbk.theme` | Theme |
| `com.bbk.appstore` | Kho ứng dụng vivo |
| `com.vivo.xspace` | Không gian thứ hai / app kép |
| `com.vivo.pcsuite` | Kết nối PC |
| `com.vivo.devicereg` | Đăng ký thiết bị |
| `com.vivo.globaldragdrop` | Kéo thả toàn cục |
| `com.vivo.favorite` | Yêu thích |
| `com.vivo.sdkplugin` | SDK plugin |
| `com.vivo.aiengine` | AI engine (PERSISTENT) |
| `com.vivo.aiservice` | Dịch vụ AI (TTS/NLP/IR) |
| `com.vivo.assistant` | Trợ lý Jovi (PERSISTENT) |
| `com.vivo.voicewakeup` | Đánh thức bằng giọng nói |
| `com.vivo.agent` | Vivo Agent |

## 3. Gói tắt bằng SHELL (uid 2000, `pm disable-user --user 0`)

52 gói còn lại trong tổng 70:

`com.android.VideoPlayer`, `com.android.bbklog`, `com.android.browser`,
`com.android.devicelockcontroller`, `com.bbk.iqoo.logsystem`, `com.chaozh.iReader`,
`com.debug.loggerui`, `com.vivo.ai.copilot`, `com.vivo.ai.gptagent`,
`com.vivo.are`, `com.vivo.base.player`, `com.vivo.browser`, `com.vivo.car.networking`,
`com.vivo.defaultPlayer`, `com.vivo.dream.music`, `com.vivo.easyshare`,
`com.vivo.fingerprint`, `com.vivo.fingerprintui`, `com.vivo.fingerprintvit`,
`com.vivo.gamecube`, `com.vivo.gamespace`, `com.vivo.gametrain`, `com.vivo.gamewatch`,
`com.vivo.globalsearch`, `com.vivo.healthservice`, `com.vivo.healthwidget`,
`com.vivo.hiboard`, `com.vivo.launchercopilot`, `com.vivo.magazine`, `com.vivo.multinlp`,
`com.vivo.networkimprove`, `com.vivo.newsreader`, `com.vivo.puresearch`,
`com.vivo.remoteassistant`, `com.vivo.screenagent`, `com.vivo.simplelauncher`,
`com.vivo.smartLife`, `com.vivo.smartanswer`, `com.vivo.smartoffice`, `com.vivo.smartshot`,
`com.vivo.smartunlock`, `com.vivo.space`, `com.vivo.symmetry`, `com.vivo.vhomeguide`,
`com.vivo.video.floating`, `com.vivo.visionaid.builtin`, `com.vivo.vivo3rdalgoservice`,
`com.vivo.vivokaraoke`, `com.vivo.voicerecognition`, `com.vivo.weather`,
`com.vivo.widget.gallery`, `com.vivo.widgetweather`

## 4. Gói bị vivo TỰ BẬT LẠI sau reboot

3 gói sau đã `enabled=1` trở lại (cần disable lại):

- `com.google.android.projection.gearhead` (Android Auto — giữ wake lock)
- `com.vivo.dream.weather`
- `com.vivo.numbermark`

## 5. Gói preload biến mất khỏi danh sách package

7 gói từng disable nay không còn trong `pm list packages` (APK vẫn nằm ở `/data/preload/`):
`com.vivo.vhome`, `com.vivo.widget.vhome`, `com.vivo.video.widget`,
`com.vivo.browser.novel.widget`, `com.vivo.minigamecenter`, `com.vivo.smartremote`, `com.vivo.healthcode`.

## 6. Lệnh tắt lại nhóm bảo vệ (khi có root)

```sh
# Dùng watcher root: runcon u:r:shell:s0
runcon u:r:shell:s0 pm disable-user --user 0 com.android.bbkmusic
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.musicwidgetmix
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.videoeditor
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.email
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.weather.provider
runcon u:r:shell:s0 pm disable-user --user 0 com.bbk.theme
runcon u:r:shell:s0 pm disable-user --user 0 com.bbk.appstore
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.xspace
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.pcsuite
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.devicereg
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.globaldragdrop
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.favorite
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.sdkplugin
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.aiengine
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.aiservice
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.assistant
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.voicewakeup
runcon u:r:shell:s0 pm disable-user --user 0 com.vivo.agent
```

## 7. Khôi phục

```sh
pm enable <package>   # hoặc pm enable-user --user 0 <package>
```

## 8. Không nên làm

- Không unbind driver I2C `wls-rx-idtp9415` (sạc không dây) — đã từng gây reboot.
- Không đụng kernel thread `wdtk-*` (D-state làm loadavg ~12 ảo, CPU thực idle ~780%).
- Không disable `com.vivo.pem`, `com.vivo.sps`, `com.vivo.epm`, `com.vivo.connbase`, `com.vivo.networkstate`, `com.vivo.permissionmanager`, `com.vivo.appfilter`, `com.vivo.cipherchain`, `com.vivo.e2ee`.
- Không disable `com.vivo.gallery`, `com.android.camera` (media lõi).
- Không disable `com.vivo.pushservice` (mất push) — chỉ restrict.


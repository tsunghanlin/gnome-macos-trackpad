# gnome-macos-trackpad

在 **Ubuntu 26.04 / GNOME 50 (Wayland) + libinput 1.31.1** 上完整還原 macOS 觸控板體驗（全程 user-space，不需 `sudo`、不修改任何系統檔案）。

已實測環境：Dell XPS 13 9370 (`DELL07E6:00 06CB:76AF Touchpad`) / Ubuntu 26.04.1 LTS / GNOME Shell 50.1 / Mutter 18 / libinput 1.31.1。

## 功能一覽

| 行為 | 設定方式 |
|---|---|
| **三指拖移（即時、零延遲）** | 支援「三指一起滑」與「三指貼著只移其中一指」拖移視窗／文字／檔案，速度維持正常 1:1 |
| **兩指右鍵（Clickfinger）** | `gsettings`: `click-method = 'fingers'`（任一處單指左鍵、兩指右鍵、三指中鍵） |
| **自然捲動** | 預設維持 `false`（與個人 Mac 設定一致；可在安裝時設 `NATURAL_SCROLL=true` 開啟） |
| **四指系統手勢** | GNOME 50 擴充 `Touchpad Gesture Customization`：四指上滑＝總覽、四指左右滑＝切換工作區、四指張開／捏合＝顯示桌面；三指手勢全部設為 `NONE` |
| **Chrome 兩指上下頁** | 使用者層級 `~/.local/share/applications/google-chrome.desktop` 加上 `--ozone-platform-hint=auto --enable-features=TouchpadOverscrollHistoryNavigation` |

## 為什麼需要這四個元件？

1. **Mutter 18 沒有呼叫 libinput 的三指拖移 API**
   - `libinput >= 1.28` 原生已有三指拖移狀態機（`libinput_device_config_3fg_drag_set_enabled()`），但 GNOME Mutter 預設未開啟。
   - [`shim/enable_3fg_drag.c`](shim/enable_3fg_drag.c) + [`shim/versions.map`](shim/versions.map) 透過 `LD_PRELOAD` 攔截 `libinput_get_event@LIBINPUT_0.12.0` 與 `libinput_device_config_tap_set_enabled@LIBINPUT_0.12.0`，在偵測到支援三指的觸控板時自動啟用 `LIBINPUT_CONFIG_3FG_DRAG_ENABLED_3FG`。
   - Constructor 會自動把 `LD_PRELOAD` 與 `LD_LIBRARY_PATH` 從環境變數移除，確保 GNOME Shell 啟動的其他應用程式不會繼承。

2. **原版 libinput 1.31.1 的四個三指拖移痛點**
   - [`patches/libinput-1.31.1-instant-3fg-drag.patch`](patches/libinput-1.31.1-instant-3fg-drag.patch) 修補 `src/evdev-mt-touchpad-gestures.c`，編譯成私有版安裝於 `~/.local/lib/libinput-3fg`（只透過 `LD_LIBRARY_PATH` 給 `gnome-shell` 載入，不動系統 `/usr/lib`）：
     1. **移除 80ms 等待與 5mm 快滑誤判**：原版三指碰下去會先等 80ms，移動 ≥ 5mm 就轉成 3 指 swipe 導致拖移時靈時不靈；修補後直接進入 `GESTURE_STATE_3FG_DRAG_START`。
     2. **檢查全部三指位移**：原版只追蹤最高／最低兩指，且受 `distance_mm.y < 10mm` 與拇指抑制影響，導致「三指貼著只動其中一指」經常無反應；修補後任一指移動 ≥ 0.8mm 立即開始拖移。
     3. **只動一指維持 1:1 速度**：新增 `tp_get_3fg_drag_touches_delta()`，只平均實際移動的手指（`len >= 0.25 * max_len`），避免靜止手指把速度稀釋成 1/3。
     4. **修正放開後接續拖移狀態機**並將放手寬限時間從 700ms 調為 450ms，放開視窗更俐落。

3. **Systemd User Drop-in (`org.gnome.Shell@.service`)**
   - [`systemd/3fg-drag.conf.in`](systemd/3fg-drag.conf.in) 安裝到 `~/.config/systemd/user/org.gnome.Shell@.service.d/3fg-drag.conf`，同時涵蓋 Ubuntu 的 `org.gnome.Shell@ubuntu.service` 與一般 GNOME 的 `org.gnome.Shell@wayland.service`。

4. **四指手勢與瀏覽器設定**
   - [`scripts/configure-gnome.sh`](scripts/configure-gnome.sh) 安裝並設定支援 GNOME 50 的 `touchpad-gesture-customization@coooolapps.com`，清空三指手勢並將系統手勢移至四指。
   - [`scripts/configure-chrome.sh`](scripts/configure-chrome.sh) 建立使用者層級 Chrome 啟動檔啟用雙指上下頁。

## 目錄結構

```text
.
├── install.sh                                  # 一鍵安裝全部元件（不需 sudo）
├── uninstall.sh                                # 一鍵完整還原
├── shim/
│   ├── enable_3fg_drag.c                       # LD_PRELOAD shim
│   ├── versions.map                            # GNU symbol version script (LIBINPUT_0.12.0)
│   └── Makefile
├── patches/
│   └── libinput-1.31.1-instant-3fg-drag.patch  # libinput 1.31.1 三指拖移即時化補丁
├── systemd/
│   └── 3fg-drag.conf.in                        # GNOME Shell systemd user drop-in 模板
└── scripts/
    ├── build-libinput.sh                       # 下載 libinput 1.31.1 + 本地 dev headers 並編譯
    ├── configure-gnome.sh                      # GNOME 觸控板設定與四指手勢擴充
    └── configure-chrome.sh                     # Chrome 兩指滑動上下頁設定
```

## 安裝與使用

```bash
./install.sh
```

若需要同時開啟自然捲動：

```bash
NATURAL_SCROLL=true ./install.sh
```

安裝完成後**登出再重新登入**即可生效。

### 驗證是否生效

```bash
journalctl --user -u org.gnome.Shell@ubuntu.service -b | grep enable-3fg-drag
# 預期輸出：
# [enable-3fg-drag] enabled 3-finger drag on "DELL07E6:00 06CB:76AF Touchpad" (status=0)
```

微調四指手勢方向或速度：

```bash
gnome-extensions prefs touchpad-gesture-customization@coooolapps.com
```

### 還原／移除

```bash
./uninstall.sh
```

接著登出再重新登入即可 100% 還原。

## 系統升級注意事項

- 一般小版本更新不影響運作。
- 若未來 Ubuntu 將 `libinput10` 升級到新的次版本（例如 `1.32+`），可調整 `LIBINPUT_VER` 並重跑 `./scripts/build-libinput.sh`（並檢查 `patches/` 是否需要更新）。
- 若未來 GNOME Mutter 原生支援三指拖移設定，執行 `./uninstall.sh` 即可乾淨退場。

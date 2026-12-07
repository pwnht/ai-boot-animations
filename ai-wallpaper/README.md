# AI Wallpaper（Windows 11 & Linux 跨平台动态壁纸 + 零闪现开机/解锁配乐动画）

本项目基于上游开源仓库 [wynneceles/ai-boot-animations](https://github.com/wynneceles/ai-boot-animations) 扩展而来，原样保留上游全部四套动画与 macOS/Windows 应用开屏工具，并补充了完整的 **Windows 11** 与 **Linux（X11 / i3 / 树莓派）** 系统级动态壁纸、锁屏同步、开机/解锁零闪现开屏动画与 4 套配乐。

## 效果演示视频（网页可直接播放）

每条演示均完整呈现 **Windows 11 锁屏 → PIN 解锁 → 零闪现开屏动画（含英文台词、音效、85% 侧链混音 BGM）→ 动态桌面任务栏无缝衔接**（离线版文件保存在 [demos/](demos/) 目录）：

### Gemini (`antigravity`) — 双剑少女 + 电子合成器 Drop 配乐

https://github.com/user-attachments/assets/c5c3b4d1-6d19-4baf-be6c-a180868e33fa

### Claude (`claude`) — 月下持剑少女 + 抖音原版配乐

https://github.com/user-attachments/assets/edc985b6-c80f-4df1-a0b7-811806a557a8

### GPT (`codex`) — 星空塔罗龙娘 + 《像缎子一样光滑》纯音乐

https://github.com/user-attachments/assets/85dd214f-c430-450c-a367-649e87b35e30

### DeepSeek (`deepseek` / `dsh`) — DSH 深海大肥鱼 2K60 动画 + 原片配乐

https://github.com/user-attachments/assets/b6f90ee4-7b51-4ac5-a918-e58b3a9f1178

| 主题 | 离线文件 |
| :--- | :--- |
| **Gemini (`antigravity`)** | [demos/antigravity.mp4](demos/antigravity.mp4)（34s） |
| **Claude (`claude`)** | [demos/claude.mp4](demos/claude.mp4)（31s） |
| **GPT (`codex`)** | [demos/codex.mp4](demos/codex.mp4)（29s） |
| **DeepSeek (`deepseek` / `dsh`)** | [demos/deepseek.mp4](demos/deepseek.mp4)（32s） |

## 核心特性

- **Windows 11 完整支持**（`windows/`）
  - 动态桌面壁纸（接入 Lively Wallpaper 硬链接主题库）+ Windows 11 原生锁屏图自动同步
  - 自研 C# 零闪现常驻守护进程（`AIWallpaperUnlockDaemon.exe`，安装时用系统内置 `.NET Framework csc.exe` 现场编译，无需安装 SDK）
  - 开机登录即播（通过任务计划程序 `AtLogOn` 即时触发，兼容 Windows 11 ARSO 后台预登录与冷启动直接登录），`Win+L` 锁屏后台预加载 `mpv`、解锁 `<15ms` 无闪现衔接
  - `mpv` 内嵌于 `WS_EX_TOOLWINDOW` 窗口并使用非独占 D3D11（`--vo=gpu --gpu-api=d3d11 --d3d11-flip=no`），**不触发 NVIDIA App / ShadowPlay 游戏显卡浮窗**，无需关闭全局显卡覆盖层
  - 实时侧链避让混音：英文台词开口时自动轻压背景音乐，4 套主题响度统一（默认 `BGM_VOLUME=85%`），任意时刻按 `Esc` / 空格 / 点击可跳过
  - 默认关闭 `Lively.scr` 空闲视频屏保，避免全屏/反作弊游戏挂机触发屏保卡死
- **Linux（X11 / i3 / 树莓派 5）完整支持**（`linux/`）
  - 静态桌面壁纸（`feh`）+ `kitty` 终端背景自动同步 + `xsecurelock` 动态硬件解码视频锁屏（树莓派 5 自动走 `drm-copy` + `x11egl` 硬件解码）
  - X11 零闪现幕布（`curtain.py`）+ 解锁全屏配乐开屏动画与 CLI/菜单切换

## 快速安装

### Windows 11

先克隆本仓库，再在 PowerShell 中进入 `ai-wallpaper\windows` 执行安装脚本：

```powershell
git clone https://github.com/pwnht/ai-boot-animations.git
cd ai-boot-animations\ai-wallpaper\windows
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

安装脚本会自动完成：检测/安装 Lively Wallpaper、编译 `AIWallpaperUnlockDaemon.exe`、从上游目录组装 4 套完整主题与配乐、注册全局命令 `ai-wallpaper`、创建桌面快捷方式「AI Wallpaper 切换器」、并注册 `AtLogOn` 登录守护任务。

- 如希望 DeepSeek 使用上游原版「深海弓手」而非 DSH 大肥鱼版本，可加参数：`.\install.ps1 -UseOriginalDeepSeek`
- 卸载：`powershell -ExecutionPolicy Bypass -File .\uninstall.ps1`

### Linux（X11 / i3 / 树莓派）

先安装依赖（Debian / Ubuntu / Raspberry Pi OS）：

```bash
sudo apt update && sudo apt install -y feh mpv xsecurelock python3-xlib
```

再执行安装脚本：

```bash
cd ai-boot-animations/ai-wallpaper/linux
./install.sh
```

- 如希望 DeepSeek 使用上游原版动画：`./install.sh --orig-deepseek`
- 卸载：`./uninstall.sh`

## 常用命令（Windows 与 Linux 一致）

| 命令 | 作用 |
| :--- | :--- |
| `ai-wallpaper list` | 列出全部 4 套主题及当前状态 |
| `ai-wallpaper set <theme>` | 同步切换壁纸与锁屏主题（支持 `antigravity` / `gemini`、`claude`、`codex` / `gpt`、`deepseek` / `dsh`） |
| `ai-wallpaper intro [theme]` | 立即全屏试播开屏动画与配乐（按 `Esc` / 空格 / 点击跳过） |
| `ai-wallpaper bgm <on\|off>` | 开关独立背景音乐混音 |
| `ai-wallpaper bgm-volume <0-100>` | 调节背景音乐音量占比（默认 `85`） |
| `ai-wallpaper intro-volume <0-100>` | 调节开屏总音量（默认 `80`） |
| `ai-wallpaper set-bgm <theme\|all> <音频>` | 替换为自定义背景音乐 |
| `ai-wallpaper unlock-intro <on\|off>` | 开关开机/解锁自动播放开屏动画 |
| `ai-wallpaper menu` | 打开交互式主题切换菜单 |
| `ai-wallpaper status` | 查看当前生效状态与守护进程 PID |

## 原创致谢与授权声明

- **上游项目与基础动画**：[wynneceles/ai-boot-animations](https://github.com/wynneceles/ai-boot-animations)（作者 `wynneceles` / 抖音 `Celeste_云中纤`）
  - 仓库代码遵循 [GPL-3.0](../LICENSE)；本目录全部新增 Windows / Linux 代码同样以 GPL-3.0 开源
  - `antigravity`、`claude`、`codex` 与上游 `deepseek` 动画文件均原样保留在仓库根目录对应 `assets/` 中，未做修改，遵循各目录 `assets/LICENSE.md`（`CC BY-NC-ND 4.0`：非商用、保留署名、禁止修改原动画再发布）
- **新增素材与配乐来源**（仅用于个人学习与非商用同人分享，版权归原作者所有，详见各主题 `SOURCE.txt` / `BGM-LICENSE.txt`）：
  - `deepseek`（DSH 深海大肥鱼 2K 动画与配乐）：抖音 `是小梓呀` — [视频 7700955539710299435](https://www.douyin.com/video/7700955539710299435)
  - `claude` 配乐：抖音 `Celeste_云中纤` — [视频 7709453807566833834](https://www.douyin.com/video/7709453807566833834)
  - `antigravity`（Gemini）配乐：抖音 `808疯狂冲浪` — [视频 7712393231157267746](https://www.douyin.com/video/7712393231157267746)
  - `codex`（GPT）配乐：`P&P Music` — 《像缎子一样光滑-Smooth as satin》，经抖音 `薄荷有电` [视频 7713115793609742202](https://www.douyin.com/video/7713115793609742202) 选用

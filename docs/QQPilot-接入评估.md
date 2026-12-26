# QQPilotLinux-Next + astrbot_plugin_qqpilot 接入评估

日期：2026-12-26  
状态：**调研结论（未改代码）**；两个仓库已下载到工程根目录 `QQPilotLinux-Next/`、`astrbot_plugin_qqpilot/`。

---

## 1. 结论（TL;DR）

**技术上可以接入**：QQPilotLinux-Next 是「纯视觉 + 窗口自动化」的 QQ 聊天机器人前端，不注入 QQ、不调用
OneBot；它把一个 OpenAI 兼容的 `/v1/chat/completions` 请求发给 `astrbot_plugin_qqpilot`（AstrBot 插件，
自带 HTTP 服务 + 平台适配器），AstrBot 的整条消息管线（人格/模型/插件/工具）照常工作，回复再被 QQPilot
读出来、粘贴、发送。

接入到本 App 需要补的东西不多但都是硬性依赖（均已实测）：

| 需要 | 现状 | 结论 |
|---|---|---|
| Node ≥ 22.19 | `/usr/bin/node` 是 18.19（太旧）；NeroNet 自带 node **v24.22.1** | 可用 NeroNet 的 node，或沿用 OpenQQ 的 Node 26 |
| `npm install` | 容器里没有 npm | 要补 npm（或离线 node_modules） |
| X11 socket 在 PRoot 下 | `/tmp/.X11-unix/X90` 文件列表看不到，但 `connect()` 成功（abstract 转换） | ✅ node 的 `net.connect(path)` 也 OK（实测） |
| 窗口列表（EWMH `_NET_CLIENT_LIST`） | **没有窗口管理器** → 属性不存在 | 需起一个 WM：**fluxbox**（已实测在 Xvfb 上 `_NET_CLIENT_LIST` 正常） |
| 截图 | QQPilot X11 只调 `maim`（无回退）；当前缺 | apt 装 `maim`（已实测 Xvfb 下可截图 24KB PNG） |
| 剪贴板 | `xclip` 缺（`xdotool` 已有） | apt 装 `xclip` |
| QQ 窗口 / 显示 | NeroNet 的 Xvfb `:90`（1280×800×24）+ LinuxQQ 即可；OpenQQ 的 `:1` 也行 | 用现成 display |
| AstrBot | v4.30.5，≥ 插件要求的 4.30.0 | ✅ |

**最大的注意点**：QQPilot 是替代「OneBot 协议端」的另一种接入（视觉自动化），**同一个 QQ 不能同时跑
NeroNet/OpenQQ 的 OneBot 桥**（它们会一起操作同一个 QQ）。合理用法：用 NeroNet 起 QQ 窗口并登录 → 停
NeroNet supervisor（**QQ/Xvfb 保留**，见 §20 的 stop 改造）→ 用 `DISPLAY=:90` 起 fluxbox + QQPilot。
反过来要回 OneBot 就停 QQPilot 再启 NeroNet。

---

## 2. 两个项目是什么

### 2.1 QQPilotLinux-Next（前端，MITNC 许可）

- GitHub：<https://github.com/QQPilotOrganization/QQPilotLinux-Next>；本地 `QQPilotLinux-Next/`（package v1.5.21）。
- TypeScript，`npm start` = `tsx src/main.ts`，Node `>=22.19`。
- 依赖：`x11`（纯 JS X11 + XTEST 指针）、`dbus-next`、`kimetra`、`pngjs`；开发依赖 `tsx`、`typescript`。
- 原理：扫 QQ 联系人列表的**红点**（图形差分/模板匹配）→ 点击会话 → 截图 + 框选复制聊天记录 →
  解析 `[time] / [username] / [content]` + 图片路径 → POST `/v1/chat/completions` → 从响应读
  `content`（可含 `images` / `audios` / `files`）→ 粘贴到 QQ 输入框 → Ctrl+Enter 发送 → 关闭会话。
- 配置：`config.ini`（默认 `./config.ini`，`--config <path>` 指定；`npm start -- --init` 生成）+ `system.txt`。
  本轮要改的：`server_url = http://127.0.0.1:7749/v1`、`api_key =`（插件未设 token 就留空）、
  `modelname` 随便填（插件原样回显）、`name`（机器人昵称）。
  `width` / `height` 默认 1285×720：需要改成适配我们 `:90` 的 1280×800 屏幕（或更小），
  `auto_position` 会尝试把 QQ 摆到左上角。
- 也有 `npm run web`（127.0.0.1:3210 设置页）和 `--check` / `--once --dry-run` 等命令行。
- 提供 `scripts/get_chat_name.sh --json`（OCR 聊天名）与 `scripts/UploadFiles.sh`（文件发送）两个可选辅助脚本
  （在 `qqpilot_dir` 指到仓库根目录时可被插件调用）。

### 2.2 astrbot_plugin_qqpilot（AstrBot 平台适配器插件，AGPL-3.0）

- GitHub：<https://github.com/QQPilotOrganization/astrbot_plugin_qqpilot>；本地 `astrbot_plugin_qqpilot/`（v1.0.0）。
- 要求 AstrBot **≥ 4.30.0**（我们是 4.30.5 ✅）。
- 安装：把目录放到 `AstrBot/data/plugins/astrbot_plugin_qqpilot/`，重载/重启 AstrBot。
- 还要在 AstrBot 的「消息平台」里**添加一个 QQPilot 平台实例并启用**（adapter 注册的 type = `qqpilot`，
  它不连接外部服务，只提供 AstrBot 的事件队列）。等价于在 `/root/AstrBot/data/cmd_config.json` 的
  `platform` 数组里加 `{"id": "qqpilot", "type": "qqpilot", "enable": true}`（现有 aiocqhttp 项结构同样）。
- 插件自己的设置：`AstrBot/data/config/astrbot_plugin_qqpilot_config.json`
  （默认 `server.host=127.0.0.1`、`server.port=7749`、`auth_token=""`、`max_body_mb=32` …）。
- 插件加载后起 HTTP 服务（默认 7749）：`POST /v1/chat/completions`（支持 stream）、`GET /health`。
- 消息去重（聊天记录指纹）、会话归类（`get_chat_name` OCR → 群名/联系人；否则历史重合推断）、
  回复合并（`[[NEXT]]` 分段）、图片/音频/文件返回。
- 限制：不支持主动消息；无真实 QQ 号（会话/用户 ID 由昵称或 OCR 标题哈希而来）；纯图片无文本的消息会被跳过。

---

## 3. 本机实测结果（2026-12-26，走 SSH 192.168.31.154:10022）

1. 起临时 `Xvfb :95 -screen 0 800x600x24` 后：
   - `ls /tmp/.X11-unix/` 看不到 X95（PRoot 下列表为空），但 Python `connect("/tmp/.X11-unix/X95")` **成功**，
     abstract `\0/tmp/.X11-unix/X95` 也成功；TCP 6095 拒绝（Xvfb 默认不监听 TCP）。
   - `node -e`（NeroNet 的 node v24.22.1）`net.connect("/tmp/.X11-unix/X95")` → **connect OK**。
     ⇒ node-x11 的路径连接在 PRoot 下可用，不需要改代码/不需要 TCP。
2. `DISPLAY=:95 fluxbox` 起来之后 `xprop -root` 能看到 `_NET_CLIENT_LIST` / `_NET_SUPPORTING_WM_CHECK`；
   开一个 xmessage 后 `_NET_CLIENT_LIST` 里出现了两个窗口 ⇒ **QQPilot 的 EWMH 窗口枚举可用**（前提是有 WM）。
3. `DISPLAY=:95 maim -u /tmp/t95.png` 成功（24KB PNG）⇒ 截屏工具可用（需 apt 安装 maim）。
4. 当前容器已装：Xvfb、xdotool、imagemagick(import)、xprop、x11vnc、websockify、xauth。
   缺：**xclip、maim、fluxbox、npm**（本轮我已 apt 装了 fluxbox/xclip/maim 做测试）。
   `/usr/bin/node` = 18.19.1（不满足 ≥22.19）；NeroNet 自带 `/root/NeroNet-2.3.3-…/node` = v24.22.1 ✅；当前没装 OpenQQ
   （它的 Node 26 也不在）。
5. AstrBot 4.30.5；`/root/AstrBot/data/cmd_config.json` 的 `platform` 目前只有
   `[{"id":"pre-config","type":"aiocqhttp","enable":true,"ws_reverse_host":"0.0.0.0","ws_reverse_port":6199,…}]`；
   `data/plugins`、`data/config` 目录当前不存在（清数据后 AstrBot 还没首次启动过）。
6. 测试结束后已清理临时 Xvfb :95 / fluxbox / xmessage。

---

## 4. 如果要接，建议的形态（设计草案，未实现）

### 4.1 环境管理新增「QQPilot」步骤（`isExtension: true`）

安装做的事（脚本 `qqpilot-install.sh`）：

1. `apt-get install -y --no-install-recommends xclip maim fluxbox`（也顺带补 `xdotool`）；
2. 下载 QQPilotLinux-Next（GitHub codeload tarball，钉 commit，走现有 ASTRBOT_GITHUB_PROXY 镜像逻辑）到
   `/root/QQPilotLinux-Next`；
3. Node 用 NeroNet 自带的 v24（或自装 Node ≥22.19）；**npm** 用 npm registry tarball/或 `apt npm` 取得后
   `npm install`（`npm install --omit=dev` 不够，`npm start` 用 `tsx` 属 devDependencies → 正常 `npm install`）；
4. 安装 `astrbot_plugin_qqpilot` 到 `/root/AstrBot/data/plugins/astrbot_plugin_qqpilot/`；
5. 写两处配置（不经过 WebUI，因为旧 WebView 打不开）：
   - `/root/AstrBot/data/config/astrbot_plugin_qqpilot_config.json`（server.host/port 等）；
   - 给 `cmd_config.json` 的 `platform` 数组补 `{"id":"qqpilot","type":"qqpilot","enable":true}`；
   - `/root/QQPilotLinux-Next/config.ini`：`server_url=http://127.0.0.1:7749/v1`、`modelname=…`、`api_key=`、
     `name=<QQ昵称>`、`width`/`height` 按 `:90` 的 1280×800 调（默认 1285×720 放不下，需实测）、`auto_position=true`；
6. 写 marker（`/root/.qqpilot-android/installed.json`），打印 `__QQPILOT_INSTALL_DONE__`。

### 4.2 启动 / 停止（新卡片 or NeroNet 卡片菜单）

前置：QQ 已登录且窗口在某个 X display 上（目前就是 NeroNet 的 `:90`）。

启动顺序（`qqpilot-start.sh`）：

1. 若 NeroNet supervisor 在跑 → 先停 It（只停 supervisor，QQ+Xvfb 保留）；
   若 OpenQQ node 在跑 → 停 OpenQQ（同样保留 display）。
2. `export DISPLAY=:90 XAUTHORITY=<NeroNet>/data/xvfb.auth`（或 OpenQQ 的 `:1`，`-ac` 无 auth）。
   ⚠️ `login_ubuntu` 用 `env -i`（只有 HOME/TERM/LANG/TZ/PATH），**DISPLAY 必须在脚本里自己 export**。
3. 没有 WM 就在该 display 上起 `fluxbox`（QQPilot 依赖 `_NET_CLIENT_LIST`）。
4. `cd /root/QQPilotLinux-Next && <node> node_modules/tsx/dist/cli.mjs src/main.ts --config config.ini`
   （nohup 后台 + 日志）。`npm start` 也行但要确保 PATH 里是 node ≥22.19（不要用 /usr/bin/node 18）。
5. 可选：`npm run web` → 3210 设置页，可作为一个 WebUI 标签。

停止：停 tsx/node 进程（脚本里 `pkill -f 'qqpilot'` 之类，注意别误伤 sshd/本脚本）。

### 4.3 AstrBot 侧

- 重启 AstrBot 让插件加载（AstrBot 会读 data/plugins）；插件启动其 HTTP（7749）。
  `/health` 应 `platform.available=true`（说明 qqpilot 平台实例已被识别启用）。
- 此时 AstrBot 的 aiocqhttp 平台实例还在配置里，但 NeroNet supervisor 已停 → 它会等反向 WS，不影响 QQPilot 事件。
- 「唤醒/人格/模型」沿用 AstrBot 现有配置。

### 4.4 需要确认/可能要调的点

- `config.ini` 的 `width/height` 与 QQ 窗口实际大小：QQPilot 内部按 2240×1260 基准做相对坐标缩放；
  要先在 `:90` 上 `--check` / `--once --dry-run` 看能不能正确找到窗口、读到聊天记录。
- QQ 窗口里的消息排版（气泡/字号等）是否在 LinuxQQ 3.2.35 上匹配 QQPilot 的预期（它是对 LinuxQQ 做的，
  但版本差异可能影响模板/框选）。
- XAUTHORITY：NeroNet 的 `data/xvfb.auth` 缺 `:90` 条目（2.3.3 的 bug，我们脚本会补）。
  QQPilot/node-x11 需要能过 X 认证；要么复用我们补好的 auth 文件，要么在起 fluxbox 前 `xauth add`。
- 与 [get_chat_name/UploadFiles] 辅助脚本的路径：插件 `qqpilot.qqpilot_dir=/root/QQPilotLinux-Next`；
  不需要可关掉（`use_get_chat_name` / `use_upload_files` = false）。
- 资源：`npm install`（含 esbuild/tsx 的 linux-arm64 二进制）要下几十 MB、QQPilot 运行是 tsx 解释执行
  （比编译版本慢一点但可接受）；第一次 `npm install` 需要网络。

---

## 5. 风险 / 限制

- **不能与 NeroNet/OpenQQ 的 OneBot 桥同时跑**（同一个 QQ 被两个「客户端」操作，会互相打断）。
  需要「模式」概念：OneBot 模式（现在）↔ QQPilot 视觉模式。
- QQPilot 需要 QQ 窗口**可见且在前台**；依赖红点/像素匹配 → 换字号/主题/缩放/窗口尺寸可能导致坐标失效；
  分辨率与 `config.ini` 的 `width/height` 要匹配。
- 无主动消息；无真实 QQ 号（会话/用户 ID 是哈希/OCR 标题）；群聊会话归类依赖 `get_chat_name` 的 OCR 质量。
- 许可证：
  - QQPilotLinux-Next：**MIT + NO CLAUDE（MITNC-1.0）**（非标准）；再分发需带版权/许可与 Section 2 文本；
    其数据集 CC-BY-NC-4.0（非商业）。我们建议同 OpenQQ 一样**运行时从 GitHub 下载、不打包进 APK**，
    并在 THIRD_PARTY_NOTICES/许可页写明来源与许可。
  - astrbot_plugin_qqpilot：**AGPL-3.0**（若直接打包进 APK 需注意 AGPL 义务；运行时安装 + 注来源更稳）。
- 上游是活跃项目（近几天还在改），接口/配置可能变；钉版本/commit 更稳。
- 纯视觉方案对 QQ 客户端版本敏感（LinuxQQ 3.2.35 与作者测试版本可能不同）。

---

## 6. 下一步（等正式版稳定后）

1. 在 `:90` 的 QQ 窗口上跑 `--check` / `--once --dry-run`，验证窗口枚举、红点、截图、复制、点按是否 OK；
2. 装 npm + `npm install`，看 arm64 依赖是否装好、`tsx` 能不能跑；
3. 装插件、写配置、重启 AstrBot，看 `/health`；
4. 真实一条私聊消息全链路（我们只对 3794665782 做测试）；
5. 再决定 UI：环境管理新增「QQPilot」步骤、QQPilot 卡片/菜单、模式切换（OneBot ↔ QQPilot）。

# NeroNet 接入评估（替代 OpenQQ）

> 评估对象：NeroNet 2.1.2（`RinkaSK/NeroNet`），本仓库当前 QQ 接入为 OpenQQ（上游已删库）。
> 工作区内的验证样本：`NeroNet-2.1.2-linux-arm64.tar.gz`、`NeroNet-2.1.2-linux-arm64-with-node.tar.gz`、
> `NeroNet-2.1.2-linux-x64.tar.gz`、`NeroNet-2.1.1-linux-arm64-with-node.tar.gz`、源码目录 `NeroNet/`（v2.1.2）。

## 0. 结论

**可以接入，不需要改 NeroNet 的核心。** 它的 Linux 实现方式（`LD_PRELOAD` 注入 + 预编译识别器）与 OpenQQ 在同一个
proot 容器里能跑通的机制一致，QQ 版本也正好对得上（见 2.2）。

主要工作量在本仓库这一侧（安装脚本、控制器、UI、配置联动），预计 **MVP 3–5 天 / 完整替换 1.5–2 周**（单人）。

唯一硬阻塞是 **NeroNet 拒绝以 root 运行**，而本 App 的 proot 会话是 `proot -0`（fake root，`id -u` 恒为 0）。
有三条解法，建议先花半天做第 5 节的 spike：优先「给 QQ 会话换一个 proot 假身份（`-i`）」，其次
「`-0` 会话里 setpriv 降权」，最后才「打补丁去 root 检查」。

| 维度 | 结论 |
|---|---|
| 架构匹配 | ✅ 手机 arm64 ↔ 官方 `linux-arm64` 包（已核对两个 native 与 node 都是 AArch64 ELF） |
| glibc | ✅ 最高要求 GLIBC_2.35，容器是 Ubuntu noble（2.39） |
| QQ 版本 | ✅ App 装的 `3.2.35-54395 arm64` 正是 NeroNet 在 ARM64 上完整测过的版本 |
| Node | ⚠️ 官方要求 24；App 现有 26.13.1，脚本只告警不拦截（可另装 24 求稳） |
| 注入机制 | ✅ 与 OpenQQ 相同的 `LD_PRELOAD`（proot 用 `PROOT_LOADER`，不抢 `LD_PRELOAD`） |
| 图形/扫码 | ✅ 复用现有 Xvfb + x11vnc + noVNC 栈 |
| AstrBot 联动 | ✅ 同样是 aiocqhttp 反向 WS，`integrations/astrbot/connect-astrbot.sh` 直接写 `cmd_config.json` |
| 许可证 | ⚠️ PolyForm Noncommercial 1.0.0，native 只给二进制；非商业可用，需附许可与 Required Notice |
| root 限制 | ❌ 硬拦截；用「非 root 的 proot 假身份」会话即可绕过（见 3.1） |
| 自校验 | ⚠️ 启动前按 `SHA256SUMS.txt` 校验包内全部文件，打补丁会失败（见 3.2） |

## 1. 本 App 现有接入方式（改造基准）

```
Flutter App ──libproot.so──▶ Ubuntu noble aarch64 rootfs（root 身份）
   ├─ /root/AstrBot        uv + AstrBot（WebUI 6185，aiocqhttp 6199）
   └─ /root/OpenQQ         Node 26 + Linux QQ 3.2.35 + OpenQQ（WebUI 17860，反向 WS → 6199）
                             └─ Xvfb :1 + fluxbox + x11vnc 5900 + noVNC 6080
```

关键落点（改造时按这些下刀）：

| 位置 | 作用 |
|---|---|
| `assets/openqq-install.sh` | 装 Node 26、装 `QQ_3.2.35_261103_arm64_01.deb`、`git clone` OpenQQ 并构建，写 `/root/.openqq-android/installed.json` 标记 |
| `assets/openqq-start.sh` / `openqq-node-start.sh` | 起 Xvfb/VNC，然后 `node ... --config openqq.json --web-port 17860` |
| `assets/openqq-display-start.sh` | 显示与 VNC 栈（**可直接复用**，与 QQ 侧无关） |
| `assets/openqq-stop.sh` / `openqq-vnc-*.sh` | 停进程；proot 会话间 PID 不稳定，靠 `pkill -f` |
| `lib/ui/controllers/openqq_controller.dart` | 21 KB：`install/start/stop/startVnc/stopVnc/syncAstrBotConfig` + 状态轮询 + token 同步 |
| `lib/ui/pages/launcher/launcher_page.dart` | `_EnvStep` 环境步骤（`base/uv/napcat/openqq/astrbot/opencode`），`_hasOpenQQ()` 读 installed.json |
| `lib/core/config/service_ports.dart` | 6185 / 6199 / 6099 / 4096 端口常量与设置项 |
| `lib/ui/pages/webview/webview_page.dart` | 通用 WebView，指向 `ServicePorts.dashboardUrl` 等 |
| `assets/cmd_config.json` | AstrBot 初始配置（含 aiocqhttp 段），安装时拷进 `AstrBot/data` |

结论：现有结构是「一个 QQ 接入后端 = 一组 assets 脚本 + 一个 Controller + 一个环境步骤 + 一处 WebView 入口」，
NeroNet 完全可以按同样的形状插进去，不需要动 AstrBot 那一侧。

## 2. NeroNet 侧事实核对（已实测本机样本）

### 2.1 发行包内容（linux-arm64，无 Node 版 5 MB）

```
start.sh / stop.sh / diagnostics.sh          → scripts/start-neronet.sh 等
app/index.mjs        1.6 MB  单文件应用（Node 24 运行）
app/silk.wasm        0.2 MB  语音 SILK 编解码
native/neronet_live_binding.so     2.0 MB  AArch64 ELF —— 注入 QQ 进程的组件（LD_PRELOAD）
native/neronet_native_locator       7.0 MB  AArch64 ELF —— Capstone 反汇编定位 QQ 内部结构
native/native-manifest.json + licenses/     组件校验清单与 Capstone 许可
integrations/astrbot/…    一步接入 AstrBot 的 sh/mjs（写两侧配置）
SHA256SUMS.txt            整包逐文件校验和，启动前强制核对
```

带 Node 版多一个 `node`（AArch64，117 MB 解压后），压缩包 47 MB。

### 2.2 运行要求 vs 容器现状

| 要求 | NeroNet | 本容器 | 判定 |
|---|---|---|---|
| 架构 | x86_64 / aarch64 | aarch64 | ✅ |
| glibc | ≥ 2.35 | noble = 2.39 | ✅ |
| QQ | 官方 Linux QQ，同架构 | `3.2.35-54395 arm64`（`assets/openqq-install.sh:14-16`） | ✅ 正是其 ARM64 测试版本 |
| Node | 24（25+ 只告警） | 26.13.1（`openqq-install.sh:12`） | ⚠️ 能跑，建议并存装 24 |
| 图形 | 桌面或 Xvfb | Xvfb :1 + x11vnc + noVNC | ✅ 直接复用 |
| 身份 | **禁止 root** | 全部 root | ❌ 见第 3 节 |
| QQ 启动方式 | 由 NeroNet 启动（已在运行的会重启一次） | 现有脚本自己拉 QQ | 改造：交给 NeroNet |
| 并发 | 一个 Linux 用户一个机器人 QQ | 单账号 | ✅ 契合 |

### 2.3 与 AstrBot 的接口

与现状同构，都是 **NeroNet 主动连 AstrBot 的 aiocqhttp 反向 WS**：

```
QQ ⇄ NeroNet ──反向 WS──▶ AstrBot aiocqhttp ws://127.0.0.1:6199/ws （同一 Bearer token，array 格式）
```

`integrations/astrbot/connect-astrbot.sh --astrbot-data <AstrBot/data>` 会同时：
- 在 NeroNet 侧加一个名为 `astrbot` 的 WS 客户端；
- 在 AstrBot 的 `cmd_config.json` 写入 `aiocqhttp` 平台 `neronet`，只监听 `127.0.0.1:6199`；
- 两侧用同一个随机 token，改前自动 `.bak-astrbot-<时间>` 备份。

也就是说 App 现有 `_syncOpenQQConfig()` 那套 token 同步逻辑，语义可以整体搬到 NeroNet（只是目标文件从
`/root/OpenQQ/config/openqq.json` 变成 `/root/NeroNet/data/config/onebot_<机器人QQ>.json`）。

### 2.4 功能覆盖（相对 OpenQQ）

- 已实现：消息收发（文本/图/语音/视频/文件/合并转发）、撤回、戳一戳、表情回应、历史消息、已读、收藏表情、
  QQ 空间（仅自己可见发）、群管理/群公告/群文件、好友与加群申请、凭据读取、自定义动作。
- 未实现：QQ 空间评论点赞、相册与黑名单、`mface`/`markdown` 段、把 `poke` 当消息段发。
- 需要手动开启的动作组：群管理、群文件、申请处理、群公告、网页凭据（默认关闭，UI「动作权限」里勾）。
- README/文档明确：不做长时间稳定性测试；账号被挤下线后需人工扫码。

对「QQ 机器人 + AstrBot」这个主场景，覆盖度 ≥ OpenQQ，管理界面还更完整（状态页、动作调试、日志、诊断包）。

## 3. 三个关键风险

### 3.1 root 限制（唯一硬阻塞）

`scripts/start-neronet.sh` 开头：

```bash
[ "$(id -u)" != 0 ] || fail '请不要以 root 身份运行 NeroNet 和 QQ。'
```

proot 的 fake-root 让容器里 `id -u` 恒为 0，所以现在直接跑必然退出。

**为什么不能简单 setpriv 降权**：`app/index.mjs` 里有多处 `process.getuid()` 参与的一致性校验，例如

```js
fs.statSync(`/proc/${pid}`).uid === process.getuid()        // 认领自己的 QQ 进程
if (st.uid !== process.getuid()) throw Error("NERONET_LINUX_RUN_DIRECTORY_INVALID")
```

在 `-0` 会话里，PRoot 把「宿主 App 的 uid」统一翻译成 0。若只在会话内 `setpriv` 改成 1000，
`getuid()` 变 1000 但 `stat()` 仍按 `-0` 的映射报 0 → 上面两条校验直接失败（找不到自己启动的 QQ、
运行目录被判非法）。所以要么整段会话换身份，要么就别改身份。

**方案 A（首选）：给 QQ/NeroNet 会话一个非 root 的 PRoot 假身份**

App 现在只有一种会话：`proot -0 -r $UBUNTU_PATH …`（`lib/core/constants/scripts.dart:498-515`）。
把 `-0` 换成 `-i 1000:1000`（PRoot 的 fake identity）即可让整段会话 `id -u` 返回 1000，
且**所有文件在 guest 里也显示为 1000:1000**，与 `getuid()` 一致，NeroNet 的校验全部通过。

```sh
# 该会话内：/opt/QQ 可读、文件归属一致、内核权限仍由宿主 App uid 决定（写入不会真的被拒）
$BIN/proot -i 1000:1000 -r "$UBUNTU_PATH" --link2symlink … /usr/bin/env -i HOME=/root … 
```

- 优点：**零补丁**，`SHA256SUMS.txt` 校验照过，升级不受影响；改动只是 `scripts.dart` 里把 `-0`
  参数化（约 10 行，读一个 `PROOT_FAKE_ID` 环境变量）。
- 注意：这个会话里 `id -u` 是 1000，`apt install` 之类会抱怨非 root；所以**只用于跑 NeroNet + QQ**，
  安装类操作仍走现有的 `-0` 会话。
- 待真机确认：`-i` 与 `--link2symlink` 组合可用、`stat /proc/<pid>` 的 uid 翻译一致（见第 5 节）。

**方案 B（次选）：`-0` 会话内 setpriv 降权**

```bash
useradd -m -u 1000 -s /bin/bash neko
setpriv --reuid=neko --regid=neko --init-groups -- env HOME=/home/neko DISPLAY=:1 \
  /home/neko/NeroNet/start.sh
```

- 只有在实测「`setpriv` 后 `stat` 也报 1000」时才可用；否则会撞上上面那两条校验。
- 附带要处理：`/opt/QQ` 可读、`data/` 与 `~/.cache` 归属、VNC 仍以 root 跑在共享 `:1`（`-ac` 无鉴权，现状即如此）。

**方案 C（兜底）：打补丁去掉 root 检查**

```bash
sed -i "/请不要以 root 身份运行/d" "$NERONET/scripts/start-neronet.sh"
# 同时更新 SHA256SUMS.txt 里对应那行，否则 app/index.mjs check 会拒绝启动
```

- 代价：每次升级 NeroNet 都要重打，且违反上游的明确建议；QQ 侧还得加 `qqArguments: ["--no-sandbox"]`
  （部署配置支持该字段，OpenQQ 现在也用 `OPENQQ_QQ_NO_SANDBOX=1`）。
- 风险：native 组件在 root 下的行为未知，上游不给源码无法排查。

> 判断依据：`app/index.mjs check` 强制核对整包 SHA256（`scripts/test-neronet.sh` 每次启动前都会调用），
> 所以方案 C 必须同步改 `SHA256SUMS.txt`，这也是我更推荐方案 A 的原因。

### 3.2 版本绑定与闭源性

- `native/` 只给编译产物（PolyForm 允许，但不可审计），QQ 升级后若识别不了，App 侧无法自行修，只能等上游。
  缓解：App 里把 QQ 版本固定（现在是 3.2.35，正好在其测试范围内），并提供「NeroNet 版本 + QQ 版本」组合白名单。
- 启动前完整校验包文件 → 从 GitHub Release 下载后先跑 `scripts/test-neronet.sh` 再启动，可早失败早提示。

### 3.3 许可证

- NeroNet：**PolyForm Noncommercial 1.0.0** —— 可修改/再分发，仅限非商业；再分发需附全文并保留
  `Required Notice: Copyright 2026 NeroNet 项目组`。native 组件同样受该许可约束。
- 与本仓库 BSD-3-Clause 混合后：App 仍是 BSD，但**分发 NeroNet 部分要遵守其许可**；若将来要商业化，
  这块必须去掉或另行授权。
- 落地建议：默认**运行时下载**（与现在 OpenQQ 一致，不进 APK），仓库里补
  `LICENSES/PolyForm-Noncommercial-1.0.0.txt` + `THIRD_PARTY_NOTICES.md` 条目 + 应用内「开源许可」页；
  若确实需要离线自带，把 5 MB 的 no-node 包放进 assets 时必须一并带 LICENSE 与 Notice。

## 4. 改造清单（按依赖顺序）

### 4.1 新增 assets 脚本（4 个，~300 行）

| 脚本 | 职责 |
|---|---|
| `neronet-install.sh` | 下载 `NeroNet-<ver>-linux-arm64.tar.gz`（走 App 既有 GitHub 代理），解压到 `/root/NeroNet`；`scripts/test-neronet.sh` 校验；写部署配置与 `installed.json` 标记（与 OpenQQ 同款标记机制） |
| `neronet-start.sh` | 起 Xvfb/VNC（复用 `openqq-display-start.sh` 那套）→ 在**非 root 假身份会话**里启动 `start.sh --profile … --home …`；轮询 `http://127.0.0.1:5100/status` 等 ready |
| `neronet-stop.sh` | `stop.sh`（QQ 保留）+ `pkill -f` 兜底 |
| `neronet-link-astrbot.sh` | 调 `integrations/astrbot/connect-astrbot.sh --astrbot-data /root/AstrBot/data`，并把结果回显给 UI |

> 非 root 会话的落地方式：`lib/core/constants/scripts.dart` 里新增一个入口脚本（或给现有入口加
> `PROOT_FAKE_ID` 参数），把 `-0` 换成 `-i 1000:1000`。安装类步骤继续用 `-0` 会话。

部署配置（`docs/deployment.example.json` 的形状）：

```json
{
  "schema": 1, "mode": "portable",
  "qqExecutable": "/opt/QQ/qq",
  "installRoot": "/root", "homeRoot": "/root",
  "qqArguments": ["--no-sandbox"],
  "restartRunningQQ": true,
  "managementHosts": ["127.0.0.1", "::1", "localhost"]
}
```

### 4.2 Dart 侧（新增 ~700 行，改动 ~150 行）

1. `lib/ui/controllers/neronet_controller.dart`：照 `openqq_controller.dart` 的形状实现
   `install / start / stop / startVnc / stopVnc / syncAstrBotConfig`，状态来源换成
   `5100/status`（`waitingForLogin`、`qqPid`、`ready`），WebUI 端口 5099，一次启动密码用
   `NERONET_WEBUI_BOOTSTRAP_PASSWORD` 注入，自动填进 WebView。
2. `lib/ui/pages/launcher/launcher_page.dart`：加 `_EnvStep(id: 'neronet', …)`，`_hasNeroNet()` 读
   `/root/NeroNet/data/config/onebot_*.json` 或 installed.json；OpenQQ 步骤在旧装用户下保留、新装用户隐藏。
3. `lib/core/config/service_ports.dart`：加 `neronetWebUiPort = 5099`、`neronetStatusPort = 5100`、
   `neronetOneBotWsPort = 3001`（可配置，避免与 6199 冲突）。
4. `lib/ui/pages/webview/webview_page.dart` + 主页卡片：加「NeroNet 管理」入口。
5. i18n（`lib/l10n/*.arb`）与 `THIRD_PARTY_NOTICES.md` / 应用内许可页。

### 4.3 迁移与共存

- **不能与 OpenQQ 同时跑**：一个 QQ 实例只能被一个注入库接管，且 NeroNet 会重启 QQ。
  策略：检测到 OpenQQ 已装 → 提示「切换后端」，切换时 `openqq-stop.sh` 后不再启动 QQ。
- 老用户已装 OpenQQ 但要继续用：保留现有脚本不动，仅新增后端选项，默认新后端。
- 数据不迁移：登录态在 QQ 自身（`~/.config/QQ`），NeroNet 自己的 `data/` 从空开始（消息库不同源）。

## 5. 第 0 步：真机 spike（半天，决定走 A / B / C）

先拿一个**非 root 身份的 proot 会话**做验证（对应方案 A）。App 里所有会话都走同一个 `-0` 入口，
真机验证时用同样的参数手敲一遍，只把 `-0` 换成 `-i 1000:1000`：

```bash
# 0) 变量与现有会话一致；$BIN / $UBUNTU_PATH 从 App 的环境管理页或终端 env 里抄
BIN=…; UBUNTU_PATH=…; export PROOT_LOADER=$BIN/loader LD_LIBRARY_PATH=$BIN PROOT_TMP_DIR=…

# 1) 方案 A 的生死线：假身份会话里 uid 与 stat 是否一致
$BIN/proot -i 1000:1000 -r "$UBUNTU_PATH" --link2symlink -b /dev -b /proc -b /sys \
  -w /root /usr/bin/env -i HOME=/root PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  sh -c 'id -u; ls -ldn /root /opt/QQ; stat -c "%u %n" /proc/self'   # 期望全是 1000

# 2) 该会话里能否跑起 Linux QQ（复用 App 已装的 deb 与 Xvfb :1）
… sh -c 'DISPLAY=:1 /opt/QQ/qq --no-sandbox &'   # 期望 noVNC 里出现 QQ 登录窗

# 3) NeroNet 自校验 + 启动（包解到 /root/NeroNet，node 指向任意 24.x 或现有 26）
… sh -c 'cd /root/NeroNet && scripts/test-neronet.sh'      # 期望“文件校验通过”
… sh -c 'cd /root/NeroNet && DISPLAY=:1 ./start.sh'        # 期望 ready 且 5099 管理界面可开

# 4) 只有 1) 不一致时才试方案 B（setpriv），再不行才方案 C（打补丁 + 改 SHA256SUMS.txt）
```

判定表：

| 结果 | 结论 |
|---|---|
| 1) 全是 1000，2)/3) 正常 | 走方案 A（`scripts.dart` 参数化 proot 身份），进入 4.1 实现 |
| 1) `id -u`=1000 但 `stat` 报 0 | 方案 A 不可用 → 试方案 B（`-0` 会话内 setpriv） |
| 1) 直接 `id -u`=0 | `-i` 不被支持 → 方案 C（打补丁 + 改 SHA256SUMS） |
| 2) QQ 起不来 | 先排查 `--no-sandbox`/Xvfb；仍不行则本方案不可行 |
| 3) 卡在 binding/识别 | 注入在 proot 下不可用 → 需上游支持，暂缓 |

## 6. 工作量与节奏

| 阶段 | 内容 | 估算 |
|---|---|---|
| P0 | 第 5 节 spike（真机） | 0.5 天 |
| P1 | 安装/启动/停止脚本 + 能在 noVNC 里扫码登录、NeroNet 管理界面可打开 | 1–2 天 |
| P2 | Controller + 环境步骤 + 主页卡片 + 状态轮询（登录态、ready、错误提示） | 1–2 天 |
| P3 | AstrBot 一键联动（token 同步、`/help` 通）| 0.5–1 天 |
| P4 | 迁移流程、许可证、i18n、诊断页接入、老用户兼容 | 1–2 天 |
| P5 | 真机稳定性回归（息屏/后台、掉线重连、杀进程恢复、QQ 退出重登） | 2–3 天 |

MVP（P0–P3）≈ **3–5 天**；可发布版本（含 P4–P5）≈ **1.5–2 周**。

## 7. 建议

1. **先 spike 再动手**：方案 A 与 B 的代码量差很多（A 零补丁，B 每次升级都要重打），值得先花半天确认。
2. **默认运行时下载，不塞进 APK**：47 MB 的 with-node 包会把现有 89 MB 的 APK 顶到 130 MB+；
   容器里已有 Node，优先 `linux-arm64.tar.gz`（5 MB），并按需并存装 Node 24。
3. **保留 OpenQQ 代码不动**：老用户继续可用；新装用户默认 NeroNet。等 P5 验证通过后再考虑裁剪。
4. **固定 QQ 版本组合**：`QQ 3.2.35 ⇄ NeroNet 2.1.2` 是目前唯一被上游测过的 ARM64 组合，写进版本白名单，
   升级任一侧时提示风险。
5. **许可先落地**：不管走下载还是内置，先把 `LICENSES/` 与 `THIRD_PARTY_NOTICES.md` 补齐，避免发布后再补。

## 9. 真机验证结果（2026-12-05，OnePlus 6 / Android 10 / Magisk）

### 9.1 结论

**方案 A（`proot -i 1000:1000`）可用，但 NeroNet 需要 2 处 PRoot 兼容补丁**，否则卡在"认领 QQ 进程"。

| 验证项 | 结果 | 证据 |
|---|---|---|
| `proot -i 1000:1000` 让 `id -u`=1000 | ✅ | `uid=1000 gid=1000`，`/`、`/root`、`/opt/QQ` 的 stat 都是 `1000:1000` |
| 包完整性 + native 校验 | ✅ | `{"passed":true,"files":132,"nativeBuildMatched":true}` |
| root 拦截 | ✅ 已绕过 | 该会话下 `start.sh` 不再报"请不要以 root 身份" |
| QQ 版本识别（Capstone 反汇编） | ✅ | `qqBuild: 3.2.35-54395` |
| 注入组件加载 | ✅ | `/proc/<qq>/maps` 里有 `neronet_live_binding.so` 的 r-xp/r--p/rw-p 段 |
| 组件 ↔ supervisor 握手 | ❌→✅（打补丁后） | 补丁前 `component-not-loaded` 循环重启；补丁后 `waiting: NERONET_WAITING_FOR_LOGIN_SESSION` |
| 进入"等待扫码"状态 | ✅ | `NeroNet 已启动。状态：还没有就绪：正在等待 QQ 完成登录。` |
| 管理界面 / 状态页 / VNC | ✅ | 5099、5100 可访问；`websockify --web=/usr/share/novnc/` 时 6080 返回 200；5900 回 `RFB 003.008` |
| 实际登录 + OneBot + AstrBot | ⏳ 待扫码后验证 | 需要第二台设备扫码 |

### 9.2 根因（PRoot 的两个假象）

`app/index.mjs` 用两个 `/proc` 事实来认领自己启动的 QQ 进程，在 PRoot 里都是假象：

1. **`/proc/<pid>` 的 uid 不翻译**：PRoot 的 fake identity 只翻译文件系统 stat，
   guest 里 `getuid()`=1000，而 `/proc/<pid>` 仍是宿主 uid(0)，
   于是 `own(pid) = statSync('/proc/pid').uid === getuid()` 恒为 false。
2. **`/proc/<pid>/maps` 里是宿主路径**：形如
   `/data/data/<pkg>/files/usr/var/lib/proot-distro/installed-rootfs/ubuntu/root/.../neronet_live_binding.so`，
   而 `mapsFile()` 拿它和 guest 路径比较，永远不相等 → 组件被归类为 `foreign`
   → 记 `otherBuildLoaded` → 重启 QQ → 最终 `NERONET_QQ_RESTART_LIMIT`。

> 顺带排除了两个猜测：① PRoot 不翻译 unix socket 路径，实测 guest 路径 94 字节可 bind、114 字节失败，
> 就是普通 108 字节上限，与 `NERONET_NATIVE_ENDPOINT_INVALID` 无关；② setpriv 在本容器不可用
> （`setresgid failed: Operation not permitted`），所以"会话内降权"这条路是死的。

### 9.3 补丁

[`scripts/neronet-proot-patch.mjs`](../scripts/neronet-proot-patch.mjs)，幂等，只改两个函数并同步
`SHA256SUMS.txt`（NeroNet 启动前会校验整包 SHA256，所以必须同步）：

1. `own(pid)`：`NERONET_PROOT_COMPAT=1` 时跳过 uid 比较（后续仍有 exe / cmdline / isMain 过滤）。
2. `mapsFile(pid, file)`：新增 `neronetProotGuestPath()`，按 `NERONET_PROOT_ROOTFS` 前缀把 maps 里的
   宿主路径还原成 guest 路径后再比较。

调用方式：

```sh
node neronet-proot-patch.mjs <NeroNet 目录>          # 应用补丁 + 更新校验和
NERONET_PROOT_ROOTFS=/data/data/<pkg>/files/usr/var/lib/proot-distro/installed-rootfs/ubuntu \
NERONET_PROOT_COMPAT=1 ./start.sh --profile ... --home ...
```

保留 `NERONET_PROOT_COMPAT` 作为开关，未设置时行为与原版完全一致（上游若加了 proot 兼容可以直接关掉）。

### 9.4 App 侧已落地的实验通道

- `lib/core/constants/scripts.dart`：`login_ubuntu` 的 `-0` 参数化为 `${PROOT_ID_ARGS:--0}`
- `HomeController.runNeroNetSpike()` + 设置页「NeroNet 接入验证（实验）+ 非 root 会话」
- `assets/neronet-spike.sh`：容器内跑「身份 → socket 路径 → 包校验 → 打补丁 → 启动 → 抓诊断」，
  报告与 `qq-output.log`/`supervisor-metadata.jsonl` 自动拷回
  `/sdcard/Android/data/<pkg>/files/Download/`
- `assets/neronet-proot-patch.mjs`：上面那个补丁（App 侧复制进 rootfs）

### 9.5 待验证（下一步）

1. 扫码登录后：`5100/status` 应变成 ready，`5099` 管理界面可进，OneBot 3000/3001 起来。
2. AstrBot 联动：`integrations/astrbot/connect-astrbot.sh --astrbot-data /root/AstrBot/data`。
3. 息屏/后台、杀进程恢复、QQ 退出重登等稳定性回归。
4. Node 26（当前容器）→ 是否需要并存 Node 24（上游只测过 24）。

## 11. 登录之后的新阻塞：原生组件注册消息接收失败

2026-12-05 11:00 前后实测：扫码登录成功、QQ 稳定在线，但 NeroNet 在**登录瞬间**报

```
componentRefused: NERONET_PUSH_REGISTRATION_FAILED   action: restart-qq
（上游语义：「在 QQ 里注册消息接收没有成功」，建议重启 QQ）
```

三次重启（每次 QQ 都自动重新登录）后仍失败 → `NERONET_NATIVE_CLOSED` → standby。

后续再试（QQ 已持久登录）反而更早失败在
`waiting: NERONET_WRAPPER_NOT_LOADED stage=module`：自动登录让 QQ 很快加载 `wrapper.node`，
组件来不及 hook，就一直等。上游相关错误码有两类，正好对应两种时机：

- `NERONET_LIVE_PROVIDER_WRAPPER_IS_NOT_ALREADY_LOADED`（wrapper 已加载，不是可接入时机）
- `NERONET_WRAPPER_NOT_LOADED`（没看到 wrapper 加载）

判断：

- JS 侧（进程认领、路径比较）已经用补丁解决，**问题在闭源的 `neronet_live_binding.so` 内部**：
  它在 PRoot（全程 ptrace 模拟）下注册 QQ 的消息接收通道失败。
- 这不是配置问题：`NERONET_PUSH_REGISTRATION_FAILED` 没有可调参数，重启 QQ 是上游唯一建议且无效。
- 需要上游修（提供 proot/非标准环境支持），或换不受 ptrace 影响的运行方式。

可行的后续方向（按投入排序）：

| 方向 | 说明 | 代价 |
|---|---|---|
| A. 给上游提 issue + 诊断包 | 用 `scripts/diagnostics-neronet.sh` 导出，附本补丁与上面的错误码序列 | 低 |
| B. 有 root 的设备改 `chroot` 跑 rootfs | 绕开 ptrace，注入行为与普通 Linux 一致 | 中；只对已 root 设备有效 |
| C. 等上游 proot 兼容 | 上游若加兼容开关，本补丁可退化为纯配置 | 不可控 |
| D. 继续用 OpenQQ | 上游删库，仅存量安装可用，新装无法 clone | 高（不可持续） |

> 结论更新：**「NeroNet 能否在 proot 里跑」这件事，目前答案是「能跑到登录、但收发消息不行」**。
> 在拿到上游修复之前，不建议按第 4 节做完整 App 集成。

### 11.1 方案 B（chroot）在本机不可行

试过：这台设备的 Magisk 30.7 给出的 `su` 是**无 capabilities 的 uid 0**：

```
uid=0(root) ... context=u:r:magisk:s0
CapEff: 0000000000000000        CapBnd: 0000000000000080
```

因此：读不到 `/data/data`（无 `CAP_DAC_OVERRIDE`）、`mount --bind` 失败（无 `CAP_SYS_ADMIN`）、
`chroot` 需要的 `CAP_SYS_CHROOT` 也没有、`unshare -m` 直接 `Operation not permitted`。
即**没有 capability 的 root 只等于 uid 0，无法搭 chroot 环境**。

### 11.2 清缓存 / 持久登录后重试的结果

- 清掉 `~/.cache/NeroNet` 与 `data/run/*`、杀掉残留 supervisor 与 QQ，用 REUSE+RESTART 重新接入；
- 结果与之前一致：`NERONET_NATIVE_CLOSED`，3 次重启后 standby；
- 说明不是缓存/登录时序的偶发问题。

### 11.3 给上游的报告

已按 issue 格式整理：[`docs/NeroNet-upstream-issue.md`](NeroNet-upstream-issue.md)，
含环境、两处补丁代码、失败序列、已排除假设与 5 个具体问题。

## 10. 验证怎么做（脚本已就绪）

验证脚本：[`scripts/neronet-spike.sh`](../scripts/neronet-spike.sh)。它在容器里跑完「身份 / 包校验 / 启动」三段，
把结论写进 `/sdcard/Download/neronet-spike-<时间>.txt`，全程不改动 OpenQQ、AstrBot 配置和 QQ 数据。

### 准备

1. `NeroNet-2.1.2-linux-arm64.tar.gz`（5 MB，不带 Node 的那个）复制到手机 `Download` 目录
   （脚本找不到时会尝试从 GitHub Release 下载）。
2. `scripts/neronet-spike.sh` 也复制到 `Download`（CRLF 会自愈）。

### 方式一：不需要重新打包（先试这个）

App →「终端」→ 新建一个系统终端标签（`+`）→ 输入：

```sh
bash /sdcard/Download/neronet-spike.sh
```

### 方式二：用 App 的入口（需要重新打包 APK）

设置 → **NeroNet 接入验证（实验）** → 选「当前会话」或「非 root 会话」
（后者用 `PROOT_ID_ARGS="-i 1000:1000"` 起会话，对应方案 A）。

### 报告怎么读

| 报告里的 `RESULT:` | 含义 | 下一步 |
|---|---|---|
| `RESULT_START_OK` | 已在可用身份下启动到 ready | 直接进入 4.1 实现 |
| `RESULT_B_OK` | setpriv 降权后 uid/stat 一致，自校验通过 | 走方案 B（零补丁，脚本里用 `setpriv` 拉起） |
| `RESULT_NEED_I` | 自校验通过但本会话降权不可用 | 走方案 A：用「非 root 会话」重跑，仍需改 `scripts.dart` 参数 |
| `RESULT_CURRENT` / `RESULT_NO_PACKAGE` / `RESULT_BAD_PACKAGE` | 环境或包有问题 | 把报告发回，按里面的 `-> exit` 定位 |

报告里同时记录了这几件关键事实，便于判断后续风险：
`stat /proc/self` 的 uid、`setpriv` 三个 stat 结果、`test-neronet.sh` 的输出、
`start.sh` 尾部日志、`5100/status` JSON、`5099` 的 HTTP 码、以及 QQ 进程是否被拉起。

## 12. 停用决定（2026-12-05，风险事件）

**结论：NeroNet 在这台设备上彻底停用，App 里不再保留任何入口或资产。**

### 12.1 风险事件

扫码登录后，QQ 弹出提示：

> 设备存在外挂或其他软件影响 QQ 正常使用

「设备管理」里显示最后登录 **今天 10:57**。时间线对照：

| 时间 | 发生了什么 |
|---|---|
| 10:46–10:53 | NeroNet 首次接入：注入 `neronet_live_binding.so`、hook `wrapper.node`，因 `NERONET_PUSH_REGISTRATION_FAILED` **在 1 小时内强制重启 QQ 3 次** |
| 10:51–10:52 | 用户扫码登录（就是 10:57 那条记录的登录上下文） |
| 11:03–11:05 | 清缓存后再次接入，又**强制重启 QQ 3 次** |
| 12:00+ | 改用 OpenQQ（CAMUNVS fork），QQ 进程内只有 `openqq-bootstrap.so`，`neronet` 映射数为 0 |
| 14:00 | QQ 正常在线：`get_login_info` = 1692860991，`get_status` = online/good |

判断：QQ 风控针对的是「客户端被注入/修改」这类行为本身，不会区分具体项目；但 **NeroNet 是唯一会强制重启 QQ、并直接 hook `wrapper.node`（闭源 `.so`）的组件**，
且两次共 6 次重启都发生在登录前后，时间点与风控提示高度吻合。OpenQQ 的 bootstrap 是该 App 长期使用的方案（用户此前测试通过 v0.5.0），本次运行期间进程内也没有 NeroNet 的任何映射。

### 12.2 已执行的清理

- 进程：`index.mjs supervisor` / NeroNet 相关进程全部结束
- 容器内：`/root/NeroNet-spike`（17M，含 `data/`、绑定缓存、部署配置）、`~/.cache/NeroNet`、`/root/neronet-*.mjs|.sh` 已删除
- 手机 Download：`NeroNet-2.1.2-*.tar.gz`、`neronet-spike*.sh`、诊断 jsonl/log 已删除
- App：设置页「NeroNet 接入验证（实验）」入口、`runNeroNetSpike()`、`assets/neronet-spike.sh`、`assets/neronet-proot-patch.mjs` 已移除
- 保留：本文件、`scripts/neronet-spike.sh`、`scripts/neronet-proot-patch.mjs`、`docs/NeroNet-upstream-issue.md`（用于复现与跟进上游，不随 APK 分发）

### 12.3 后续规则

1. 该 QQ 号不再用于任何注入类桥接的**试验**；若要继续测试，请用小号
2. 登录态保持期间不要再手动/自动重启 QQ
3. 关注 QQ 安全中心（手机QQ → 设置 → 账号安全 → 设备管理 / aq.qq.com）的风险解除流程
4. 若上游修复 proot 兼容（issue #21），重启用前先在小号上验证，并避免"强制重启 QQ"这类行为
## 13. 2.2.2 PRoot 支持复测（2026-12-10）

**结论：2.2.2 把「启动 / 注入」这条路打通了，但 native 运行时在 PRoot 下仍无法保持连接，
所以暂时不能作为 OpenQQ 的替代方案接入 App。**

### 13.1 环境

- 包：`NeroNet-2.2.2-linux-arm64-with-node`（51 MB）
- 容器：Ubuntu 24.04 / `proot -0`（fake root）/ Android 10 / 手机 OnePlus 6
- QQ：`/opt/QQ/qq` 3.2.35-54395（OpenQQ 装的同一份）
- 额外安装：`xdotool`、`zbar-tools`、`qrencode`（Xvfb / convert / node / libasound 已有）

### 13.2 这次通过的部分（2.1.2 时全部不通）

| 项 | 结果 |
|---|---|
| `under_proot()` | `TracerPid` → `comm=proot` ✅，root 拒绝未误触发 |
| `own(pid)` | `id -u=0` 与 `/proc/<pid>` uid 一致 → 天然为真，**不再需要 JS 补丁** |
| maps 匹配 | 2.2.2 改成 inode+device 匹配，PRoot 路径不翻译也不影响 |
| 虚拟显示 | 自动起 `Xvfb :90`，QQ 登录窗正常渲染（截图确认） |
| QQ 启动 | 自动追加 `--no-sandbox`，主进程 + zygote 稳定 |
| 注入 | QQ 内 `neronet_live_binding.so` 4 段映射、`wrapper.node` 4 段映射、`LD_PRELOAD` 正确 |
| WebUI | `5099` 200、`5100` 200 |

### 13.3 仍然失败的部分

```
reason=component-not-loaded → action=restart-qq ×3
→ NERONET_QQ_RESTART_LIMIT（standby）
另一次运行： reason=NERONET_NATIVE_CLOSED → standbyQQExited
```

- 状态机循环：`正在接入 QQ → 正在等待 QQ 完成登录 → 与 QQ 的连接中断，正在恢复`
- 从未到达 ready；OneBot `3000/3001` 始终未监听，`data/run` 为空
- 登录前那一轮就把 3 次重启额度耗尽；**登录成功后再跑 `./start.sh` 仍是同一循环**

### 13.4 已排除的因素

- 会话失效（QQ 提示「用户身份已失效」）→ 重新登录成功后症状不变
- 双 supervisor 冲突（提示「另一个文件夹里的组件」）→ `stop.sh` + 杀 QQ + 全新 `start.sh` 后复现
- **包路径过长**（unix socket 108 上限）→ 移到 `/root/nn` 短路径后症状不变
- 登录时机 → 用 `xdotool` 每 4 秒点登录按钮（覆盖每次重启后的窗口），仍 `NERONET_NATIVE_CLOSED`

### 13.5 判断

PRoot 下 native host ↔ supervisor 的 IPC 在 QQ 进程里保持不住（`NERONET_NATIVE_CLOSED`）。
上游 `docs/PROOT.md` 写明「只在安卓 14 模拟器（4 GB）上完整测试过」，本机是 Android 10 + 本 App
自带的 proot，属于其测试矩阵之外。**在拿到上游修复前，不做 App 内的 NeroNet 接入入口。**

### 13.6 现场

- 包保留在 `/root/nn`（未删除，方便后续复测）
- NeroNet / QQ 进程均已停止；OpenQQ 未启动
- 诊断：`/root/nn/data/supervisor-metadata.jsonl`、`/root/nn/data/logs/neronet-2026-12-10.log`

## 14. 2.3.3 复测通过 + App 内接入（2026-12-25）

### 14.1 结论

**NeroNet 2.3.3 的 PRoot 支持在本机能跑通**：QQ → NeroNet → OneBot → AstrBot 全链路已实测。
App 里已增加 NeroNet 的安装 / 启动 / 停止 / WebUI / 对接 AstrBot 入口（与 OpenQQ 并列）。

### 14.2 2.2.2 → 2.3.3 的关键变化

- 2.2.2 的 `component-not-loaded → restart-qq ×3 → NERONET_QQ_RESTART_LIMIT` 循环；
  2.3.3 改成**未登录时只等待、不重启**（`NERONET_WAITING_FOR_LOGIN_SESSION stage=login`）。
- 2.3.3 新增 `tracedByPRoot()` / `detached-from-proot` 处理与更新的 native 库。
- 实测：`TracerPid` → `proot`、`own()`（uid 0 匹配）、inode maps 匹配、自动 `Xvfb :90`、
  自动 `--no-sandbox`、`neronet_live_binding.so` 注入映射均正常。**不需要任何 JS 补丁。**

### 14.3 联调时踩到的坑（已修 / 规避）

| 现象 | 原因 | 处理 |
|---|---|---|
| 「对接 AstrBot」后 NeroNet 没重启起来 | `stop()` 异步（onCommandExit 才把 running 置 false），3 秒后 `start()` 见 running 仍 true 直接 return | 等 `running/stopping` 都变 false 再 start |
| 重启后 QQ 回登录窗、状态「等待 QQ 完成登录」 | `~/.config/QQ` 会话失效 | VNC / WebUI 扫码或点「登录」重新登一次 |
| 出现两个 QQ 进程，登录的不是 NeroNet 等的那只 | stop 只停 supervisor（QQ/Xvfb 仍在），再次 start 又拉了一只 QQ | `neronet-stop.sh` 改成完整停止（同时 pkill QQ / Xvfb :90），下次 start 只留一只 |
| x11vnc 报 `XOpenDisplay(":90") failed: Authorization required` | NeroNet 生成的 `data/xvfb.auth` 只有 `unix:0`/`unix:91` 条目，缺 `:90` | `xauth -f data/xvfb.auth add localhost/unix:90 MIT-MAGIC-COOKIE-1 <同一 cookie>` 后 x11vnc 正常；VNC 用 5901 / noVNC 6081 |
| gh-proxy 下载 48MB 只有 ~12KB/s | 镜像对该文件限速 | 安装脚本依次尝试镜像，`--speed-time 15 --speed-limit 80000` 自动换到快镜像（实测 gh.monlor.com ~1MB/s、gh.dpik.top、gh.geekertao.top） |

### 14.4 App 内入口（APK 31 起）

- **主页 NeroNet 卡片**（OpenQQ 下方）：状态 `QQ <uid> · 已登录/未启动`，按钮「启动 NeroNet / 停止」「打开 WebUI」，
  「⋯」菜单：刷新状态、打开 NeroNet WebUI、复制 WebUI 地址、**对接 AstrBot**。
- **环境管理**：新增 `NeroNet` 步骤（`assets/neronet-install.sh`），走 `ASTRBOT_GITHUB_PROXY` 加速镜像，
  下载 `NeroNet-2.3.3-linux-arm64-with-node.tar.gz` 到 `/root/NeroNet-2.3.3-linux-arm64-with-node`，
  补齐依赖（xvfb / xdotool / imagemagick / zbar-tools / qrencode / libasound2t64），写 `/root/.neronet-android/installed.json`。
- **WebUI 靶点**：`neronet-webui` → `http://127.0.0.1:5099`。
- **对接 AstrBot**：读 `/root/AstrBot/data/cmd_config.json` 的 aiocqhttp `ws_reverse_token` / 端口，
  把 `ws://127.0.0.1:<port>/ws` 写进 NeroNet 的 `data/config/onebot_<uin>.json` → `networks.wsClients`（name=astrbot），
  然后重启 NeroNet。成功后 AstrBot 日志出现 `aiocqhttp(OneBot v11) 适配器已连接`。

### 14.5 实测结果

- `gatewayStarted:true, epoch:1, pid:23100`
- OneBot HTTP 3000 `get_login_info` → `{"user_id":1692860991,"nickname":"龙涎香"}`
- AstrBot：`13:53:10.924 [aiocqhttp…] aiocqhttp(OneBot v11) 适配器已连接。`
- 发消息测试：`send_private_msg` → `3794665782`，`message_id: 1109051285`（仅授权目标）
- WebUI 5099、OneBot WS 3001 正常

## 15. App 内改进：临时密码、登录画面（noVNC）、切换框架清理（APK 32 / 33）

### 15.1 临时密码显示

- **NeroNet**：卡片「⋯ → 显示 WebUI 临时密码」→ 读 `data/webui-initial-password.txt`；
  弹窗里可「复制密码」。首次登录并改密后该文件被 NeroNet 删除，此时提示文件不存在并给出路径。
- **AstrBot**：卡片「⋯ → 显示初始密码」→ 用已有的控制台抓取（`Initial username:` / `Initial password:`），
  抓不到时提示到终端（AstrBot 控制台）查看。
- 背景：系统 WebView 81 太旧，AstrBot/NeroNet 的配置页面在 App 内打不开 → 用户改用系统浏览器，需要能看到密码。

### 15.2 NeroNet 登录画面（noVNC）

- 新增 `assets/neronet-vnc-start.sh` / `neronet-vnc-stop.sh`：
  - Xvfb `:90` → `x11vnc -rfbport 5901` → `websockify --web=/usr/share/novnc 6081`
  - noVNC 地址：`http://127.0.0.1:6081/vnc.html?autoconnect=true`
- NeroNet 卡片第二按钮改为「登录画面」（原「打开 WebUI」移到 ⋯ 菜单里），
  点了之后切到 WebUI 标签栏的 **「NeroNet 登录」** 标签；WebUI 标签栏同时保留 **「NeroNet」**（5099）标签。
- 两个坑（已修）：
  1. `data/xvfb.auth` 缺 `:90` 条目 → x11vnc 报 `Authorization required`；
     脚本用已有 cookie 自动 `xauth add localhost/unix:90`。
  2. 判断 Xvfb 不能用 `[ -S /tmp/.X11-unix/X90 ]`：PRoot 下各 proot 会话的 `/tmp` 视图不同、
     X 走 abstract socket，socket 文件在命令标签里看不到 → 改用 `pgrep -f "Xvfb :90"`，
     并等最多 40 秒（start 在 5099 一开就返回，此时 Xvfb 可能还没起来）。

### 15.3 切换框架清理残留注入

- OpenQQ 用 `openqq-bootstrap.so`，NeroNet 用 `neronet_live_binding.so`；切换时旧 QQ 不退出会带着旧注入。
- 启动 NeroNet（`neronet-start.sh` + `NeroNetController._stopOtherFramework`）：
  先停 OpenQQ（Dart 侧 `openQQ.stop()` 并等它停完），脚本再 `pkill node src/main.mjs`、`pkill /opt/QQ/qq`、`pkill Xvfb :1`。
- 启动 OpenQQ（`openqq-start.sh` + `OpenQQController.start`）：先停 NeroNet（`neroNet.stop()` 等它停完），
  脚本再 `pkill supervisor`、`pkill /opt/QQ/qq`、`pkill Xvfb :90`。
- `neronet-stop.sh` 现在同时结束 QQ 与 Xvfb :90（完整停止）。

### 15.4 实测（APK 33）

- 安装 → 启动 AstrBot（6185=200）→ 启动 NeroNet（5099=200）→ 点「登录画面」→ 2 秒后 6081 HTTP 200，
  WebUI 的「NeroNet 登录」标签加载出 noVNC 画面。
- 重装 APK 后 QQ 会回到登录窗（会话过期）→ 在「NeroNet 登录」标签里点登录 / 扫码即可。

## 16. APK 34：许可页加 NeroNet、图标换新、aria2 下载、文案调整

- **许可**：`LICENSES/NeroNet-LICENSE.txt`（English）/ `LICENSES/NeroNet-LICENSE.zh-CN.md`（中文，以中文版为准，来自 2.3.3 发行包，
  文件哈希与本地一致）。许可页新增「NeroNet（独立组件，非开源）」段落并展示两份全文；`THIRD_PARTY_NOTICES.md` 新增第 3 节并重排。
  NeroNet License v2.2.2 **不是开源许可**：仅允许透明、学习和非商业自行部署。
- **图标**：按用户更新的 `newLogo.png` 重新生成全部 mipmap（含 round，Pillow 脚本生成）。
- **aria2**：`neronet-install.sh` 下载 48MB 发行包时优先 `aria2c -x8 -s8 -k1M --lowest-speed-limit=80K`，
  未安装则 `apt` 装 `aria2`；不可用退回 curl。`aria2` 失败会落到下一个镜像。
- **文案**：「更新频繁，建议定期重装」从 OpenQQ 环境步骤描述移到 NeroNet 步骤描述。

## 17. APK 38：NeroNet 安装脚本同时确保 LinuxQQ 已安装

- 之前只有 `openqq-install.sh` 会装 LinuxQQ；单独安装 NeroNet（清空数据后不走 OpenQQ）时容器里没有 QQ，NeroNet 等不到 QQ。
- `neronet-install.sh` 现在加入与 OpenQQ 相同的 LinuxQQ 安装逻辑（固定版本 3.2.35-54395 / `QQ_3.2.35_261103_arm64_01.deb`，
  `dpkg-deb` 校验 arch/package/version、直连失败走 `im.qq.com` 签名 URL、本地 deb 候选，
  apt 补 `libnss3 libgbm1 libnspr4 libasound2t64`，`apt-get install --allow-downgrades`）。
- `ensure_linuxqq` 在 `is_installed` 分支**之前**调用：已装 NeroNet 但缺 QQ 的情况下，点「重装 NeroNet」也会补装 QQ
  （脚本仍会打印 `__NERONET_ALREADY_INSTALLED__` + `__NERONET_INSTALL_DONE__`）。
- 环境管理 NeroNet 步骤描述改为「下载并安装 NeroNet 与 LinuxQQ（PRoot 实验支持，需要 QQ 已登录；更新频繁，建议定期重装）」。

## 18. APK 39：隐私政策同步新名字 / NeroNet / 非官方声明

- `assets/privacy_policy.md`（首次启动 PrivacyAgreePage 与 设置→隐私政策 共用）整份更新：
  - 名字改「非官方 AstrBot 安卓 App · Na2Cr2O7 版（NeroNet 版）」，日期 2026/12/25，获取渠道链接改为本仓库；
  - 顶部「非官方声明」：对 NeroNet 的二次打包属非官方、与 RinkaSK 项目组无关、未获认可或安全保证；非商业；不捆绑 QQ 安装包；
  - 第三方组件补 NeroNet（默认适配器，非开源许可）、LinuxQQ（腾讯官方渠道下载）、下载源说明；
  - 前台服务/WebView/权限/网络请求/数据清单等表述从「OpenQQ」改为「NeroNet / OpenQQ」。

## 19. APK 40：NeroNet 按钮/自动显示密码；uv 0.14 在 PRoot 下失效的修复

### 19.1 NeroNet 卡片按钮交换
- 卡片第二按钮由「登录画面」改为「**打开 WebUI**」（点击会走下面的自动显示密码流程）；「登录画面」移到 ⋯ 菜单。
- WebUI 标签栏顺序：`NeroNet`（5099）在前，`NeroNet 登录`（noVNC 6081）在后。

### 19.2 打开 WebUI 自动显示临时密码
- `_openNeroNetWebUi()`：`readInitialPassword()` 有值（`webui-initial-password.txt` 还在）→ 先弹「NeroNet WebUI 临时密码」对话框（可复制），关闭后再切到 WebUI 标签；改过密码后文件不存在 → 直接打开。
- `_openAstrBotWebUi()`：`initialAstrBotPassword` 存在且尚未完成首次登录 → 先弹「AstrBot 临时密码」对话框。

### 19.3 AstrBot 装不上：uv 0.14.0 的 `.l2s` 缓存与 PRoot 不兼容
- 现象：`uv sync` 在构建 `aiocqhttp==1.4.4`（sdist）时报
  `Failed to copy to .../builds-v0/.tmpXXXX/lib/python3.12/site-packages/_distutils_hack/.l2s.__init__.py0001`
  → `failed to copy file from .../archive-v0/.../.l2s.__init__.py0001 ... No such file or directory (os error 2)`。
- 原因：uv **0.14.0（2026-12-17 发布）** 把缓存改为内容寻址，缓存文件变成 `.l2s.*` 符号链接布局；在 Android/PRoot 下
  `linkat` 或 `copy` 这些条目失败（上游同类报告：OpenMinis#7、hermes-agent#157180）。换 UV_CACHE_DIR 也一样失败，
  `rm -rf ~/.cache/uv` 还会在这些条目上报 `Operation not permitted`。重装 AstrBot 不会降级 uv，所以无效。
- 修复（`assets/astrbot-installer-bootstrap.sh`）：
  - 新增 `UV_PIN_VERSION=0.13.5`（可用 `ASTRBOT_UV_VERSION` 覆盖）。
  - `fast_uv` 先下载 GitHub release 的 `uv-aarch64-unknown-linux-gnu.tar.gz`（走已配置/自动的 GitHub 代理）解压到 `~/.local/bin`；失败才退回官方 install.sh。
  - `--run` 时调用 `ensure_uv_compatible`：发现 `uv --version` ≥ 0.14 → 下载 0.13.5 覆盖并 `UV_CACHE_DIR=$HOME/.cache/uv-0.13.5`（统一避开 0.14 的缓存布局）。下载失败不会阻断。
- 设备实测：`uv --version` = 0.14.0；`/root/.cache/uv/files-v0/**` 全是指向已删除 `.tmp5W6Rb7/...` 的悬空链接；`rm -rf` 报 EPERM。
  手动 `curl -LsSf https://astral.sh/uv/0.13.5/install.sh | sh` 在本机网络下卡住；改用 GitHub 镜像下载 tarball 可下（15.1MB，约 200KB/s）。

## 20. APK 41：x11vnc 登录画面常驻（不自动关）

- 原因：OpenQQ 的 `autoStopVnc`（默认 true）在检测到登录成功 3 秒后调用 `stopVnc()` → 杀掉 x11vnc。
  NeroNet 也可能掉线，需要随时在 noVNC 里看 QQ 窗口重新登录。
- 改动：
  - 删除 `autoStopVnc` 机制（默认值 / 定时器 / 菜单「登录后自动关闭画面」）；登录成功后不再自动关 x11vnc。
  - `openqq-stop.sh` 只停 OpenQQ（node src/main.mjs 等），不再杀 QQ / Xvfb / x11vnc / websockify。
  - `neronet-stop.sh` 改回只停 supervisor（不再 pkill QQ / Xvfb :90）。
  - `neronet-start.sh` 在 5099 就绪后自动执行 `/root/neronet-vnc-start.sh`（起 x11vnc+websockify），掉线重启后不需要再手点「登录画面」。
  - 两个控制器的 `stop()` 都先 `_copyAssetsToUbuntu()`，确保新脚本生效。
- 手动「停止登录画面」(⋯ 菜单) 仍可显式停止 x11vnc。

## 21. APK 42：NeroNet 安装依赖补 x11vnc / noVNC / websockify / xauth

- 清空数据后只装 NeroNet（不装 OpenQQ）时容器里没有 x11vnc/websockify/novnc → 点「登录画面」报
  `nohup: failed to run command 'x11vnc': No such file or directory`（实测）。
- `neronet-install.sh` 的 `ensure_deps` 现在补装：x11vnc、websockify、novnc、xauth（与 openqq-install 一致）。
- 实测（SSH）：apt 装好后 `bash /root/neronet-vnc-start.sh` → x11vnc(5901)+websockify(6081) 起、6081 OPEN；
  `chrononet-stop.sh` 后 Xvfb :90 / QQ / x11vnc / websockify 都在（5099 关、6081 开）；
  `neronet-start.sh` 重启后自动重起 VNC（新 x11vnc pid），5099+6081 均 OPEN。

## 22. APK 43：环境管理 → 扩展应用：SSH 服务器（安装 + 启动）

- 新增 `_EnvStep('sshd', 'SSH 服务器', '安装并启动 SSH（openssh-server）；需先在终端 passwd root 设置密码', isExtension: true)`，排在 OpenCode 之后（属于 skip(4) 的「扩展应用」分组）。
- `HomeController.installSshd()`：把 `assets/sshd-install.sh` 拷到 /root，起命令标签（onDoneMarker `__SSHD_INSTALL_DONE__`）跑 `login_ubuntu bash /root/sshd-install.sh`。
- `assets/sshd-install.sh`：缺 openssh-server 则 apt 装；幂等向 `/etc/ssh/sshd_config` 追加
  `Port 10022` / `PermitRootLogin yes` / `PasswordAuthentication yes`；`ssh-keygen -A`；重启 `/usr/sbin/sshd -p 10022`；
  打印 `ssh root@<IP> -p 10022`；用 `passwd -S root` 检查密码状态，未设密码则提示「先在终端运行 passwd root」（**脚本不设置密码**）。
- 环境状态：`_hasSshd()`（/usr/sbin/sshd + /etc/ssh/sshd_config 存在）→ 已安装显示绿勾/「重装」。
- 设备实测状态：`/etc/ssh/sshd_config` 末尾已有用户加的 `Port 10022`、`PermitRootLogin yes`；`passwd -S root` → `P`（已设密码）。

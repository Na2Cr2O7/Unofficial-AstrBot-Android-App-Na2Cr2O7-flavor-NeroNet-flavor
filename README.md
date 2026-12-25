# 🫧 非官方 AstrBot 安卓 App · Na2Cr2O7 版（NeroNet 版）

> ⚠️ **非官方声明（Unofficial）**
> 本发行版是社区个人对 **[NeroNet](https://github.com/RinkaSK/NeroNet)** 的二次打包发行，属于**非官方**版本，
> 与 NeroNet 项目组（GitHub：RinkaSK）无关，未获其认可，也不由其提供安全保证。
> NeroNet 官方仓库：<https://github.com/RinkaSK/NeroNet>
> 本发行版仅限**非商业用途**，不收取任何费用；**不捆绑 QQ 安装包**。
> 完整说明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)、下方「许可证说明」与 NeroNet 许可协议全文。

---

> **界面（Material 3）**：界面改为 **Material 3**（Flutter 原生实现），不再使用背景图 + 毛玻璃那套外观。
> 外观设置只保留两项：**主题色**（点选色板）和 **使用系统强调色**（Android 12+ 动态取色，旧系统回落主题色）。
> 终端底色改为 `#0C0C0C`，图标同步更新。
> **2026-12-05 更新（打开这段前请先知道）**：原来的 `feijx3/OpenQQ` 已被清空成“空仓库壳”，
> 仓库 HEAD 里全是 0 字节文件，`git clone --depth 1` 拿不到任何可构建的源码。
> 现在安装脚本改为从 **`CAMUNVS/OpenQQ`**（同源 AGPL fork，功能更多）按固定 commit
> `c0306d14d78729ef85544a3a4cb42ef7f4a188d3` 下载 `https://codeload.github.com/CAMUNVS/OpenQQ/tar.gz/<commit>`，
> 失败才退回 `git clone`，并在最后校验 `src/main.mjs` / `package.json` 非空。

## 🙏 致谢
感谢以下开源项目为本 App 提供基础支持：
 - [**AstrBot-Android-App**](https://github.com/zz6zz666/AstrBot-Android-App)：原版AstrBot项目
  - [**AstrBot-Bubble-Android-App**](https://github.com/MuFengDR/AstrBot-Bubble-Android-App)：原版AstrBot 泡泡版 项目
 - [**Code LFA**](https://github.com/nightmare-space/code_lfa)：提供安卓端 Ubuntu 容器环境
 - [**AstrBot**](https://docs.astrbot.app/)：强大的多平台聊天机器人框架
 - [**NeroNet**](https://github.com/RinkaSK/NeroNet): 推荐的 QQ 接入方案
 - [**CAMUNVS/OpenQQ**](https://github.com/CAMUNVS/OpenQQ)：可选的 QQ 接入方案
 - ~~[**OpenQQ**](https://github.com/OpenQQ/OpenQQ)：当前 QQ 接入方案~~**删库了**
 - ~~[**NapCatQQ**](https://napneko.github.io/guide/napcat)：旧版 QQ 接入方案~~ **删库了,代码保留用于兼容，入口已隐藏**

## 🫧 关于本发行版（非官方声明与合规）

**非官方二次发行**：本发行版对 [NeroNet](https://github.com/RinkaSK/NeroNet) 进行二次打包后公开发布，
NeroNet 官方仓库：<https://github.com/RinkaSK/NeroNet>。

- 只用于非商业用途，不收取任何费用
- NeroNet 的 Native 组件原样取自官方发行包，未作修改；不修改 NeroNet 程序文件
- 不使用 NeroNet 官方标识（Logo）与角色形象作为本发行版的名称、图标或宣传（软件内原有标识随软件原样保留）
- 不捆绑 QQ 安装包（QQ 由安装脚本在运行时从官方地址下载）
- 附带 NeroNet 许可协议全文（见下方「许可证说明」），并保留其版权、署名和其他声明

本发行版符合 [NeroNet 许可协议](LICENSES/NeroNet-LICENSE.zh-CN.md) 第 4.2 节「社区非商业发行」条款。

**在手机上可完整运行的 QQ 机器人。**

只需要两部安卓手机，安装 App，等待应用启动完成，扫码登录 QQ，填入大模型密钥，就能让这个 QQ 号“活”起来。
>非常遗憾目前尚无在一台手机上扫码完成登录QQ的方法。~~但是你可以试试镜子+分屏~~

你可以用它：
- 让你和你的朋友们，都可以在 QQ 上和机器人账号一对一智能聊天
- 加入 QQ 群，与广大群友们一起互动；甚至借助庞大的 AstrBot 社区插件，实现各种有意思的功能
- 接入你喜欢的大语言模型（如 GPT、Deepseek、Gemini 等），让这个 QQ 账号拥有强大的对话能力

最关键的是：**这一切，不需要电脑、不需要懂命令行、不需要配置服务器。**


---

<p align="center">App 本体以 BSD-3-Clause 开源、且免费；NeroNet 是单独的非开源组件，按其许可使用。

---

## 🛠️ 使用前必读：完整操作指南与注意事项

### 🌐 网络要求

 - `首次启动`必须在 **网络通畅的环境** 下进行  
 - 推荐使用 **家用 Wi-Fi 或手机 5G 流量**  
 - ❌ 避免使用校园网、公司内网、公共 Wi-Fi 等限速或受限网络，可能导致资源下载失败  

---

## 📲 **立即体验**  

下载release里面的最新安装包


### 🔧 初始化注意事项（请逐条阅读，以避免初始化失败）

1. **首次启动环境安装**  
 - 主页->环境管理 依次安装“基础命令”、“uv”、“NeroNet”、“AstrBot”
 - 安装完成，点击刷新，图标右下显示绿色勾则安装成功

2. **强烈建议人工监视终端输出**  
 - 虽然过程自动化并可后台自动运行，但**强烈建议**在首次启动时切入**终端日志**页面，持续观察安装进度。  
 - 这样可以第一时间发现网络阻塞、下载失败等问题，避免长时间等待无果。

3. **OpenQQ 安装可能耗时较长**  
 - OpenQQ 会安装 Node 26、指定版本 Linux QQ、**g++/cmake/ninja 等编译工具**。Node 直接使用 nodejs.org 的 linux-arm64 压缩包，不再依赖 nvm/GitHub 安装脚本。首次安装时间较长，且对网络稳定性要求高。  
 - 若发现卡住或报错，可**直接关闭 App 再次启动**，系统会从中断处继续安装。

4. **安装中断可自动恢复**  
 - ✨ 新增稳健性优化：AstrBot 的代码仓库克隆已改为“原子操作”，避免因网络中断导致文件损坏。  
 - 初始化失败后重启，大部分情况下系统将自动恢复进程，大幅降低安装损坏风险。

5. **极端情况处理方式**  
 - 若多次重启仍无法完成初始化，可能是系统包损坏。  
 - 此时需进入手机设置 → 应用管理 → 找到 AstrBot App → **清除应用数据** → 重新启动。

6. **特例警告**  
 - 终端输出显示正在**安装系统软件包**（而非 uv、OpenQQ 等资源下载）时，请务必避免操作中断！！
 - 若终端出现如下提示：  
 `dpkg was interrupted, you must manually run 'dpkg --configure -a' to correct the problem`， 这表明系统软件包配置中断。虽然你可以按提示尝试修复，但建议你：
 **立即清除应用数据并重新初始化**。
    >修复的话大概10个小时以上吧~

1. **关于前台与息屏运行的说明**  
 - ✅ **首次初始化期间**：虽然理论上支持息屏、切换后台，但强烈建议**保持屏幕常亮**并**人工监视日志输出**，以便快速排查问题。  
 - ✅ **初始化完成后**：机器人可稳定在后台运行，息屏、切换 App 均不影响服务，只要保证通知栏**常驻通知**不被关闭即可。

### 🔄 登录与配置流程

完成初始化后，请按以下步骤操作：

1. **允许通知权限**  
 - 启动后 App 会请求通知权限，**必须点击“允许”**。  
 - ❌ 若拒绝，机器人将无法在后台持续运行。

2. **先启动 AstrBot**  
 - 主页点击“启动 AstrBot”，等待 WebUI 可以打开。  
 - OpenQQ 启动前会检查 AstrBot 是否已运行，并自动同步 aiocqhttp token。

3. **启动 NeroNet / OpenQQ 并扫码**  
 - 主页点击“启动 NeroNet / 启动 OpenQQ”，再点“登录画面”。  
 - 使用你手机上的 QQ 扫码登录；登录成功后卡片会显示账号，登录画面默认自动关闭。  
    >非常遗憾目前尚无在一台手机上扫码完成登录QQ的方法。
 - QQ 登录态会持久化，正常情况下重启 App / NeroNet / OpenQQ   后无需再次扫码。

4. **查看通知栏状态**  
 - 成功运行后，通知栏将显示“正在运行”常驻通知。  
 - 🔴 **禁止手动清除该通知**，否则服务将终止。

5. **首次登录控制台**  
 - **默认用户名为：`astrbot`，密码在终端内**  
 - 登录后请按提示立即修改密码，确保账户安全。

6. **无需手动配置 NeroNet / OpenQQ 通信接口**  
 - NeroNet / OpenQQ 与 AstrBot 的 `aiocqhttp` 连接会由 App 自动维护，包括端口和 token。  
 - ❌ 不要手动修改配置，否则可能导致连接中断。

7. **填写大模型 API 密钥**  
 - 前往**模型提供商**页面，新增并填入你的模型服务商提供的 Token（API Key）。
 - **这是你唯一需要动手配置的地方，请自行搜索，或参考 AstrBot 官方[**文档**](https://docs.astrbot.app/)的 “接入大模型服务” 页面。**  
 - 支持 OpenAI、智谱、DeepSeek、Dify 、MiniMax 等平台。  
 - 配置完成后保存并重启机器人即可。






## 架构
![alt text](arch2.jpg)


## ✅ 安卓 App 能做什么？不能做什么？

| 功能 | 是否支持 | 说明 |
|------|----------|------|
| 将你的 QQ 号变成 AI 机器人 | ✅ | 登录后即可自动收发消息，调用大模型回复 |
| 图形化配置界面 | ✅ | 内置 WebView，直接在手机上完成所有设置 |
| 接入多种大模型 | ✅ | 支持 OpenAI、Gemini、Dify、国产平台 API |
| 插件扩展功能 | ✅ | 可开启翻译、搜索、记忆等功能插件 |
| 后台稳定运行 | ✅ | 息屏、切后台不中断，消息实时响应 |
| QQ 富媒体消息 | ✅ | OpenQQ v0.4.0 已修复收图下载；部分大图/表情仍受上游限制 |
| QQ 多账号 | ❌ | 当前方案为单账号；旧 NapCat 多账号入口已隐藏 |
| 支持Telegram平台 | ❔  | 未测试 |
| 代码执行器 | ❌ | 代码沙箱的启用，依赖于 Docker 环境，安卓上的 ubuntu 容器默认未安装 |

<details> 

<summary>代码执行器</summary>

![alt text](arch_docker.jpg)

</details>


---


## 🫧 关于泡泡版？

本项目基于[**AstrBot-Android-App**](https://github.com/zz6zz666/AstrBot-Android-App)进行重构，解决了下面问题：
- 修复了启动卡在**配置中**的bug
- 安装分步进行，不再一次安装，减少出错概率。首次启动请在主页点击**环境管理**进行安装
- QQ 接入从 **删库的NapCat和OpenQQ** 迁移到 NeroNet / CAMUNVS/OpenQQ ，由于QQ限制，一台Linux上面只能存在一个QQ实例。
- 优化了使用体验
- [**AstrBot-Android-App**](https://github.com/zz6zz666/AstrBot-Android-App)、 [**AstrBot-Bubble-Android-App**](https://github.com/MuFengDR/AstrBot-Bubble-Android-App) 和本项目三者均可共存
<details>
<p align="center">
<img src="logo-C2MGgWT2.png" width=50 />
<div align="center">晚安，NapCat</div>
<div align="center">2026.11.12</div>
</p>
</details>


---

## 🌐 什么是 AstrBot？

![455484170-ffd99b6b-3272-4682-beaa-6fe74250f7d9](https://github.com/user-attachments/assets/77a04df3-9721-4e92-b2c3-975c11006167)

[**AstrBot**](https://docs.astrbot.app/)：强大的多平台聊天机器人框架 是一个开源的多平台聊天机器人框架，专注于将大语言模型（LLM）接入日常社交工具（如 QQ、微信、Telegram），提供对话管理、插件扩展和自动化任务能力。其核心定位是 **“消息平台与大模型的连接器”**，支持多轮对话、知识库、代码执行器等高级功能。

### ✅ 原始项目核心能力

#### 🌐 多平台支持
- 兼容 **QQ（OneBot v11 / 官方版 均可）、微信（企业微信/公众号）、飞书、钉钉、Telegram、Discord** 等 15+ 平台。
- 支持多实例部署，可同时运行多个机器人账号。
- 提供消息过滤、白名单、速率限制等管理功能。

#### 🤖 大模型对接
- 支持主流大模型：**GPT、Google Gemini、DeepSeek、GLM、千问** 等。
- 兼容本地部署方案（如 Ollama、llama.cpp），降低 API 成本。
- 支持多模型混合调用、负载均衡、失败自动切换。

#### 🤹 Agent 任务自动化
- **代码执行器**：在安全沙箱中运行 Python/JS 代码并返回结果。
- **网页搜索**：实时联网获取最新信息，回答时效性问题。
- **待办事项**：自然语言解析并管理任务列表。
- **记忆系统**：长期记忆用户偏好与历史对话上下文。

#### 🧩 插件扩展系统
- 内置官方插件：天气查询、翻译、知识问答、数学计算、图片生成等。
- 支持开发者自定义插件（Python 编写），社区生态丰富。
- 插件可独立开启/关闭，完全模块化设计。

#### 🖥️ 开发者友好
- 基于事件总线和流水线架构，易于二次开发。
- 提供完整的 RESTful API 和 WebSocket 接口。
- 支持 Docker、Windows、Linux 多种部署方式。

> 📌 **一句话总结**：  
> AstrBot 是一个功能强大、高度可扩展的 AI 机器人开发框架，适合开发者、极客用户构建专业级聊天机器人。

## 什么是 NeroNet?

**NeroNet 是一个“连接器”或“协议实现端”**，它的核心作用是**将你已经登录的 QQ 账号，转换成一个标准的 OneBot v11 接口**，以便接入其他机器人框架。

### 🎯 NeroNet 的核心定位：只管收发，策略交给你

NeroNet 的设计哲学非常清晰：它只负责 **“收发消息”** 这一基础通信层，而把 **“如何回复、执行什么功能”** 的聊天逻辑和插件系统，完全交给上层的机器人框架（如 AstrBot、qq-bridge）来处理。


### ⚙️ 核心功能与特性

NeroNet 围绕“稳定、易用地提供 OneBot v11 接口”这一目标，提供了以下关键功能：

*   **标准协议支持**：全面支持 OneBot v11 的 **HTTP、正向 WebSocket、反向 WebSocket 和 HTTP POST** 接口，且可以同时开启多个。
*   **跨平台部署**：支持 **Windows x64、Linux x64、Linux ARM64** 以及 **Docker**。还提供了附带 Node.js 运行环境的“解压即用”包，简化了部署流程。
*   **功能覆盖全面**：除了基础的消息收发，还支持群管理、好友/加群申请处理、群公告、群文件、精华消息、表情回应，甚至**QQ 空间**等操作。也可以通过脚本添加自定义动作。
*   **健壮的连接管理**：具备**自动恢复**能力，在 QQ 重新登录或连接中断后能自动重连，并在失败时提供明确的错误原因和处理建议。
*   **可视化管理**：内置一个**浏览器管理界面**，可以查看运行状态、修改配置、查看日志和调试动作，默认只允许本机访问，保障安全。
*   **灵活的部署选项**：除了常规的电脑/服务器部署，还支持**仅用手机**在 Linux 云服务器上一键部署，并提供了在安卓手机 Termux 环境中运行的实验性方案。

### ⚠️ 重要提醒

在了解 NeroNet 时，有一点需要特别留意：

**并非开源许可**：NeroNet 的许可协议**不是**常见的开源许可证（如 MIT、GPL）。它允许**非商业用途**（个人学习、研究、私人使用等），但**禁止商业用途**，例如付费托管、代部署或将其并入付费产品中。

### 💎 总结

**NeroNet 是一个专注于解决“QQ 账号如何标准化接入 OneBot 生态”这一问题的工程工具**。如果你已经有一个基于 OneBot v11 的机器人框架（如 AstrBot），并希望将你的 QQ 账号接入其中，NeroNet 提供了一种功能全面、跨平台且易于部署的解决方案。

## 🧭 什么是 OpenQQ？


<div align=center>

<img src="https://github.com/CAMUNVS/OpenQQ/raw/main/web/logo.svg" width=150 />
<div style="margin:2em"></div>
</div>



**[OpenQQ](https://github.com/feijx3/OpenQQ)** 是一个由开发者 **feijx3** 创建的**项目**。核心作用是为 Windows 和 Linux 上的 QQ NT 客户端提供一个 **OneBot v11 标准的桥接**，让开发者能通过标准接口来开发QQ机器人或进行自动化操作。

以下是关于它的关键信息整理：

### 🛠️ 核心功能与特性
OpenQQ 提供了一整套机器人开发和管理工具：
- **OneBot v11 桥接**：支持正向 WebSocket 服务端（带鉴权）和反向 WebSocket 客户端（最多8个目标）。
- **丰富的消息与操作**：支持发送文本、图片、语音、视频、文件等，以及撤回、禁言、踢人、处理好友/群申请等管理操作。
- **内置 WebUI 控制台**：默认监听本地，提供概览、消息收发、事件流、动作调试、日志查看等功能。
- **图形化 Bot 编辑**：在 WebUI 中可通过拖拽"积木"的方式搭建机器人逻辑，并能接入 OpenAI 兼容的 AI 接口。
- **Docker 部署**：内置 Dockerfile 和 compose 文件，支持无头扫码和滑块登录。

### 💻 技术实现方式
它的实现方式比较"底层"且克制：
- **Windows**：通过 C++ 原生启动器，在 QQ 注册原生模块的位置（`qq_magic_napi_register`）**挂接会话**，不开启 Electron 的 `--inspect` 端口，也不修改 QQ 安装目录中的文件。
- **Linux**：**使用 `LD_PRELOAD` 预加载引导库，在加载目标 `wrapper.node` 时注入会话。**
- **主体逻辑**：OneBot、WebUI 和会话逻辑均由 Node.js / JavaScript 实现。

### 📋 环境要求
- **Windows**：Windows 10 / 11 x64，QQ NT 9.x（已测试 `9.9.33-52230` 和 `9.9.37-54395`）。
- **Linux**：x64 / arm64 架构。
> 📌 **一句话总结**：      
> OpenQQ 是一个技术实现精巧的**QQ机器人开发框架**。






## ⚡ 安装加速（2026-12-05）

真正执行安装的是 bootstrap 下载的签名安装器，所以加速通道加在 APK 自带的
`assets/astrbot-installer-bootstrap.sh` 里，在调用签名安装器之前先做一次更快的准备：

- **uv**：优先 `curl -LsSf https://astral.sh/uv/install.sh | sh`（装到 `~/.local/bin`，与安装器布局一致）
- **AstrBot**：优先用 codeload 的源码 tarball + 国内 PyPI 镜像（清华）跑 `uv sync`，
  签名安装器随后看到 `~/AstrBot` 已存在就跳过 `git clone` 和依赖解析

快速通道是尽力而为：任何一步失败都会静默回落到原安装流程；设置
`ASTRBOT_SKIP_FAST_INSTALLERS=1` 可以整体关闭。

---

## 🧱 从源码编译

项目包含 `normal` 和 `profileTest` 两个 product flavor。编译时必须显式指定 flavor，否则 Flutter 会因找不到默认的 `app-release.apk` 而报 `Gradle build failed to produce an .apk file`（实际上 APK 已生成，只是文件名带 flavor 后缀）：

```bash
flutter pub get
flutter build apk --release --flavor normal
```

产物位于 `build/app/outputs/flutter-apk/app-normal-release.apk`。

---



## 许可证说明 📜

本发行版由多个独立组件构成：

- **App 本体**：BSD-3-Clause，见根目录 `LICENSE` 与 [`LICENSES/BSD-3-Clause.txt`](LICENSES/BSD-3-Clause.txt)
- **NeroNet**（独立组件，**非开源**）：NeroNet 许可协议 v2.2.2（适用于 2.2.2 及以后版本；仅允许透明、学习和非商业自行部署）
  - 中文版（**以中文版为准**）：[`LICENSES/NeroNet-LICENSE.zh-CN.md`](LICENSES/NeroNet-LICENSE.zh-CN.md)
  - English：[`LICENSES/NeroNet-LICENSE.txt`](LICENSES/NeroNet-LICENSE.txt)
  - 官方仓库：<https://github.com/RinkaSK/NeroNet>
  - App 不打包 NeroNet；安装时由脚本从上游 release 获取官方发行包（原生组件未修改）
- **OpenQQ**：AGPL-3.0，安装时从上游仓库获取，不打包进 APK —— [`LICENSES/AGPL-3.0.txt`](LICENSES/AGPL-3.0.txt)

第三方许可证、组件版本与修改说明见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)；
App 内「设置 → 开源许可」也可以查看完整文本。

---

## NeroNet 许可协议（全文）

以下为 **NeroNet 许可协议中文版（2.2.2）**，摘自 NeroNet 2.3.3 官方发行包的 `LICENSE.zh-CN.md`（原文未改）。
中英文两版内容相同、效力相同，如有不一致以中文版为准；英文版见 [`LICENSES/NeroNet-LICENSE.txt`](LICENSES/NeroNet-LICENSE.txt)。

>[!important]
>下方的[LICENSE](LICENSE)应当指向[https://github.com/RinkaSK/NeroNet/blob/main/LICENSE](https://github.com/RinkaSK/NeroNet/blob/main/LICENSE)。

## NeroNet 许可协议

版本：2.2.2（适用于 NeroNet 2.2.2 及以后的版本）

Copyright 2026 NeroNet 项目组（GitHub：RinkaSK）

本协议不是开源许可。公开源代码或发行包，只是为了透明、学习和非商业的自行部署。

本协议有中文版（本文件）和英文版（[LICENSE](LICENSE)），两者内容相同、效力相同；如有不一致，以中文版为准。

### 1. 适用范围

本协议适用于 NeroNet 项目组发布的 NeroNet 2.2.2 及以后的版本。2.2.1 及以前已经发布的版本仍按其随附的 PolyForm Noncommercial License 1.0.0 提供，本协议不追溯适用。

本软件中的第三方组件（列于 `THIRD_PARTY_NOTICES.md`、`native/licenses/` 和 `integrations/qq-bridge/adapter/`，以及随附的 Node.js 运行环境）按各自的许可提供，不适用本协议。

### 2. 定义

- **项目组**：NeroNet 项目组（GitHub：RinkaSK），本软件的许可人。
- **本软件**：项目组依据本协议提供的 NeroNet，分为 Native 组件和上层两部分。
- **Native 组件**：安装目录 `native/` 文件夹中的程序文件及其清单和构建说明，不包括其中的第三方组件。
- **上层**：本软件中 Native 组件以外的部分，包括 `app/`、`webui/`、`scripts/`、启动和管理脚本、集成工具和文档。
- **官方发行包**：项目组在 NeroNet 官方 GitHub 发布页（<https://github.com/RinkaSK/NeroNet/releases>）发布的安装包。
- **非商业用途**：个人以学习、研究、实验、兴趣、私人娱乐等为目的、且不预期任何商业应用的使用；以及慈善组织、教育机构、公共研究组织、公共安全或卫生组织、环境保护组织或政府机构的使用。
- **商业用途**：主要为了获取商业利益或报酬而使用本软件，包括但不限于：出售或转售本软件；提供基于本软件的付费托管、代部署、代搭建或代运营服务；把本软件并入付费的产品或服务；以收费方式运行本软件对外提供服务。属于商业用途的使用，即使由上述非商业组织进行，也不属于非商业用途。
- **你**：同意本协议的个人或组织。

### 3. 接受

安装、运行、复制、修改或分发本软件，即表示你同意本协议。不同意的，请不要使用本软件。

### 4. 上层

#### 4.1 基本许可

项目组授予你以下许可，仅限非商业用途：

1. 使用、复制上层；
2. 修改上层；
3. 为自己或本组织内部的非商业使用，构建、修改安装包或容器镜像，并部署到你自己控制的设备上；
4. 向 NeroNet 官方仓库提交贡献（例如 Pull Request）；
5. 原样再分发完整、未经修改的官方发行包，但须同时附带本协议。

依照第 3 项构建或修改的安装包、容器镜像，不得向第三方公开发布；需要公开发布的，须符合第 4.2 节，或者取得项目组的书面授权。

#### 4.2 社区非商业发行

同时满足下列全部条件的，可以不经单独授权，公开发布上层的修改版本，或对本软件进行二次打包后公开发布（例如容器镜像、安装器、整合包）：

1. 只用于非商业用途，不收取任何费用；
2. 在发行版的名称、说明和发布页面上显著标明“非官方”，并附上 NeroNet 官方仓库的链接（<https://github.com/RinkaSK/NeroNet>）；
3. 其中的 Native 组件原样取自官方发行包，没有修改；
4. 不把官方标识（Logo）和角色形象用于发行版自身的名称、图标、页面或宣传，不冒充官方，不暗示得到项目组的认可，也不暗示项目组为其提供安全保证；软件内部原有的标识（例如管理界面中的）可以随软件原样保留；
5. 不捆绑 QQ 安装包；
6. 附带本协议全文，并保留版权、署名和其他声明。

项目组有合理依据认为某个发行版存在安全问题，或者已经给用户造成实际损害时，可以书面通知发布者停止发布，并说明理由；发布者收到通知后应停止发布。除此之外，项目组不撤销符合本节条件的发行。

#### 4.3 需要书面授权的情形

不满足第 4.2 节全部条件的公开发布，须事先取得项目组的书面授权，包括用于商业用途、修改 Native 组件、把官方标识或角色形象用于发行版自身等。书面授权可以附带条件，例如跟随官方的安全更新等。

申请授权请通过 NeroNet 官方 GitHub 仓库（<https://github.com/RinkaSK/NeroNet>）的 Issue 联系项目组；涉及安全问题的，请使用私密安全报告。

#### 4.4 贡献

你提交贡献时，即授予项目组以任何方式（包括按本协议或其他条款）使用、修改和发布该贡献的权利，并保证你有权提交该贡献。

### 5. Native 组件

Native 组件是专有软件，不开放源代码。项目组授予你在非商业用途下、作为本软件的一部分安装和运行 Native 组件的许可。除此之外：

1. 未经项目组书面许可，不得单独分发 Native 组件，不得修改 Native 组件，不得将其用于 NeroNet 以外的软件或项目；
2. 不得对 Native 组件进行反编译、反汇编或其他逆向工程，但适用法律明确允许、且不能以合同排除的情形除外；
3. 原样再分发完整、未经修改的官方发行包（第 4.1 节第 5 项），以及在符合第 4.2 节的发行版中原样附带 Native 组件，都是允许的。

发现安全问题时，可以通过 NeroNet 官方 GitHub 仓库的私密安全报告（Security Advisories）私下报告给项目组，请不要公开披露。

### 6. 名称和标识

本协议不授予你使用 NeroNet 标识（Logo）和角色形象的权利。

你可以为说明用途而描述性地提及“NeroNet”，例如“适用于 NeroNet 的……（非官方）”，但须标明“非官方”。未经项目组书面授权，不得：

- 把官方标识或角色形象用于你自己的产品、发行版、名称、图标、页面或宣传（软件内部原有的标识随软件原样保留的除外，见第 4.2 节第 4 项）；
- 把“NeroNet”用作你自己产品的主名称，使人误以为是官方产品；
- 冒充官方，或暗示与项目组有关、得到项目组的认可。

原样再分发的官方发行包可以保留其中原有的名称和标识。

### 7. 保留声明

不得删除、遮蔽或改动本软件中的版权、署名、许可和其他声明，原样再分发时也一样。

### 8. 合理使用

依照适用法律，你可能对本软件享有合理使用或类似的权利。本协议不限制这些权利。

### 9. 违约和终止

你第一次收到项目组的书面通知，被告知你违反了本协议时，如果你在收到通知后 32 天内完全遵守本协议，并采取切实步骤纠正过去的违约行为，你的许可仍可继续有效。否则，你依据本协议取得的所有许可立即终止。

在此之后再次违反本协议的，项目组可以书面通知终止你的许可，不再给予纠正期。

许可终止后，你应停止使用并删除本软件。

### 10. 无担保和责任限制

***在法律允许的最大范围内，本软件按“现状”提供，不附带任何明示或默示的担保或条件；对于因本协议或因本软件的使用或性质而产生的任何损害，无论依据何种法律主张，项目组均不对你承担责任。***

### 11. 适用法律

本协议适用中华人民共和国大陆地区法律，不包括其冲突法规则。

### 12. 其他

本协议没有明确授予的权利，均由项目组保留。项目组可以向其他人授予不同条件的许可。商业用途以及本协议不允许的其他用途，须事先取得项目组的书面授权，联系方式见第 4.3 节。


---

## 反馈交流

- 如果你在使用过程中遇到问题或有功能建议，欢迎提交 Issues 或参与项目讨论！ 💬🌟

> （注：本文档部分内容由 AI生成）




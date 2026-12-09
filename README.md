# Defilade 简体中文全面汉化 + 免 Steam 联机一键包

> 适用于 Steam《Defilade Demo》（已实机验证 **v0.1.212**，Godot 4.7.1）。
> 主打 **双人合作一起打 AI**、**1v1 对战**、**隐藏额外地图解锁**，并提供 **全中文 Mod 面板 + 游戏本体汉化失效修复**。
> 本仓库原生提供 **`AGENTS.md`** 与 **`llms.txt`**，支持直接丢给 DeepSeek / ChatGPT / Claude / Cursor / Antigravity 等 AI Agent 自动完成本机安装与服务器部署。

---

## 核心特性

1. **全中文 Mod 界面（零机翻）**：
   - **`F7` 联机面板**：免 Steam 大厅，直接驱动游戏内置 ENet 权威房主联机（默认 `UDP 24650`），默认双人合作打 AI，可选勾选 1v1。
   - **`F8` 额外隐藏地图**：解锁 Demo 内置的 4 张隐藏地图（沙漠城镇、沙漠河谷、冬日首都、写实秋日）及原生沙盒模式，并修复中文界面下按钮匹配问题。
   - **`F9` Mod 管理器**：汉化管理面板与悬浮快捷浮标。
2. **游戏本体汉化增强与失效修复（`defilade_zh_plus`）**：
   - 无需手动重命名 `Defilade.pck`，内嵌中文字体与 10,778 条词库。
   - 四级实时补全引擎（精确 → 忽略大小写 → 动态正则 → 分隔符拆段），专门修复传统静态汉化包在大小写变化、动态文本拼接时的翻译失效与漏翻。
   - 内置漏翻采集器：自动将界面上残留的英文去重记录到 `mods/defilade_zh_plus/untranslated.log`，方便持续补齐。
3. **一键安装 / 一键无痕还原**：
   - 自动探测 Steam 游戏目录、自动备份原版 `libsentry.windows.release.x86_64.dll` 为 `libsentry_orig.dll`。
4. **两种跨网络联机方案（均附自动化脚本）**：
   - **方案一（主机直连 / 虚拟组网）**：零服务器成本，适合同局域网或双方均安装 Tailscale。
   - **方案二（云服务器 UDP 中转，客机零组网）**：房主只需一台 2 核 2G 云服务器（阿里云/腾讯云等）运行一键转发脚本，**小白朋友完全不用装任何组网软件**，填公网 IP:端口直接进房！

---

## 让 AI Agent 帮你自动安装（推荐小白使用）

如果你或你的朋友不想手动折腾，直接把本仓库地址和下面这段话发给 **DeepSeek / ChatGPT / Claude / 本地 AI Agent**：

```text
请先阅读这个仓库里的 AGENTS.md，帮我完成《Defilade Demo》的中文汉化与联机环境部署。
我是【房主 / 加入的朋友（二选一）】，我准备使用【方案一：Tailscale 主机直连 / 方案二：云服务器 UDP 中转（二选一）】。
请一步步检查我的环境并带我（或直接帮我）完成安装和验证。
```

---

## 第一步：安装 Mod 与汉化（房主与朋友步骤完全一致）

1. 下载本仓库（点击右上角 `Code -> Download ZIP` 并解压，或 `git clone`）。
2. 确保《Defilade Demo》已退出。
3. 进入 `installer/` 目录，双击运行 **`一键安装联机与汉化.bat`**。
   - 如需还原纯净 Steam 原版，随时双击 **`一键还原原版.bat`** 即可。
4. 从 Steam 启动《Defilade Demo》，进入主界面后验证：
   - 按 **`F9`**：能看到 4 个中文 Mod 均显示 **已加载**。
   - 按 **`F7`**：弹出中文联机面板。
   - 按 **`F8`**：弹出中文额外地图面板。

---

## 第二步：选择一种联机方案

### 方案一：主机直连 / Tailscale 虚拟组网（零服务器成本）

适合：双方在**同一个局域网**，或者双方都愿意安装免费的 **Tailscale**。

1. **同局域网**：
   - 房主选好地图 → 按 `F7` → **创建房间** → 点 **复制局域网地址**（如 `192.168.x.x:24650`）发给朋友。
   - 朋友按 `F7` → **加入房间** → 粘贴地址 → **连接房间**。
2. **跨网络 / 校园网（Tailscale）**：
   - 双方在 Windows 安装并登录 [Tailscale](https://tailscale.com/download/windows)（注意关闭其他 VPN 或游戏加速器，避免虚拟网卡冲突）。
   - 房主在 [Tailscale Machines 控制台](https://login.tailscale.com/admin/machines) 找到自己电脑 → 点 **Share** 共享给朋友（无需共享整个 Tailnet）。
   - 房主按 `F7` → **创建房间** → 点 **复制 Tailscale 地址**（`100.x.x.x:24650`）发给朋友。
   - 朋友按 `F7` → **加入房间** → 粘贴地址 → **连接房间**。

> 房主电脑首次建房时，Windows 防火墙会弹窗询问是否允许 `Defilade.exe` 联网，请勾选**专用网络和公用网络**并允许。

---

### 方案二：云服务器 UDP 中转方案（朋友零组网，小白最强方案）

适合：**校园网 / 复杂 NAT 环境**，且朋友是纯电脑小白不想折腾组网软件。
原理：`朋友公网 -> 云服务器公网IP:24650 (UDP) -> Tailscale 隧道 -> 房主电脑:24650`
实测开销：纯内核态 `iptables` 转发，**2 核 2G 云服务器 CPU 占用 < 1%**，国内中转延迟通常仅 **20~60 ms**。

#### 1. 房主前置准备
- 房主电脑与云服务器（Linux，如 Ubuntu / Debian / CentOS）均安装并登录**同一个 Tailscale 账号**。
- 在房主电脑运行 `tailscale ip -4` 记下房主的 Tailscale IP（例如 `100.80.10.1`）。

#### 2. 云服务器一键开启 UDP 转发
登录云服务器 SSH，执行本仓库提供的脚本：

```bash
sudo bash server/setup-udp-relay.sh <房主Tailscale_IP> 24650
```

> 玩完后如需无痕撤除规则（不影响服务器其他服务）：
> ```bash
> sudo bash server/remove-udp-relay.sh
> ```

#### 3. 云厂商控制台放行安全组（必做）
在阿里云 / 腾讯云等网页控制台 → **安全组 / 防火墙** → 添加一条**入方向**规则：
- 协议：**UDP**
- 端口：**`24650`**
- 授权对象：**`0.0.0.0/0`**

#### 4. 开黑流程
- **房主**：保持 Tailscale 在线 → 进游戏选好地图（首次推荐原版《东线村庄》）→ 按 `F7` → **创建房间**。
- **朋友（无需装任何组网软件）**：进游戏按 `F7` → **加入房间** → 输入 **`<云服务器公网IP>:24650`** → 点 **连接房间**。
- **开始对战**：确认朋友出现在玩家列表后，房主点击 **开始对战**（默认不勾选 1v1 即为**双人合作打 AI**）。

---

## 常见问题排查

| 现象 | 排查方向 |
|---|---|
| 按 `F9` 无反应 | 确认游戏已通过 Steam 启动；检查 `mods/DefiladeSE/defiladese_native.log` 和 `defiladese_runtime.log`。 |
| 朋友提示「无响应 / 仍在尝试连接」 | 1. 房主是否已点【创建房间】；<br>2. 方案二是否已在云厂商安全组放行 **UDP 24650**；<br>3. 房主 Windows 防火墙是否放行 `Defilade.exe`；<br>4. 双方是否关闭了冲突的加速器/VPN。 |
| 能进房间但开局掉线 | 确认双方 Steam 游戏版本完全一致、且均使用本仓库同一套 Mod。 |
| 界面仍有极个别英文漏翻 | 游戏运行后查看 `mods/defilade_zh_plus/untranslated.log`，可将词条补充至 `mods/defilade_zh_plus/zh_override.json` 或提交 PR。 |

---

## 仓库结构

```text
├── README.md                     # 人类使用总指南
├── AGENTS.md                     # AI Agent 专用结构化执行手册
├── llms.txt                      # LLM 快速索引文件
├── installer/                    # Windows 一键安装与一键还原脚本
├── server/                       # Linux 云服务器 UDP 转发与清理脚本
├── mods/                         # 全中文 Mod 源码（DefiladeSE / 汉化增强 / 联机 / 1v1 / 额外地图）
└── payload/                      # DefiladeSE 原生 GDExtension 引导 DLL
```

## 上游致谢与协议

本项目在以下优秀社区作品基础上进行深度汉化、失效修复、自动化封装与联机中转适配，特此致谢：
- **DefiladeSE (Script Extender & Mod Menu)**：原作者 [P3LAY](https://www.nexusmods.com/defilade/mods/3)（MIT License）
- **Defilade Multiplayer & Extra Maps / 1v1 Duel**：原作者 [SauelW](https://www.nexusmods.com/defilade/mods/9)
- **基础中文词库与字体**：社区汉化项目 `Defilade-zh-CN`

本仓库新增脚本、`defilade_zh_plus` 增强汉化引擎与文档采用 **MIT License** 开源。

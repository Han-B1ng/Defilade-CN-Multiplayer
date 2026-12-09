# AGENTS.md — AI Agent 执行手册（Defilade 中文联机与汉化部署）

本文件专为 AI Agent（DeepSeek / ChatGPT / Claude / Cursor / Antigravity / 本地编程助手）设计，包含精确的决策树、非交互式命令、文件路径与故障诊断规则。当用户请你协助安装或配置《Defilade Demo》联机与汉化时，请严格遵循以下流程。

---

## 1. 目标与关键技术事实

- **适用游戏**：Steam《Defilade Demo》（AppID: `5592220`，已验证版本 `v0.1.212`，引擎 Godot 4.7.1）。
- **核心原理**：
  - `payload/libsentry.windows.release.x86_64.dll` 是基于 Godot GDExtension C ABI 的 `DefiladeSE` 代理加载器，启动时转发调用备份的原版 `libsentry_orig.dll` 并挂载 `mods/` 下的 `.gd` 脚本。
  - 联机 Mod（`mods/defilade_multiplayer_sauelw`）不重写网码，而是通过 `F7` 面板驱动游戏内置的权威房主 ENet 会话，默认监听 **`UDP 24650`**。
  - 汉化增强 Mod（`mods/defilade_zh_plus`）自动加载内嵌中文字体 `resources.zip` 与 10,778 条词库，无需修改或重命名 `Defilade.pck`。
- **绝对禁止**：不要修改 `Defilade.exe` 或 `Defilade.pck`；不要覆盖已存在的原版备份 `libsentry_orig.dll`。

---

## 2. 联机方案决策树（先向用户确认角色与网络）

在动手前，确认用户的 2 个信息：
1. **角色**：`房主 (Host)` 还是 `客机 (Client / 加入的朋友)`？
2. **网络环境**：
   - **同局域网**：直接用方案 1A（LAN IP:24650）。
   - **跨网络 / 校园网，且双方无云服务器**：选 **方案 1B（Tailscale 主机直连）**。
   - **跨网络 / 校园网，房主有 Linux 云服务器，客机是纯小白**：强烈推荐 **方案 2（云服务器 UDP 中转）**，客机端完全不需要安装任何组网软件。

---

## 3. Windows 客户端部署流程（房主与客机完全一致）

### 3.1 检查游戏是否正在运行
```powershell
Get-Process -Name 'Defilade' -ErrorAction SilentlyContinue
```
若正在运行，必须先关闭游戏再安装。

### 3.2 执行一键安装脚本（支持非交互式传参）
在仓库根目录下运行：
```powershell
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ".\installer\setup.ps1" -Action Install
```
如果自动探测 Steam 目录失败，可先从 `HKCU:\Software\Valve\Steam` 及 `steamapps\libraryfolders.vdf` 定位 `Defilade Demo` 路径，然后传入 `-GameDir`：
```powershell
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ".\installer\setup.ps1" -Action Install -GameDir "D:\steam\steamapps\common\Defilade Demo"
```

### 3.3 卸载 / 还原原版
```powershell
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ".\installer\setup.ps1" -Action Uninstall
```

### 3.4 自动化实机验证（验证零报错）
通过 Steam 启动游戏：
```powershell
Start-Process 'steam://rungameid/5592220'
```
等待约 15~30 秒后，检查以下 3 个日志文件：
1. `<GameDir>\mods\DefiladeSE\defiladese_native.log`：应包含 `Original libsentry_orig.dll initialized and chained cleanly.`。
2. `<GameDir>\mods\DefiladeSE\defiladese_runtime.log`：应包含以下 4 个 Mod 的 `Loaded mod:` 且无 `ERROR`：
   - `defilade_zh_plus`
   - `multiplayer`
   - `one_v_one`
   - `extra_maps`
3. `%APPDATA%\Godot\app_userdata\Defilade\logs\godot.log`：确认无 `SCRIPT ERROR` 或 `Parse Error`。

---

## 4. 网络层部署流程

### 方案一：主机直连 / Tailscale 组网（房主 + 客机均需执行）
1. 安装 Tailscale：`https://tailscale.com/download/windows`。
2. 提醒用户关闭其他冲突的 VPN / 游戏加速器（如 Cloudflare WARP）。
3. 房主在 `https://login.tailscale.com/admin/machines` 中对自己的游戏主机点击 `Share` 共享给客机。
4. 连通性验证（客机 PowerShell）：
   ```powershell
   tailscale status
   tailscale ping <房主Tailscale_IP>
   ```
5. 防火墙检查（房主 PowerShell）：
   ```powershell
   Get-NetFirewallApplicationFilter | Where-Object { $_.Program -like '*Defilade*' }
   ```
   若无放行规则，提醒房主在首次建房弹窗点击允许（专用+公用），或添加入站允许规则放行 `Defilade.exe` 的 `UDP 24650`。

### 方案二：云服务器 UDP 24650 中转（仅房主 + 云服务器执行，客机零配置）
前提：房主电脑与 Linux 云服务器已登录同一个 Tailscale 账号。

1. 在房主电脑获取 Tailscale IP：
   ```powershell
   tailscale ip -4
   ```
2. 在 Linux 云服务器执行（需 root / sudo）：
   ```bash
   sudo bash server/setup-udp-relay.sh <房主Tailscale_IP> 24650
   ```
3. 在云服务器上验证到房主的 Tailscale 连通性与延迟：
   ```bash
   tailscale ping -c 3 <房主Tailscale_IP>
   ```
4. **必须提醒用户手动操作**：去云厂商网页控制台（阿里云 / 腾讯云安全组）添加**入方向规则：UDP 24650，来源 `0.0.0.0/0`**（SSH 脚本无法操作云厂商外层安全组）。
5. 客机连接方式：直接打开游戏 → 按 `F7` → `加入房间` → 输入 `<云服务器公网IP>:24650` → 点击 `连接房间`。
6. 撤除转发规则：
   ```bash
   sudo bash server/remove-udp-relay.sh
   ```

---

## 5. 故障诊断指令（供 Agent 快速定位）

- **排查方案二流量是否到达云服务器**：
  在云服务器上执行：
  ```bash
  sudo iptables -t nat -L PREROUTING -v -n | grep defilade-mp
  ```
  - 如果 `pkts` 计数始终为 `0`：说明流量被云厂商**安全组**拦在外面，或客机填错了公网 IP/端口。
  - 如果 `pkts` 递增但客机仍连不上：检查房主是否已点 `F7 -> 创建房间`、房主 Windows 防火墙是否拦截 `UDP 24650`、以及 `tailscale ping <房主IP>` 是否通畅。
- **排查汉化漏翻**：
  检查 `<GameDir>\mods\defilade_zh_plus\untranslated.log`，可将漏翻条目以 `"英文": "中文"` 格式添加到 `<GameDir>\mods\defilade_zh_plus\zh_override.json`。

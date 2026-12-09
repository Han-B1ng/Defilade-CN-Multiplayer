#!/usr/bin/env bash
# Defilade 云服务器 UDP 内核态中转一键配置脚本（客机免装任何组网软件）
# 架构：客机公网 -> 云服务器公网IP:PORT (UDP) -> Tailscale 隧道 -> 房主电脑IP:PORT
# 用法：sudo bash setup-udp-relay.sh <房主Tailscale_IP> [UDP端口，默认24650] [外网网卡，默认自动检测]
set -euo pipefail

HOST_TS_IP="${1:-}"
PORT="${2:-24650}"
WAN_IF="${3:-}"
TS_IF="tailscale0"
TAG="defilade-mp"

if [[ -z "$HOST_TS_IP" ]]; then
  echo "用法: sudo bash $0 <房主Tailscale_IP> [UDP端口，默认24650] [外网网卡，可选]"
  echo "示例: sudo bash $0 100.80.10.1 24650"
  exit 1
fi

if [[ "$EUID" -ne 0 ]]; then
  echo "错误: 请使用 root 或 sudo 运行本脚本。"
  exit 1
fi

if [[ -z "$WAN_IF" ]]; then
  WAN_IF="$(ip route show default | awk '/default/ {print $5; exit}')"
fi
if [[ -z "$WAN_IF" ]]; then
  echo "错误: 无法自动检测默认外网网卡，请手动作为第 3 个参数传入（如 eth0）。"
  exit 1
fi

echo "==> 开启 IPv4 转发..."
sysctl -w net.ipv4.ip_forward=1 >/dev/null

echo "==> 清理旧的 $TAG 规则（如有）..."
iptables -t nat -D PREROUTING -i "$WAN_IF" -p udp --dport "$PORT" -m comment --comment "$TAG" -j DNAT --to-destination "${HOST_TS_IP}:${PORT}" 2>/dev/null || true
iptables -t nat -D POSTROUTING -o "$TS_IF" -p udp -d "$HOST_TS_IP" --dport "$PORT" -m comment --comment "$TAG" -j MASQUERADE 2>/dev/null || true
iptables -D FORWARD -i "$WAN_IF" -o "$TS_IF" -p udp -d "$HOST_TS_IP" --dport "$PORT" -m comment --comment "$TAG" -j ACCEPT 2>/dev/null || true
iptables -D FORWARD -i "$TS_IF" -o "$WAN_IF" -p udp -s "$HOST_TS_IP" --sport "$PORT" -m comment --comment "$TAG" -j ACCEPT 2>/dev/null || true

echo "==> 添加内核态 UDP 转发规则: ${WAN_IF}:${PORT} <-> ${TS_IF} -> ${HOST_TS_IP}:${PORT}"
iptables -t nat -A PREROUTING -i "$WAN_IF" -p udp --dport "$PORT" -m comment --comment "$TAG" -j DNAT --to-destination "${HOST_TS_IP}:${PORT}"
iptables -t nat -A POSTROUTING -o "$TS_IF" -p udp -d "$HOST_TS_IP" --dport "$PORT" -m comment --comment "$TAG" -j MASQUERADE
iptables -I FORWARD 1 -i "$WAN_IF" -o "$TS_IF" -p udp -d "$HOST_TS_IP" --dport "$PORT" -m comment --comment "$TAG" -j ACCEPT
iptables -I FORWARD 1 -i "$TS_IF" -o "$WAN_IF" -p udp -s "$HOST_TS_IP" --sport "$PORT" -m comment --comment "$TAG" -j ACCEPT

if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
  ufw allow "${PORT}/udp" comment 'Defilade MP' >/dev/null || true
fi

echo "==> 配置完成！请务必确认云厂商控制台安全组已放行【入方向 UDP ${PORT}】。"
echo "==> 朋友在游戏内按 F7 -> 加入房间 -> 填写 <本机公网IP>:${PORT} 即可直连！"

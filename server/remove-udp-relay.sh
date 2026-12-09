#!/usr/bin/env bash
# 一键无痕移除 Defilade UDP 中转规则（不影响服务器其他服务）
set -euo pipefail

TAG="defilade-mp"
if [[ "$EUID" -ne 0 ]]; then
  echo "错误: 请使用 root 或 sudo 运行本脚本。"
  exit 1
fi

for tbl in nat filter; do
  iptables -t "$tbl" -S | grep -- "--comment $TAG" | sed 's/^-A /-D /' | while read -r rule; do
    # shellcheck disable=SC2086
    iptables -t "$tbl" $rule || true
  done
done

echo "==> 已清理所有标记为 $TAG 的 iptables 转发规则。"

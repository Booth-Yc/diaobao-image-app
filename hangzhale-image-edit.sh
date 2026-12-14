#!/bin/zsh
set -euo pipefail

# 夯炸了中转站 · 参考图编辑脚本（薄封装）
# 用法:
#   ./hangzhale-image-edit.sh 参考图路径 "修改要求" [输出路径]
# 网络逻辑集中在 image_client.py，本脚本只做参数处理。
#   export HANGZHALE_API_KEY="你的密钥"   # 详见 README.md

if [ "$#" -lt 1 ]; then
  print -u2 "用法: $0 参考图路径 \"修改要求\" [输出路径]"
  exit 1
fi

IMG="$1"
if [ ! -f "$IMG" ]; then
  print -u2 "找不到参考图: $IMG"
  exit 1
fi

if [ "$#" -ge 2 ]; then
  PROMPT="$2"
else
  print -n "请输入修改要求: "
  read -r PROMPT
fi

OUT="${3:-}"

HERE="${0:A:h}"
if [ -n "$OUT" ]; then
  exec python3 "$HERE/image_client.py" edit "$IMG" "$PROMPT" "$OUT"
else
  exec python3 "$HERE/image_client.py" edit "$IMG" "$PROMPT"
fi

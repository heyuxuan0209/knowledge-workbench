#!/usr/bin/env bash
# 每月正式任务：取上一个完整自然月 → Antigravity 只读分析 → 幂等建档 → Antigravity 身份通知。
set -euo pipefail

export HOME="${HOME:-/home/bot}"
PROJECT="${KW_PROJECT_ROOT:-/home/bot/projects/knowledge-workbench}"
OUT_DIR="${KW_MONTHLY_OUT_DIR:-/home/bot/loops/monthly-briefing}"
NODE_BIN="${KW_NODE_BIN:-$(command -v node)}"
AGY_BIN="${KW_AGY_BIN:-$HOME/.local/bin/agy}"
AGY_MODEL="${KW_MONTHLY_BRIEFING_MODEL:-gemini-3.8-flash-medium}"
MONTH="${1:-$($NODE_BIN -e "const d=new Date(); const p=new Date(Date.UTC(d.getUTCFullYear(),d.getUTCMonth()-1,1)); console.log(p.toISOString().slice(0,7))")}"
BRIDGE_ENV="${KW_NOTIFY_BRIDGE_ENV:-${KW_CODEX_BRIDGE_ENV:-$HOME/.antigravity-im/.env}}"

if [[ ! -r "$BRIDGE_ENV" ]]; then
  echo "缺 Antigravity 飞书桥配置：$BRIDGE_ENV" >&2
  exit 1
fi
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

DATA="$OUT_DIR/content-briefing-$MONTH.data.json"
REPORT="$OUT_DIR/content-briefing-$MONTH.md"
LOG="$OUT_DIR/content-briefing-$MONTH.agy.log"
PROMPT="$PROJECT/backend/scripts/monthly-briefing-prompt.md"

cd "$PROJECT/backend"
"$NODE_BIN" scripts/monthly-briefing-data.mjs --month="$MONTH" --output="$DATA"

cd "$PROJECT"
"$NODE_BIN" "$PROJECT/backend/scripts/lib/agy-print.mjs" \
  --bin="$AGY_BIN" --model="$AGY_MODEL" --timeout=240 \
  --prompt-file="$PROMPT" --input-file="$DATA" --output="$REPORT" > "$LOG" 2>&1

set -a
# shellcheck disable=SC1090
source "$BRIDGE_ENV"
KW_NOTIFY_FEISHU_APP_ID="$FEISHU_APP_ID"
KW_NOTIFY_FEISHU_APP_SECRET="$FEISHU_APP_SECRET"
export KW_NOTIFY_FEISHU_APP_ID KW_NOTIFY_FEISHU_APP_SECRET
unset FEISHU_APP_ID FEISHU_APP_SECRET
set +a

cd "$PROJECT/backend"
"$NODE_BIN" scripts/monthly-briefing-publish.mjs --month="$MONTH" --report="$REPORT"
chmod 600 "$DATA" "$REPORT" "$LOG"

#!/usr/bin/env bash
# Antigravity 月报影子运行：只读取数并生成本地 Markdown，不写飞书、不发群、不替换旧 cron。
set -euo pipefail

export HOME="${HOME:-/home/bot}"
PROJECT="${KW_PROJECT_ROOT:-/home/bot/projects/knowledge-workbench}"
OUT_DIR="${KW_MONTHLY_SHADOW_DIR:-/home/bot/loops/monthly-shadow}"
MONTH="${1:-$(TZ=Asia/Shanghai date +%Y-%m)}"
NODE_BIN="${KW_NODE_BIN:-$(command -v node)}"
AGY_BIN="${KW_AGY_BIN:-$HOME/.local/bin/agy}"
AGY_MODEL="${KW_MONTHLY_BRIEFING_MODEL:-gemini-3.8-flash-medium}"
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

DATA="$OUT_DIR/content-briefing-$MONTH.data.json"
REPORT="$OUT_DIR/content-briefing-$MONTH.shadow.md"
LOG="$OUT_DIR/content-briefing-$MONTH.agy.log"
PROMPT="$PROJECT/backend/scripts/monthly-briefing-prompt.md"

cd "$PROJECT/backend"
"$NODE_BIN" scripts/monthly-briefing-data.mjs --month="$MONTH" --output="$DATA"

cd "$PROJECT"
"$NODE_BIN" "$PROJECT/backend/scripts/lib/agy-print.mjs" \
  --bin="$AGY_BIN" --model="$AGY_MODEL" --timeout=240 \
  --prompt-file="$PROMPT" --input-file="$DATA" --output="$REPORT" > "$LOG" 2>&1

chmod 600 "$DATA" "$REPORT" "$LOG"
echo "Antigravity 月报影子产物：$REPORT"

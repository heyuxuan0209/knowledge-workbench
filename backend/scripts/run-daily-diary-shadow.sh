#!/usr/bin/env bash
# Antigravity 日记影子运行：只生成本地数据包和 Markdown，不写记忆、不发群、不替换旧 cron。
set -euo pipefail

export HOME="${HOME:-/home/bot}"
PROJECT="${KW_PROJECT_ROOT:-/home/bot/projects/knowledge-workbench}"
OUT_DIR="${KW_DAILY_DIARY_SHADOW_DIR:-/home/bot/loops/daily-diary-shadow}"
DAY="${1:-$(TZ=Europe/Paris date +%F)}"
NODE_BIN="${KW_NODE_BIN:-$(command -v node)}"
AGY_BIN="${KW_AGY_BIN:-$HOME/.local/bin/agy}"
AGY_MODEL="${KW_DAILY_DIARY_MODEL:-gemini-3.8-flash-medium}"
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

DATA="$OUT_DIR/work-diary-$DAY.data.json"
REPORT="$OUT_DIR/work-diary-$DAY.shadow.md"
RAW="$OUT_DIR/work-diary-$DAY.raw.md"
HANDOFF="$OUT_DIR/handoff-delta-$DAY.shadow.md"
MEMORY="$OUT_DIR/memory-instructions-$DAY.shadow.md"
LOG="$OUT_DIR/work-diary-$DAY.agy.log"
PROMPT="$PROJECT/backend/scripts/daily-diary-prompt.md"

cd "$PROJECT/backend"
PRIOR_DAY="$(TZ=Europe/Paris date -d "$DAY -1 day" +%F)"
PRIOR="$OUT_DIR/work-diary-$PRIOR_DAY.shadow.md"
"$NODE_BIN" scripts/daily-diary-data.mjs --date="$DAY" --project="$PROJECT" \
  --prior-diary="$PRIOR" --diary-dir="$OUT_DIR" \
  --memory-roots="/home/bot/.claude/projects,/home/bot/.claude/memory" \
  --conversation-imports="/home/bot/.codex-import" --output="$DATA"

cd "$PROJECT"
"$NODE_BIN" "$PROJECT/backend/scripts/lib/agy-print.mjs" \
  --bin="$AGY_BIN" --model="$AGY_MODEL" --timeout=240 \
  --prompt-file="$PROMPT" --input-file="$DATA" --output="$RAW" > "$LOG" 2>&1

"$NODE_BIN" "$PROJECT/backend/scripts/split-daily-diary-output.mjs" "$RAW" "$REPORT" "$HANDOFF" "$MEMORY"

chmod 600 "$DATA" "$RAW" "$REPORT" "$HANDOFF" "$MEMORY" "$LOG"
echo "Antigravity 日记影子产物：$REPORT"
echo "Agent 接手增量影子产物：$HANDOFF"
echo "明确记忆指令影子产物：$MEMORY"

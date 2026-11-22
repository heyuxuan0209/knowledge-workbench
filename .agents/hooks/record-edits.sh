#!/bin/bash
# PostToolUse 钩子：把本会话改过的文件路径记到 /tmp
# 供 Stop 钩子（liuhen-stop-check.sh）判断"改过文件但没留痕"
in=$(cat)
sid=$(printf '%s' "$in" | jq -r '.conversationId // .session_id // "unknown"')
fp=$(printf '%s' "$in" | jq -r '.toolCall.args.Path // .toolCall.args.TargetFile // .toolCall.args.path // .tool_input.file_path // empty')
if [ -n "$fp" ]; then
  printf '%s\n' "$fp" >> "/tmp/agy-kw-edits-$sid"
fi
printf '{}\n'
exit 0

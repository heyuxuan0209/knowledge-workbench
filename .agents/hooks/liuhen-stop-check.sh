#!/bin/bash
# Stop 钩子：留痕自查提醒（每会话最多一次）
# 触发条件：正常结束回合、本会话改过文件且没动过 DECISIONS.md / process-log.md
in=$(cat)
sid=$(printf '%s' "$in" | jq -r '.conversationId // .session_id // "unknown"')
cont=$(printf '%s' "$in" | jq -r '.continuationActive // false')
reason=$(printf '%s' "$in" | jq -r '.terminationReason // "NO_TOOL_CALL"')
edits="/tmp/agy-kw-edits-$sid"
mark="/tmp/agy-kw-reminded-$sid"

# 非正常结束或已处于 Stop 续跑中 → 放行
if [ "$cont" = "true" ] || [ "$reason" != "NO_TOOL_CALL" ]; then
  printf '{}\n'
  exit 0
fi

# 本会话没改过任何文件（纯问答/纯阅读）→ 不提醒
if [ ! -s "$edits" ]; then
  printf '{}\n'
  exit 0
fi

# 本会话已提醒过一次 → 不再唠叨
if [ -f "$mark" ]; then
  printf '{}\n'
  exit 0
fi

# 本会话已经动过留痕文件 → 说明留痕发生了，不提醒
if grep -qE 'DECISIONS\.md|process-log\.md' "$edits"; then
  printf '{}\n'
  exit 0
fi

touch "$mark"
cat <<'EOF'
{"decision":"continue","reason":"【留痕自查·本会话仅此一次提醒】结束前自查：本轮是否发生了【决策＝做了取舍、有被放弃的备选方案】或【踩坑＝形成可复用经验/重大踩坑】？\n- 留痕门槛：普通 Bug 修复、权限位、路径、部署细节只写 commit，不进 ADR、不进 process-log；禁止为了通过本检查硬凑条目。\n- 有决策 → docs/DECISIONS.md 末尾追加 ADR：查末尾最新号+1；只记取舍/思考逻辑/踩坑，不记改动清单；只用 Edit 追加，禁止整体重写。\n- 有踩坑 → docs/process-log.md：Edit 锚定标题行插入其下，带会话标记（如 [feed]），带数字和真实情绪，填「能长出的选题」栏。\n- 都没有 → 直接结束。『本轮无需留痕』是完全合法的答案。\n最后在收尾汇报里加一行：『本轮留痕：ADR-xxx / process-log x 条 / 无』。"}
EOF
exit 0

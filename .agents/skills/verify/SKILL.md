---
name: verify
description: 本项目（knowledge-workbench）的端到端验证方法：通过 :5173 隧道预览或离线调试 + Playwright 驱动真实 UI
---

# Knowledge Workbench 验证手册

## 启动与预览（对齐 CLAUDE.md 拓扑）

Mac 的 `localhost:3000` 默认是 **SSH 隧道 → VPS 生产后端**，不要在 Mac 随意手起 `node src/server.js` 抢占 3000 端口。

```bash
# 前端改动（推荐，连接线上真数据）：起 vite dev，/api 自动代理到 localhost:3000 隧道
lsof -nP -iTCP:5173 -sTCP:LISTEN || (cd frontend && npm run dev &)
```

- **仅改 `frontend/**`**：直接开 `http://localhost:5173` 热重载验证。
- **改了 `backend/**` 接口逻辑**：本地隧道预览看不到未部署改动；要么说明需部署到 VPS 验证，要么用桌面 `KW-本地开发.command` 临时停隧道做离线逻辑调试（数据为旧快照，退出后须恢复隧道）。

## 浏览器驱动

系统无全局 playwright，用临时目录：

```bash
mkdir -p /tmp/verify-kw && cd /tmp/verify-kw && npm init -y && npm i playwright
npx playwright install chromium --only-shell   # 首次需要
```

驱动脚本要点（页面 `http://localhost:5173`，UI v2 前缀为 `.wb-*`）：
- 导航：`.wb-nav-item:has-text("素材"|"信源"|"主题"|"创作"|"设置")`；折叠 `.wb-nav-toggle` / `.wb-panel-toggle`
- Feed：`.wb-fcard`、选中分析 `.wb-btn-outline`、`.wb-focus-row` 展开、`.wb-ideas-toggle` 选题、`.wb-acquire input`
- 右栏：`开始分析 →`、`.wb-msg.ai`、`.wb-msg-save(.saved)`、`.wb-chat-input` + `.wb-send`
- 素材/信源：`.wb-note-excerpt`/`.wb-note-del`、`.wb-src-preview`、`.wb-modal`（弹窗）、`.wb-toast`
- 创作台：`.wb-seg-btn`、`.wb-draft`（textarea，用 `inputValue` 读）、`.wb-insert-btn`
- 删除类操作有 `confirm()`：`page.on('dialog', d => d.accept())`
- SSE 对话真实调 DeepSeek，等待 `.wb-msg-save` 出现（timeout ≥ 90s）
- ⚠ 隧道预览连的是线上真数据，验证产生的新笔记/订阅记得在结束后清理。

## 坑

- 路径含中文目录「项目」：脚本入口判断不能用 `import.meta.url === 'file://'+argv[1]`（百分号编码不相等），要用 `fileURLToPath` 对比。
- 离线快照直查：`node:sqlite`（`new DatabaseSync('./data/app.db')`，在 `backend/` 下）。
- 数据同步脚本会调 DeepSeek 翻译（花钱），验证时别随手跑全量 sync。

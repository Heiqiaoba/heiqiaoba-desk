# AI 协作规范（AGENTS.md）

> 本项目是 HeiQiaoBa 的 macOS 桌面小工具（定时喝水提醒 + 记录事情）。供 AI 助手与人类协作者共同遵守。

## 项目定位

- macOS 桌面端应用，常驻小窗口。
- 核心功能：定时提醒喝水、快速记录事情。
- 本地优先：数据保存在本机，不依赖后端与登录。

## Commit Message 规范（中英双语，强制）

每条提交信息必须中英双语，格式：

```
<type>: <中文一句话概述> / <English one-line summary>
```

- `type`：`feat` / `fix` / `docs` / `chore` / `refactor` / `style` / `perf` / `test`
- 主题行中文在前、英文在后，用 ` / ` 分隔，说同一件事；每边不超过 72 字符，不加句号
- 正文多条改动时逐行中英对照；引用文件/模块名保持原样
- 禁止：只有中文或只有英文；无信息量主题；一次提交混合多个不相关改动

## 其它约定

- **分支**：功能开发在 `feature/<主题>` 分支，验证通过后合并回 `main`
- **验证**：提交前按项目实际脚本跑 typecheck / lint / build / test
- **命名**：仓库与项目名统一为 `heiqiaoba-desk`
- **数据**：用户数据仅本地存储，不上传、不写入仓库

## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues (`Heiqiaoba/heiqiaoba-desk`). See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role triage vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

single-context（一个仓库共用一份根目录的 `GLOSSARY.md`，架构决定放 `docs/adr/`）。See `docs/agents/domain.md`.

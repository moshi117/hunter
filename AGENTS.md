# HUNTER · 项目 AI 开发规范

任何在本仓库工作的 AI 编程助手，请先遵守以下规则：

1. **工程规范**：遵循 [AI_ENGINEERING_SPEC.md](docs/AI_ENGINEERING_SPEC.md) 中的工程级代码准则（先方案后编码、类型安全、参数化/数据驱动、物理放 `_physics_process`、模块化拆分、UI 焦点与防跳顶、防御性编程与中文核心注释）。
2. **公开文本机密词检查**：改动公开 HUD、商店、街区、百科、交谈或剧情文本时，严禁出现 `tools/qa/lint_story.gd` 规定的机密词汇。
3. **选择性提交**：仓库中若存在未提交的美术/敌人 WIP 文件，请保持原样，只 `git add` 本次任务实际修改或新增的文件。
4. **验证门禁**：每次功能或修复完成后，运行：
   - `powershell -ExecutionPolicy Bypass -File tools\regress.ps1`（需全绿 `REGRESSION OK`）
   - 如需更新试玩包，运行 `powershell -ExecutionPolicy Bypass -File tools\build.ps1 -Name HUNTER-M1-Playtest -AllowDirty`
5. **桌面试玩入口**：本机试玩包验收通过后，把 Windows 桌面的 `HUNTER 试玩.lnk` 指向新版 `HUNTER.exe`，并回读核对目标与工作目录。
6. **角色立绘**：默认优先使用内置 GPT 生图完成正式立绘与修图。本地 ComfyUI 作为备选，按任务需求或用户指定使用。

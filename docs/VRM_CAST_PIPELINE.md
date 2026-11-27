# VRoid / VRM 双引擎通用 3D 角色管线

本方案用于替换当前的程序化低模小人，同时保留「后期平滑迁移至 Unity URP + UniVRM 1.x」的完全兼容性。

---

## 1. 目录与文件约定（Godot / Unity 双端通用）

| 路径 | 用途 | 是否进 Git |
| :--- | :--- | :--- |
| `art/vrm_source/<id>.vroid` | VRoid Studio 可编辑工程母版 | 否（本地源资产） |
| `art/vrm_source/<id>.vrm` | VRoid 导出的 **VRM 1.0** 标准模型（未来直接拖进 Unity 用） | 否（本地源资产） |
| `art/characters/cast/<id>.glb` | Blender 批处理转换后的 Godot 4 专用 `.glb`（含标准化动作） | 按角色逐批加入 |
| `<exe同级或工程根>/custom_vrm/<id>.glb` 或 `.vrm` | **热插拔测试目录**：随手把导出的 VRM / GLB 扔进去，免重新打包进游戏即刻查看效果 | 否（已加 `.gitignore`） |

> 角色 `<id>` 必须严格对应 [VRM_CHARACTER_SPECS.json](VRM_CHARACTER_SPECS.json) 与 [ai_personas.json](../data/rpg/ai_personas.json) 中的键名（例如 `misaka_mikoto`、`accelerator`、`mugino_shizuri`）。

---

## 2. 5 档标准体型母版工作流（VRoid Studio）

1. 先在 **VRoid Studio** 里按 [VRM_CHARACTER_SPECS.json](VRM_CHARACTER_SPECS.json) 建好 5 个通用母版 `.vroid`：
   - `template_petite_girl.vroid`（娇小少女：1.24m–1.49m）
   - `template_school_girl.vroid`（标准中学少女：1.52m–1.64m）
   - `template_tall_woman.vroid`（高挑御姐：1.66m–1.74m）
   - `template_teen_boy.vroid`（少年/青年：1.65m–1.74m）
   - `template_adult_male.vroid`（成年男性/长者：1.72m–1.87m）
2. 制作新角色时，直接复制对应体型母版，导入 GPT 生成或 BOOTH 免费获取的对应阵营制服贴图（常盘台夏装 / 栅川水手服 / 风纪臂章 / 警备背心 / 白大褂等），只需精调 **发型 + 瞳色 + 标志配饰**。
3. 导出时统一选择 **VRM 1.0**，同时留存 `<id>.vroid` 与 `<id>.vrm`。

---

## 3. Blender 批处理转换到 Godot 4

1. 将导出好的 `<id>.vrm` 放进 `art/vrm_source/`。
2. 在仓库根目录运行批处理脚本：
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\art\convert_vrm_batch.ps1 -ImportGodot
   ```
   - 脚本会按 `VRM_CHARACTER_SPECS.json` 中的 `height_m` 自动把角色缩放到精准身高、脚底落到 `Y = 0`、面朝统一方向，并为 VRM 标准人形骨骼烘焙基础循环动作（`Idle`、`Walk`、`Talk`、`Punch1`、`Stagger`），最后输出到 `art/characters/cast/<id>.glb`。
3. 无需重启大改代码：
   - **街区 NPC**：[rpg_interactions.gd](../world/rpg_interactions.gd) 优先加载 `CastAvatarLoader.instantiate_avatar(id)`，哪个角色有了 VRM/GLB 就自动换上去，其余角色继续用原有兜底模型。
   - **模型查看器**：在游戏里按 `V`（或菜单点「模型查看」），下拉列表会自动出现所有已装入的 VRM/GLB 角色，可按 `F` 拉近面部特写检查五官、发丝与制服贴图。

---

## 4. 后期迁移 Unity 指南

将来整套工程切换到 Unity 时，**完全保留以下现成资产，无需重做**：
- `art/vrm_source/*.vrm` + `*.vroid`（用 UniVRM 1.x 直接导入为 Humanoid + MToon / lilToon 材质）
- `art/portraits/*.png`（全部 268 张 1024×1536 多表情立绘）
- `data/rpg/ai_personas.json`、`bonds.json`、`night_contacts.json`
- `custom_bgm/` 本地歌单配置逻辑

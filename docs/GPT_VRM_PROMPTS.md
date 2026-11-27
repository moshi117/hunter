# GPT / Codex 协作提示词套件（VRoid / VRM 管线 + 未来 Unity 迁移）

以下三段提示词已结合当前仓库的真实路径与角色表写死约束，可直接整段复制发给 GPT / Codex 执行。

---

## 提示词 1：生成 VRoid 阵营制服 / 瞳孔 / 标志贴图套件（第一波 8 位主角优先）

> 适用场景：让 GPT 调用图像工具并对照考据文档，绘制能直接导入 VRoid Studio 贴图槽位的干净高精 2D PNG 素材，彻底替代低模纯色方块质感。

```text
请先阅读以下仓库内的考据与规格文件，不要自己杜撰设定：
- docs/lore/science_dark_side_dossier.md
- docs/lore/character_visual_sources.json
- docs/VRM_CHARACTER_SPECS.json

任务：为第一波 8 位核心角色生成可用于 VRoid Studio（1024x1024 / 2048x2048，透明或正交展开 UV）的贴图素材包，保存到 art/vrm_textures/ 目录下，分清文件夹：
1. art/vrm_textures/uniforms/
   - tokiwadai_vest_diffuse.png：常盘台中学夏装无袖针织马甲纹理（暖米色细针织纹，左侧胸口清晰绘制绿/蓝常盘台校徽刺绣，干净正交平面展开，无立体透视扭曲）
   - tokiwadai_skirt_pleats.png：灰黑色细百褶裙竖纹贴图（边缘柔和抗锯齿，带轻微织物暗纹）
   - sakugawa_sailor_collar.png：栅川中学水手服藏青领口与双白线细节贴图
   - judgment_armband_177.png：风纪委员第177支部臂章平面贴图（白底、两条斜绿条纹、清晰干净「JUDGMENT」字样）
   - accelerator_tee_chevron.png：一方通行经典黑白几何折线（> / < 错位斜条纹）上衣平铺贴图
2. art/vrm_textures/eyes/
   - 生成 6 张 1024x1024 透明底对称双瞳虹膜贴图，分别对应：
     - iris_misaka_brown.png（御坂美琴·琥珀栗棕高光瞳）
     - iris_shokuhou_star.png（食蜂操祈·金棕瞳含清晰四角星高光）
     - iris_accelerator_red.png（一方通行·冷冽收缩红瞳）
     - iris_saten_teal.png（佐天泪子·清透深海蓝绿瞳）
     - iris_frenda_emerald.png（芙兰达·透亮翠绿瞳）
     - iris_mugino_amber.png（麦野沉利·锐利琥珀金瞳）
3. art/vrm_textures/hair_ramps/
   - 生成 256x256 二次元发丝天使环渐变贴图（brown_warm.png、silver_cool.png、blonde_gold.png、black_blue.png）。

硬性要求：
- 严格采用日系赛璐璐平涂+干净织物微噪点质感，严禁出现照片级写实布料或透视畸变；
- 衣服贴图必须是平铺 UV 纹理而非人物全身立绘；
- 全部输出后，写一份 art/vrm_textures/MANIFEST.md 对照表，写明每张图应导入 VRoid Studio 的哪个服装/五官槽位与推荐色彩混合值。
```

---

## 提示词 2：Blender 挂载专属配饰 + 批量转 GLB + Godot 模型查看器自动验收

> 适用场景：当阁下在 VRoid Studio 捏好 `<id>.vrm`（放在 `art/vrm_source/`）后，让 GPT 在 Blender 里补齐 VRoid 较难捏出的特殊道具，再一键批转 `GLB` 并跑通 `character_viewer` 截图验货。

```text
请检查当前仓库 C:\Users\15643\Documents\Codex\2026-11-26\new-chat\work\hunter-model-demo 的以下文件：
- docs/VRM_CHARACTER_SPECS.json
- docs/VRM_CAST_PIPELINE.md
- tools/art/convert_vrm_to_godot.py
- tools/art/convert_vrm_batch.ps1
- world/cast_avatar_loader.gd
- character_viewer.gd

任务：
1. 检查 art/vrm_source/ 下已有的全部 .vrm 模型，对照 docs/VRM_CHARACTER_SPECS.json 中的 accessories 列表，编写或运行 Blender 4.5（位于 ..\blender-tooling\blender-4.5.3-windows-x64\blender.exe，使用 ..\hunter-blender-vrm-profile）Python 后处理脚本，为特定角色挂载或修正精细配饰（例如：一方通行的颈部白色电极项圈、初春饰利的头顶花环、白井黑子的大腿四箭矢绑定带、木原数多脸颊纹身贴花等），挂载时必须绑定到对应 VRM 骨骼（Head / Neck / LeftUpperLeg）的顶点组或父骨骼。
2. 对已导出的 VRM 统一调整 toon 材质参数，确认 Alpha 通道发丝与睫毛边缘不发黑、不穿插，保持与现有卡通着色风格协调。
3. 运行：
   powershell -ExecutionPolicy Bypass -File tools\art\convert_vrm_batch.ps1 -ImportGodot
   确认所有角色成功导出至 art/characters/cast/<id>.glb。
4. 运行回归与专项检查：
   powershell -ExecutionPolicy Bypass -File tools\regress.ps1
   并使用 Godot --headless 或带渲染窗口启动 res://character_viewer.tscn 检查新角色在「全身 / 近景 / Idle / Walk」下的观感与比例（身高、脚底贴地、朝向正前方、脸部阴影），输出截图报告给我验收。
```

---

## 提示词 3：未来迁移 Unity URP + UniVRM 1.x + lilToon 工程脚手架

> 适用场景：将来准备正式迁移至 Unity 开发时，把本仓库的美术与策划数据完整无损迁入 Unity。

```text
我想把基于 Godot 4 原型项目 C:\Users\15643\Documents\Codex\2026-11-26\new-chat\work\hunter-model-demo 的全套角色资产与 RPG 数据迁移至 Unity（URP + UniVRM 1.x + lilToon）。

请不要破坏原 Godot 仓库，在一个全新的 Unity 工程目录中建立标准化导入与绑定脚本：
1. 资产迁入规范：
   - 3D 角色源码：直接拷贝 art/vrm_source/*.vrm（VRM 1.0）到 Assets/Art/Characters/VRM/，通过 UniVRM 1.0 Importer 自动生成 Humanoid Avatar、Expression、SpringBone，并可选批处理替换为 lilToon 着色器保留卡通高光与边缘光。
   - 多表情立绘：拷贝 art/portraits/*.png（共 268+ 张 1024x1536 透明 PNG）到 Assets/Art/Portraits/，保持 <character_id>_<emotion>.png 命名与 10 情绪回退顺序（ArtLibrary 规则）。
   - 人设与剧情数据：直接复用 data/rpg/ai_personas.json、bonds.json、night_contacts.json 与 docs/VRM_CHARACTER_SPECS.json，不要改字段 key。
2. 编写 C# 资产索引器与角色装配器（AvatarCatalog.cs + PortraitResolver.cs）：
   - 按 character_id 自动绑定对应 Humanoid VRM Prefab、AnimatorController（共用同一套人形动作状态机）、以及 10 情绪立绘 Sprite。
   - 复刻原版 OpenAI/DeepSeek 自由对话客户端（AiChatClient.cs）与负好感突袭触发器（HostilityDirector.cs），配置依旧保存在 Application.persistentDataPath/ai_api_config.json。
3. 生成完整迁移对照清单与验证 Editor 脚本（校验 45 位角色的 VRM、立绘、AI 人设三者 ID 一一对齐，缺失项高亮警告）。
```

---

## 提示词 4：Wave 2/3 阵营制服 + 特色虹膜 + 面部特征贴图套件

> 适用场景：上一批 15 张 VRoid 贴图已经验收入库，现在让 GPT 补齐第二/三批高人气阵营（警备员战术背心、研究员白大褂、风纪西装、茵蒂克丝金边修女袍、木原数多脸颊纹身、猎虎/定规/垣根虹膜）。

```text
请先阅读仓库中的以下文件，不要更改原有键名：
- art/vrm_textures/MANIFEST.md
- docs/VRM_CHARACTER_SPECS.json
- docs/lore/science_dark_side_dossier.md

任务：延续 art/vrm_textures/ 的正交 UV 赛璐璐标准，新增 art/vrm_textures/wave2/ 贴图包（全部做尺寸、RGBA 通道与对称自检并更新 MANIFEST.md）：
1. art/vrm_textures/wave2/uniforms/
   - anti_skill_vest_diffuse.png（2048x2048 RGBA，警备员蓝黑凯夫拉战术背心正交展开 + 反光肩章与 Anti-Skill 字样，配黄泉川/铁装）
   - doctor_coat_diffuse.png（2048x2048 RGBA，干净挺括白大褂翻领 + 胸口研究员工作牌，配小萌/相原/冥土追魂/木原幻生）
   - index_habit_diffuse.png（2048x2048 RGBA，白色移动教会修女长袍 + 醒目金色刺绣滚边与大别针纹样）
   - school_dark_coat_diffuse.png（2048x2048 RGBA，暗部高领短外套与战术束带，配垣根帝督/结标淡希/心理定规/清ヶ太郎丸）
2. art/vrm_textures/wave2/eyes/（各 1024x1024 透明底对称双瞳 RGBA，中心 (0.25,0.5) 与 (0.75,0.5)）
   - iris_kakine_amber.png（垣根帝督·冷傲浅金琥珀瞳）
   - iris_index_emerald.png（茵蒂克丝·清亮翠绿高光瞳）
   - iris_gunha_steely.png（削板军霸·热血亮灰蓝定瞳）
   - iris_kinuhata_olive.png（绢旗最爱·灰绿微困感瞳）
   - iris_last_order_amber.png（最后之作·大而清亮的蜜棕小姑娘瞳）
3. art/vrm_textures/wave2/face_marks/
   - kihara_amata_tattoo_overlay.png（1024x1024 透明底，仅保留右侧/对应人脸左颊区域的黑色几何尖刺纹身叠加层，按 AvatarSample_C Face_00 UV 对齐）
```

---

## 提示词 5：精修此前验收发现的 3 张微瑕多表情立绘 + 高戏份角色补齐 8 表情

> 适用场景：顺手把上一轮立绘验收查出的 3 处小瑕疵修完美，同时为高人气配角补全愤怒/坏笑/流汗表情。

```text
请检查仓库 C:\Users\15643\Documents\Codex\2026-11-26\new-chat\work\hunter-model-demo\art\portraits\ 以及 art_library.gd 的 10 表情清单（neutral, smile, laugh, smug, surprise, serious, angry, shy, think, sweat）。

任务：只局改面部神态（锁定发型、轮廓与服饰与各自 neutral 图严格一致），处理以下两件事：
1. 修复上一轮验收的三张轻微瑕疵（原地覆盖并在 scratch/ 输出原图 vs 精修对比条方便验收）：
   - kamijou_touma_laugh.png：去掉原先过重的八字困扰眉与冷汗，改为少年感爽朗自信的露齿大笑（保留创可贴与五官比例）。
   - iizumi_rita_angry.png：相比 serious 再进一步拉开反差，压锐倒竖眉与眼角高光、加深眼白阴影表现杀意（不改变白色口罩遮挡位置）。
   - shirai_kuroko_smug.png：加大坏笑与得意感（微斜眼角 + 挑眉 + 带点狡黠的歪嘴笑），让风纪委员捉弄或审视人时的神采更鲜明。
2. 为以下高戏份 Wave-2/3 角色从 5 表情补齐至 7–8 表情（任选最贴合人设的 smug / angry / laugh / sweat 槽位）：
   - last_order（补 angry 气鼓鼓、sweat 慌张）
   - kongou_mitsuko（补 laugh 高傲大小姐笑、smug 自信笑）
   - kihara_gensei（补 smug 狂气科研冷笑、angry 阴沉威压）
   - kouzaku_mitori（补 smug 嘲讽笑、angry 冰冷怒容）
3. 完成后执行 Godot --headless --import 验证无报错。
```

---

## 提示词 6：Blender 4.5 专属发型微雕与近景视觉抛光脚本

> 适用场景：把第一波 8 位主角（已在 `art/characters/cast/`）再往高还原度拔高一档，比如微调上条当麻的刺猬头层次、食蜂操祈长波浪发与御坂美琴清爽及肩发尾。

```text
请检查仓库中的：
- tools/art/customize_vrm_cast.py
- tools/art/convert_vrm_to_godot.py
- art/characters/cast/*.glb
- docs/VRM_CHARACTER_SPECS.json

任务：在不破坏骨架权重与 NLA 5 组动作轨道的前提下，在 Blender 4.5 Python 后处理中提升关键角色的 3D 剪影还原度：
1. 为 misaka_mikoto 与 shirai_kuroko 优化发梢长度或双马尾束：对 misaka_mikoto 将后发长束（低于下巴/肩线的垂发顶点）温和收短至齐肩长度（preserve UV seam），对 shirai_kuroko 适当提高两侧双马尾高度（z 向微抬并加卷度）。
2. 为 kamijou_touma 在 Head 骨骼下雕刻顺滑融入黑发材质的多撮锐角动漫发簇（共用原 Hair_00 贴图材质而不使用纯灰几何块），形成接近原著的刺猬头天顶轮廓。
3. 接入 Prompt 4 生成的 art/vrm_textures/wave2/ 贴图到 tools/art/customize_vrm_cast.py，重跑全批导出与 Godot --import，并通过 res://character_viewer.tscn 截出前、侧、近景三视图拼图供验收。
```

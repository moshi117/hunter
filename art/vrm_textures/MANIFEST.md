# HUNTER · VRoid Studio 角色贴图包

这批共 15 张 PNG。服装为正交 UV 材质，虹膜为双瞳 RGBA，发丝为烘焙天使环的彩色主纹理。校徽采用本次指定的绿蓝刺绣配色，臂章左侧保留两条斜绿线，字样为 `JUDGMENT` 与 `177`。

角色、服装与配色以仓库的[科学侧与暗部考据](../../docs/lore/science_dark_side_dossier.md)、[视觉参考索引](../../docs/lore/character_visual_sources.json)和[角色规格](../../docs/VRM_CHARACTER_SPECS.json)为准。制服与发丝纹理可共用，表内色值供首次导入时校准。

## 导入方法

1. 在目标服装、五官或发型材质中打开 **Edit Texture**。先右键原图导出 **Export**，需要核对 UV 岛时另存一份 **Export Guides**。
2. 本包保留指定的正方形交付尺寸，UV 位置使用归一化坐标。如果槽位原图是长方形，把整张 PNG 重采样到原图的宽和高，保持整幅画布，关闭等比锁定，使用 Lanczos 或双三次插值并保留 Alpha。仓库的 VRoid 示例中，T-Shirt 为 1024 × 2048，Irises 为 1024 × 512，发丝材质为 512 × 1024。实际尺寸以当前槽位导出的 PNG 为准。
3. 点 **Layers → Import**，以正常混合打开。整件替换层导入后隐藏原纹理。领口和臂章保留底衣，叠在底衣之上。五官和发丝色彩已烘焙，导入时关闭 **Apply color when editing** 或该层的 **Use Color Calibration**。若保留 Overlay 校色，使用中性 `#808080`。
4. 至少检查正面、背面和左侧面。领口贴在白色短袖底衣上，建议以领巾槽另配角色模板的领巾。自定义上衣、体型和旧版移植服装的 UV 可能有差异，先和导出的 Guide 核对胸口、领圈与袖口。

操作参考 [VRoid 服装贴图导入](https://vroid.pixiv.help/hc/en-us/articles/4412631345049-Dressing-up-a-character-importing-textures-for-outfits)、[图层和 UV Guide](https://vroid.pixiv.help/hc/en-us/articles/4405436884633-I-want-to-learn-more-about-layers)、[颜色校正](https://vroid.pixiv.help/hc/en-us/articles/4405438979225-I-want-to-know-more-about-Color-Calibration)和[头发的主纹理与高光](https://vroid.pixiv.help/hc/en-us/articles/900005965706-How-to-edit-hair-color-and-texture-material)。

## Uniforms · 服装与配件

| 文件 | 尺寸 | VRoid Studio 槽位与放置 | 推荐混合与色值 |
| --- | --- | --- | --- |
| [tokiwadai_vest_diffuse.png](uniforms/tokiwadai_vest_diffuse.png) | 2048 × 2048 RGBA | **Outfit → Tops → Uniform Vest (Short Sleeve) → Edit Texture**。按官方短袖模板布置，袖片与领片为白衬衫，马甲罩在躯干上。校徽中心在 UV 的 `(0.618, 0.535)`，即穿着者左胸 | 正常 100%，Base `#FFFFFF`，Shade `#C6B9BF` |
| [tokiwadai_skirt_pleats.png](uniforms/tokiwadai_skirt_pleats.png) | 2048 × 2048 RGB | **Outfit → Bottoms → Uniform Skirt → Edit Texture**。水平重复的炭灰细百褶材质，满画布覆盖裙片和接缝 | 正常 100%，Base `#FFFFFF`，Shade `#B8B7CA` |
| [sakugawa_sailor_collar.png](uniforms/sakugawa_sailor_collar.png) | 2048 × 2048 RGBA | **Outfit → Tops → T-Shirt → Edit Texture**。白色短袖底衣的叠加层，含正面 V 领与背面披肩，沿边各两道白线 | 正常 100%，底衣 Base `#FFFFFF`，Shade `#BBC4DA` |
| [judgment_armband_177.png](uniforms/judgment_armband_177.png) | 1024 × 1024 RGBA | **Outfit → Tops → 对应上衣 → Edit Texture**。平面贴花母图，沿穿着者左上臂外侧套用。导出相应上衣 Guide，在外部图层将臂章移到左袖 UV 岛再导入。需要实体边缘时，可将同图贴到绑定左上臂的窄带网格 | 正常 100%，Base `#FFFFFF`，Shade `#C7D0C8` |
| [accelerator_tee_chevron.png](uniforms/accelerator_tee_chevron.png) | 2048 × 2048 RGBA | **Outfit → Tops → T-Shirt → Edit Texture**。上方为前片，下方为后片，沿样模的两组 UV 岛布置黑白折线 | 正常 100%，Base `#FFFFFF`，Shade `#C1C4D0` |

## Eyes · 透明双虹膜

统一使用 **Face → Irises → Edit Texture**。关闭原有虹膜图层。六张图均含自带高光，有重复高光时降低 **Eye Highlights** 的图层不透明度。保留 Scleras、Eyeline 与 Eyelashes 各自的原槽位。虹膜中心在 UV 的 `(0.25, 0.5)` 和 `(0.75, 0.5)`，两侧严格水平镜像。

| 文件 | 尺寸 | 角色与标志 | 推荐混合与参考瞳色 |
| --- | --- | --- | --- |
| [iris_misaka_brown.png](eyes/iris_misaka_brown.png) | 1024 × 1024 RGBA | 御坂美琴，栗棕虹膜与浅琥珀弧光 | 正常 100%，关闭校色，瞳色参考 `#6D452C` |
| [iris_shokuhou_star.png](eyes/iris_shokuhou_star.png) | 1024 × 1024 RGBA | 食蜂操祈，金棕虹膜与清晰四角星 | 正常 100%，关闭校色，瞳色参考 `#C8963E` |
| [iris_accelerator_red.png](eyes/iris_accelerator_red.png) | 1024 × 1024 RGBA | 一方通行，冷红虹膜与收束小瞳孔 | 正常 100%，关闭校色，瞳色参考 `#BA3C43` |
| [iris_saten_teal.png](eyes/iris_saten_teal.png) | 1024 × 1024 RGBA | 佐天泪子，深海蓝绿虹膜与清透下弧光 | 正常 100%，关闭校色，瞳色参考 `#355D6E` |
| [iris_frenda_emerald.png](eyes/iris_frenda_emerald.png) | 1024 × 1024 RGBA | 芙兰达，翠绿虹膜与浅玉色高光 | 正常 100%，关闭校色，瞳色参考 `#50A888` |
| [iris_mugino_amber.png](eyes/iris_mugino_amber.png) | 1024 × 1024 RGBA | 麦野沉利，深琥珀金虹膜与收束瞳孔 | 正常 100%，关闭校色，瞳色参考 `#9B7A38` |

## Hair ramps · 发丝天使环

统一使用 **Hairstyle → Edit Hairstyle → 选中发束或材质 → Edit Texture → Base／Main**。用于带沿发长方向 UV 的发片材质。刘海和后发可共用同一材质。天使环已在主纹理中烘焙，动态 **Highlight Color** 建议从 `#000000` 起步，避免重复出光。

| 文件 | 尺寸 | 对应材质 | 推荐混合与轮廓色 |
| --- | --- | --- | --- |
| [brown_warm.png](hair_ramps/brown_warm.png) | 256 × 256 RGB | 御坂美琴的暖栗棕主纹理，麦野沉利和白井黑子可作为定制底色 | 正常 100%，关闭主色校正，Outline `#3A2724` |
| [silver_cool.png](hair_ramps/silver_cool.png) | 256 × 256 RGB | 一方通行的冷银白主纹理 | 正常 100%，关闭主色校正，Outline `#758196` |
| [blonde_gold.png](hair_ramps/blonde_gold.png) | 256 × 256 RGB | 食蜂操祈和芙兰达的暖金主纹理 | 正常 100%，关闭主色校正，Outline `#755737` |
| [black_blue.png](hair_ramps/black_blue.png) | 256 × 256 RGB | 佐天泪子、上条当麻、初春饰利的黑发底材 | 正常 100%，关闭主色校正，Outline `#171B26` |

## 首批角色的装配范围

| 角色 | 本包可用素材 | 规格参考 |
| --- | --- | --- |
| 御坂美琴 | 常盘台马甲与裙、栗棕虹膜、暖棕发丝 | `tokiwadai_summer` |
| 白井黑子 | 常盘台马甲与裙、风纪臂章、暖棕发丝底材 | 若需配准，瞳色 `#72433D`，发色 `#A85D52`。9 月中旬出场仍按医院静养线 |
| 食蜂操祈 | 常盘台马甲与裙、星形金棕虹膜、金发 | `tokiwadai_summer` |
| 佐天泪子 | 栅川水手领、蓝绿虹膜、蓝黑发丝 | `sakugawa_sailor` |
| 初春饰利 | 栅川水手领、风纪臂章、深色发丝底材 | 瞳色 `#58443E`，发色 `#3D2F2B` |
| 上条当麻 | 蓝黑发丝 | 保留 `highschool_boy` 底衣，瞳色 `#4A5A6E` |
| 一方通行 | 黑白折线短袖、冷红虹膜、冷银发丝 | 9 月中旬出场仍按医院线 |
| 麦野沉利 | 琥珀金虹膜、暖棕发丝底材 | 保留 `item_casual`，发色 `#6A3A30` |
| 芙兰达 · 点名增补 | 翠绿虹膜、金发底材 | 角色规格列在 Wave 2，发色 `#E4C472` |

仓库的 Wave 1 还含原创主角久世律。他的白大褂和个人虹膜超出本次指定的 15 个文件。

## 制作与核验

三张内置 imagegen 底稿以「孤立单枚圆形虹膜、正交平视、透明边外、现代日系二阶赛璐璐、克制放射纹路」为共同提示。美琴用栗棕与蜜色下弧，一方通行用冷绯红与小瞳孔，佐天用深海蓝绿与清透下弧。食蜂、芙兰达和麦野的虹膜以新底稿重配色，星形高光、衣片分色、臂章文字与发丝色阶由参考图和 UV 图层定稿。衣服使用均匀细纹，无写实布料摄影底图。

PNG 文件做了尺寸、解码、Alpha 和镜像核验。一方通行短袖与六张虹膜按项目示例 VRM 的 UV 坐标检查。马甲参照 VRoid 的官方短袖展开图。软件导入界面与各自定义体型的实机试穿待核。


## Wave 2 · 服装、虹膜与面部标记

本批新增 10 张 PNG，全部为 RGBA。沿用原有角色 ID 和 `uniform_set` 键名。深色外套、警备背心和工作牌作为服装素材使用，角色的阵营与出场规则继续以考据资料和角色规格为准。

### Wave 2 服装 · 2048 × 2048 RGBA

| 文件 | 对应角色和键 | 槽位与 UV | 推荐混合与色值 |
| --- | --- | --- | --- |
| [anti_skill_vest_diffuse.png](wave2/uniforms/anti_skill_vest_diffuse.png) | 黄泉川爱穗 `yomikawa_aiho`、铁装缀里 `tessou_tsuzuri` · `anti_skill_vest` | **Outfit → Tops → T-Shirt → Edit Texture**。按仓库 `VRM1_Constraint_Twist_Sample` 的短袖 UV 布置无袖背心层，上方为前片，下方为后片。将背心用作独立外层，保留角色底衫。反光肩章和 `Anti-Skill` 字样已烘焙在漫反射图中 | 正常 100%，Base `#FFFFFF`，Shade `#B7C0D0` |
| [doctor_coat_diffuse.png](wave2/uniforms/doctor_coat_diffuse.png) | 月咏小萌 `tsukuyomi_komoe`、相原 `aihara`、冥土追魂 `heaven_canceller`、木原幻生 `kihara_gensei` · `doctor_coat` | **Outfit → Tops → Long Coat (High Neck) → Edit Texture**。参照官方示例的袖片、领带状 UV 岛和躯干展开，白色翻领、胸牌、口袋与衣扣为烘焙细节 | 正常 100%，Base `#FFFFFF`，Shade `#C9D3E3` |
| [index_habit_diffuse.png](wave2/uniforms/index_habit_diffuse.png) | 茵蒂克丝 `index_librorum` · `index_habit` | **Outfit → Tops → Long Coat (High Neck) → Edit Texture**。长袍袖口、领缘和衣摆有金线滚边，胸前有大型安全别针纹样 | 正常 100%，Base `#FFFFFF`，Shade `#C8CDDD` |
| [school_dark_coat_diffuse.png](wave2/uniforms/school_dark_coat_diffuse.png) | 垣根帝督 `kakine_teitoku`、结标淡希 `musujime_awaki`、心理定规 `measure_heart` · `dark_side_coat`。清ヶ太郎丸 `seike_taroumaru` · `scavenger_casual` | **Outfit → Tops → Long Coat (High Neck) → Edit Texture**。在同一展开上用 Alpha 收出短摆，保留高领、双束带和扣具。作为四人的共享夜装素材，个人标志服装按角色规格另配 | 正常 100%，Base `#FFFFFF`，Shade `#ADB5C9` |

长外套三张图使用同一套 [VRoid 官方 Long Coat (High Neck) 导图](https://vroid.pixiv.help/hc/en-us/articles/4405497325721-How-do-I-overlay-outfits)。移植到其他模板时，用 **Export Guide** 核对衣摆、翻领与袖口。对于背心和短摆衣的全身皮肤遮罩，保留袖外和衣摆下方本应露出的底衣或皮肤。方形短袖贴图需要匹配仓库示例的原生尺寸时，整图重采样到 1024 × 2048，保持透明通道。

### Wave 2 虹膜 · 1024 × 1024 RGBA

统一导入 **Face → Irises → Edit Texture**。正常混合 100%，关闭额外校色。坐标沿用第一波，双瞳中心分别为 `(0.25, 0.5)` 与 `(0.75, 0.5)`，两侧为逐像素镜像。槽位为原生 1024 × 512 时，整图重采样并保留 Alpha。

| 文件 | 角色 ID | 色彩参考 |
| --- | --- | --- |
| [iris_kakine_amber.png](wave2/eyes/iris_kakine_amber.png) | 垣根帝督 `kakine_teitoku` | `#856A38`，冷淡浅金琥珀，高光克制 |
| [iris_index_emerald.png](wave2/eyes/iris_index_emerald.png) | 茵蒂克丝 `index_librorum` | `#2FA67A`，清亮翠绿 |
| [iris_gunha_steely.png](wave2/eyes/iris_gunha_steely.png) | 削板军霸 `sogiita_gunha` | `#3D4652`，钢灰蓝上缘和冰蓝反光 |
| [iris_kinuhata_olive.png](wave2/eyes/iris_kinuhata_olive.png) | 绢旗最爱 `kinuhata_saiai` | `#5F7A58`，低对比灰绿 |
| [iris_last_order_amber.png](wave2/eyes/iris_last_order_amber.png) | 最后之作 `last_order` | `#765134`，蜜棕色虹膜与较大的亮瞳 |

### Wave 2 面部纹身 · 1024 × 1024 RGBA

[kihara_amata_tattoo_overlay.png](wave2/face_marks/kihara_amata_tattoo_overlay.png) 对应木原数多 `kihara_amata`。在 **Face → Skin → Face Skin → Edit Texture** 中放在原皮肤层上方，正常混合 100%。同样可把图层合成至仓库 `art/vrm_source/templates/AvatarSample_C.vrm` 的 `M00_000_00_Face_00_SKIN`。墨色来自左颊黑色尖刺参考，按该样模实际三角面回烘至 UV。像素范围为 x=610–787、y=559–780。人物左颊位于正视图右侧，眼窝、对侧面颊和嘴唇保留原肤色。

纹身参考 [木原数多官方角色页](https://toaru-project.com/index_1_2/chara/41.html)，面部 UV 使用 [VRoid Project 的 AvatarSample_C](https://hub.vroid.com/en/characters/1248981995540129234/models/8640547963669442173) 仓库副本。

### Wave 2 自检

- 十张图已核验 PNG 解码、准确尺寸与 RGBA 透明通道。五对虹膜做了逐像素镜像和中心位置检查。服装检查左右裁片轮廓、保留单侧工作牌和别针。纹身逐像素检查另一半透明，并在实际 `Face_00` 三角网格上做正面与 45° 投影检查。
- 虹膜沿用第一波生图底稿并逐张调色，高光和瞳孔按角色调整。服装在 UV 上分色绘制，保留正交裁片、细缝线与轻微布面纹理。纹身按官方左颊尖刺轮廓绘制并回烘。
- 服装已对照样模及官方导图。VRoid Studio 实机试穿待核。

### Godot 角色烘焙

`tools/art/customize_vrm_cast.py -- --wave2-textures` 重新烘焙 15 个受影响的角色。长外套直接使用 B/C 模板的 High Neck UV，A 模板使用按骨骼静止姿态重新配准的 B 模板衣片。警备背心单独套在底衣上，短袖布局映射至外层衣片，底色贴图和皮肤遮罩仍由角色的原材质提供。木原数多的纹身写入 C 模板面部材质。角色配置键、昼夜出场和阵营保持原样。

`tools/art/customize_vrm_cast.py -- --polish-hair` 重新生成御坂美琴、白井黑子和上条当麻。美琴和黑子沿用原发丝拓扑、UV 与骨骼权重。当麻的新增发簇借用现有发束 UV 和材质，并随 Head 骨骼运动。


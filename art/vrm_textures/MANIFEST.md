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


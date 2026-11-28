# 第八学区 · 教职员老街样板

官方资料将第八学区设定为教职员多于学生、旧街与新楼并置的街区，并列出《某科学的超电磁炮》第 22 话的老字号鲷鱼烧店。模型、门牌位置、站点和住宅门厅均为本项目原创设计。[学园都市官方地图](https://toaru-project.com/world/map/)

## 独立预览

```powershell
& $Godot --path . 'res://world/districts/d08/d08_preview.tscn'
```

从站前广场出发，沿道路西侧步行至鲷鱼烧店。到北端横道后过街，沿东侧走到教职员住宅门厅，再向南返回站前广场。靠近三个点位时可用 E 查看提示。预览采用正式玩家胶囊和追随摄像机。

## 地图接入

- 布置场景 `d08_layout.tscn` 独立包含街道、楼体、大楼碰撞和市政设施。接入区服的世界环境、玩家、地图及交互逻辑由调用方配置。
- `STATION_SPAWN`、`SHOP_DOOR`、`RESIDENCE_DOOR` 可分别接到到站落点、生活设施和室内门厅。样板目前供外部步行和查看场所，住宅室内入口由住房系统注册。
- `art/districts/d08/build_d08.py` 用 Blender 4.5 生成四件本地原创建筑，店铺与住宅分别做了屋顶轮廓、店窗格扇、遮阳棚、阳台、导角和入户雨篷。
- 站点与区域注册留给全城地图集成。当前样板可独立运行。
- 专项验证 `$Godot --headless --path . --fixed-fps 60 --script res://world/districts/d08/check_d08_preview.gd`。

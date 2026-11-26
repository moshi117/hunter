# T2：3D 物理插值 vs 120 Hz 物理实测对比与选型报告

## 1. 测试背景与方法

- **工程状态**：`project.godot` 基线为 60 Hz 物理步进且未开启 3D 物理插值。`act/fighter.gd` 与 `act/opponent.gd` 在 `_physics_process` 中更新物理位置，`act/arena.gd` 在 `_process` 中更新追踪镜头，`district.gd` 在 `_process` 中驱动第三人称街区漫游。
- **实测工具**：[bench_interp.gd](file:///C:/Users/15643/Documents/Codex/2026-11-26/new-chat/work/wt-t2/tools/qa/bench_interp.gd)
- **实测环境**：
  - 引擎：`Godot Engine v4.7.2.stable`（Windows，Forward Mobile / Vulkan，`NVIDIA GeForce RTX 3060 Ti`）
  - 渲染帧率：`--fixed-fps 144`（每渲染帧 `delta = 6.94444 ms`，实测 `render_dt_ms` 标准差 `0.0`）
  - 运动工况：训练场左平台无遮挡区域（`min_sweep = 1.0`），角色以 `6.2 m/s` 横向持续奔跑同时镜头以 `0.55 rad/s` 环绕旋转；预热 `72` 渲染帧后连续采样 `180` 渲染帧（`179` 组相邻帧位移差、`178` 组屏幕二阶差分）。
- **对比方案**：
  - **方案 A（基线）**：`60 Hz` 物理 + 无物理插值 + `_process` 直接读取 `global_position`
  - **方案 B（物理插值）**：`60 Hz` 物理 + `physics/common/physics_interpolation = true` + `_process` 使用 `get_global_transform_interpolated().origin` + `_process` 驱动的镜头节点设置 `PHYSICS_INTERPOLATION_MODE_OFF`
  - **方案 C（高频物理）**：`120 Hz` 物理 + 无物理插值

---

## 2. 144 Hz 渲染实测数据对比

### 2.1 角色世界位移与屏幕投影连续性（`ACT` 训练场横向奔跑 + 环绕镜头）

| 指标 | 方案 A（60 Hz 无插值） | 方案 B（60 Hz + 3D 物理插值） | 方案 C（120 Hz 无插值） |
| --- | ---: | ---: | ---: |
| 物理帧率 (`physics_hz`) | 60 Hz | 60 Hz | 120 Hz |
| `physics_interpolation` | `false` | `true` | `false` |
| 世界零位移停滞帧 (`<= 1e-6 m`) | 105 / 179 (**58.66%**) | 0 / 179 (**0.00%**) | 30 / 179 (**16.76%**) |
| 世界逐帧位移均值 (`mean`) | 0.04272 m | 0.04306 m | 0.04301 m |
| 世界逐帧位移标准差 (`stddev`) | 0.05089 m | **0.00000 m** | 0.01930 m |
| 世界逐帧位移极差 (`max - min`) | 0.10333 m (0 ~ 0.10333) | **0.00000 m** (0.04305 ~ 0.04306) | 0.05167 m (0 ~ 0.05167) |
| 世界位移变异系数 (`CV`) | 1.1912 | **0.0000** | 0.4487 |
| 屏幕投影逐帧位移均值 (`px`) | 4.87098 px | 0.00370 px | 1.39274 px |
| 屏幕投影逐帧位移标准差 (`px`) | 0.83581 px | **0.00178 px** | 1.25045 px |
| 屏幕投影逐帧位移极差 (`px`) | 2.09001 px (3.92 ~ 6.01) | **0.01114 px** (0.0006 ~ 0.0118) | 3.49043 px (0.68 ~ 4.17) |
| 屏幕二阶抖动均值 (`\|Δv_screen\|`) | 8.41620 px/帧 | **0.00581 px/帧** | 1.71449 px/帧 |
| 屏幕二阶抖动峰值 (`max`) | 10.12925 px/帧 | **0.00855 px/帧** | 5.17401 px/帧 |

> **现象解析**：
> - 在 **方案 A** 下，144 Hz 渲染每 `2.4` 帧仅有 `1` 帧更新物理位置，导致 `58.66%` 的渲染帧角色世界坐标停滞；与此同时环绕镜头在 `_process` 中逐帧旋转，使角色在屏幕投影上出现每帧约 `±5 px` 的往复锯齿跳变（二阶抖动均值 `8.41620 px`）。
> - 在 **方案 B** 下，角色每渲染帧世界位移稳定为 `0.04305 ~ 0.04306 m`（`6.2 / 144`），零停滞帧占比降至 `0.00%`，屏幕二阶抖动均值降至 `0.00581 px`（相比方案 A 下降约 1448 倍）。（其中 `screen_delta_px` 有 `7.26%` 低于 `0.001 px` 是因镜头与插值角色同步跟随后稳定锁定在屏幕中心附近。）
> - 在 **方案 C** 下，120 Hz 与 144 Hz 仍存在 `1.2:1` 的步频拍频差，每 6 帧仍有 1 帧停滞（`16.76%`），屏幕二阶抖动峰值仍达 `5.17401 px`。

### 2.2 第七学区第三人称漫游（`district.gd`，方案 B 下 144 Hz 实测）

- `district.gd` 在 `_process` 中更新角色与相机节点。开启全局 `physics_interpolation = true` 后，对 `_process` 驱动节点显式设置 `physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF`（并在瞬移/初始化处调用 `reset_physics_interpolation()`）：
  - 世界零位移停滞帧：`0 / 179 (0.00%)`，均值 `0.02813 m`，标准差 `0.00000 m`，极差 `0.00000 m`
  - 屏幕投影零位移帧：`0 / 179 (0.00%)`，均值 `0.30535 px`，标准差 `0.04070 px`，极差 `0.14118 px`

### 2.3 对 60 Hz 手感回放（`tuning_tools.gd`）与帧数依赖 QA 的影响

| 检查项 | 方案 A（60 Hz 基线） | 方案 B（60 Hz + 插值） | 方案 C（120 Hz） |
| --- | --- | --- | --- |
| 60 Hz 录制序列（101 物理帧）回放一致性 | 基准 | **完全一致（逐字段匹配）** | **不一致（严重失同步）** |
| 回放耗时（渲染帧数 @ 144 Hz） | 248 帧 | 247 帧 | 123 帧（2 倍速跑完） |
| 回放终点位置 `fighter_pos` | `[-3.8733, -0.0198, 1.0492]` | `[-3.8733, -0.0198, 1.0492]` | `[-5.5472, -0.0192, 1.3884]` |
| 命中事件序列 (`hit_count` / 敌 HP) | 3 次命中 / `434 HP` (`ticks 12,28,48,89`) | 3 次命中 / `434 HP` (`ticks 12,28,48,89`) | 2 次命中 / `452 HP` (`ticks 20,58`) |
| `check_feel.gd` 固定 tick 用例 | 通过 | 通过 | **失败**（15 tick 后受击硬直未结束导致 `request_dash() = false`；30 tick 后 `invulnerable = 0.245 s > 0`） |

---

## 3. 选型结论与落地修正

1. **正式选用方案 B（60 Hz 物理 + 3D 物理插值）**：
   - 在 144 Hz 渲染下彻底消除 60 Hz 步进停滞（世界位移停滞帧 `58.66% -> 0.00%`，屏幕二阶抖动 `8.42 px -> 0.006 px`）。
   - 完整保留 60 Hz 战斗逻辑、打击停顿帧量化、`tuning_tools.gd` 确定性回放与现有 `check_feel` / `check_actions` / `check_tuning` / `act-check` 契约。
2. **实测过程中发现并一并落地的必要修正**：
   - **`_process` 驱动节点关闭物理插值滞后**：`act/chase_camera.gd`、`district.gd`、`live_world.gd`、`character_viewer.gd` 及池化特效 `act/impact_fx.gd` 均在 `_process` 或输入回调中更新变换；在全局开启 `physics_interpolation = true` 时，上述节点设置 `physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF`，防止引擎在物理 tick 间反向对 `_process` 坐标插值产生滞后锯齿。
   - **瞬移重置与同步快照**：在 `act/fighter.gd` (`recover_platform`)、`act/opponent.gd` (`reset_state`)、`act/tuning_tools.gd` (`restore_snapshot` / `show_sector`)、`act/chase_camera.gd`（初始化与大跨度跳转）及 `district.gd` 复位处调用 `reset_physics_interpolation()`；同时 `act/arena.gd` 的 `update_camera(delta, snap)` 在初始化和 `restore_snapshot` 同步立即抓拍镜头时使用 `snap = true` 读取当前 `global_position`，避免同帧内未刷新插值缓存导致的旧坐标残留。

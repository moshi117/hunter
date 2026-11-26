# HUNTER 剧情数据格式与扩展规范

本文档定义 `data/story/` 下剧情配置、旗标状态、任务目标、场景交互与对话事件的标准 JSON 结构，以及与 `docs/lore/` 原作考据基线、机密词边界检查（`tools/qa/lint_story.gd`）的约束关系。

---

## 目录总览

```text
data/story/
├── flags.json          # 剧情旗标声明与默认值（bool / int / string / array）
├── quests.json         # 场景目标栏与快速行动按钮匹配规则
├── scenes.json         # 6 个核心场景、23 学区、电车站点与实验/行动配置
└── dialogues/          # 按事件拆分的对话 JSON，由 StoryRuntime 自动扫描加载
    ├── school_*.json
    ├── cafe_*.json
    ├── market_*.json
    ├── depot_*.json
    └── city_*.json
```

所有 JSON 文件须使用 **UTF-8（无 BOM）** 编码，通过 `res://story_runtime.gd` 在运行时自动加载。`export_presets.cfg` 通过 `include_filter="data/*"` 确保全部 JSON 文件打包进 `HUNTER.pck`，并可通过 `DirAccess` 动态列举。

---

## 1. 旗标表：`data/story/flags.json`

定义序章内全部可持久化与可条件判定的旗标，支持四种基础类型：`bool`、`int`、`string`、`array`。

### 结构定义

```json
{
  "schema_version": 1,
  "flags": {
    "<flag_name>": {
      "type": "bool | int | string | array",
      "default": false,
      "description": "用途说明"
    }
  }
}
```

### 核心旗标清单

| 旗标名 | 类型 | 默认值 | 用途说明 |
| --- | --- | --- | --- |
| `day` | `int` | `1` | 当前章程进度日数（`1` = 首日外聘课与交付前夜；`2` = 交付后第二次外聘课日）。 |
| `lesson_done` | `bool` | `false` | 第 1 日常盘台外围实验栋「杠杆平衡」实验是否完成。 |
| `bridge_answer_done` | `bool` | `false` | 第 2 日常盘台外围实验栋「纸桥承重」实验是否完成。 |
| `cafe_seen` | `int` | `0` | 已在第七学区家庭餐厅触发并消耗的常规事件计数。 |
| `cafe_followed` | `bool` | `false` | 第 2 日家庭餐厅预约后续对话是否已触发。 |
| `market_task` | `int` | `0` | 第十五学区商业街佐天泪子支线阶段（`0` 未接取、`1` 寻找长椅、`2` 已拾取号码夹与报名单、`3` 已归还）。 |
| `chapter_date` | `string` | `"09-16"` | 当前作中基准日期（`MM-DD`，默认 `09-16` 起步，次次课日切为 `09-18`）。 |
| `cafe_seen_ids` | `array` | `[]` | 已消费的家庭餐厅事件 `id` 列表，用于新事件池自动去重。 |
| `seen_events` | `array` | `[]` | 通用已触发一次性对话事件 `id` 列表。 |

---

## 2. 任务与目标：`data/story/quests.json`

按当前所在 `scene` 与实时旗标 `conditions` 从上到下匹配，命中第一条满足条件的规则后渲染右侧「行程」面板与快捷按钮。

### 结构定义

```json
{
  "schema_version": 1,
  "rules": [
    {
      "id": "city_day1_lesson",
      "scene": "city",
      "visibility": "public",
      "conditions": {
        "day": 1,
        "lesson_done": false
      },
      "title": "今天的理科实验",
      "details": "久世律，常盘台外聘理科老师（公开登记 Lv.0）……",
      "action_label": "前往常盘台",
      "action_target": "school"
    }
  ]
}
```

### 字段说明

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `id` | 是 | 规则唯一标识，便于 QA 定位报错。 |
| `scene` | 是 | 所属场景 ID（`city` / `school` / `cafe` / `market` / `railcar` / `depot`）。 |
| `visibility` | 是 | `"public"` 或 `"classified"`。公开场景下的规则须为 `"public"`，严禁出现机密词。 |
| `conditions` | 是 | 条件字典（见第 4.2 节条件语法）；空对象 `{}` 表示兜底规则。 |
| `title` | 是 | 行程卡片主标题。 |
| `details` | 是 | 行程卡片说明正文。 |
| `action_label` | 是 | 快捷行动按钮文案；无可用行动时可为空字符串 `""`。 |
| `action_target` | 是 | 点击快捷行动按钮后自动寻路并交互的热点 `id`（对应 `scenes.json` 中该场景的 `hotspots[].id`）。 |

---

## 3. 场景与交互配置：`data/story/scenes.json`

统一托管 6 个场景（`city`、`school`、`cafe`、`market`、`railcar`、`depot`）、23 学区全城名录、电车站点映射及课堂实验题库。

### 顶层字段

- `districts`: 长度为 23 的数组，按学区编号 1–23 依次定义学区定位名称（对齐 `docs/lore/audit-chapter1.md`）。
- `stations`: 以学区编号字符串（`"7"`, `"11"`, `"15"`）为键，定义电车站点：`scene`、`station_name`、`summary`。
- `date_labels`: `day`（`"1"`, `"2"`）到作中日期与中文日历文案的映射。
- `scenes`: 以场景 ID 为键的字典，包含 `city`、`school`、`cafe`、`market`、`railcar`、`depot`。

### 单场景字段定义

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | `string` | 场景 ID。 |
| `location_id` | `string` | 对应的 `docs/lore/locations.yaml` 地点 `id`。 |
| `place_title` | `string` | 左上角地点栏显示文案。 |
| `time_template` | `string` | 时段模板，支持 `{day}`、`{date}`、`{date_label}` 占位符。 |
| `visibility` | `string` | `"public"` 或 `"classified"`。公开场景必须为 `"public"`。 |
| `public_hud_title` | `string` | 公开态左上角身份标题（如 `"Lv.0 · 外聘教师"`），**禁止**写 `"HUNTER"`。 |
| `public_hud_subtitle` | `string` | 公开态左上角副标题（如 `"学园都市 · 日常记录"`）。 |
| `classified_hud_title` | `string` | 仅在 `visibility == "classified"` 场景且处于秘密任务确认/行动/保密通讯时显示的标题（如 `"HUNTER"`）。 |
| `classified_hud_subtitle` | `string` | 保密态副标题。 |
| `map_enabled` | `bool` | 是否允许打开城市交通图。 |
| `station_here` | `int` | 站内打开地图时的出发学区号（非车站场景为 `0`）。 |
| `walk_min_y` | `float` | 2.5D 舞台可走区域最小 Y 坐标。 |
| `guide` | `string` | 底部操作引导提示。 |
| `spawn` | `[x, y]` | 默认出生坐标；可配合 `spawns`（条件出生点）与 `from_markers`（从指定热点返回时的坐标）。 |
| `crowd_count` | `int` | 街头背景行人数量。 |
| `npcs` | `array` | 固定站位 NPC 列表，每项含 `character_id`、`p`（`[x, y]`）、`color`、`hair`。 |
| `hotspots` | `array` | 交互热点列表，含 `id`、`label`（及可选 `label_rules`）、`p`（`[x, y]`）、`conditions`、`interaction`。 |
| `experiments` | `array` | （仅 `school`）课堂实验配置，含 `conditions`、`done_flag`、`open_dialogue_id`、`done_dialogue_id`、`already_done_dialogue_id`、`world_answer`、`title`、`prompt`、`options`、`correct_index`、`wrong_feedback`。 |
| `mission_confirm` | `object` | （仅 `depot`）秘密行动确认弹窗与战后回传对话配置，含 `conditions`、`visibility`、`title`、`body`、`confirm_label`、`cancel_label`、`post_mission_dialogues`、`post_mission_status`。 |

---

## 4. 对话事件：`data/story/dialogues/*.json`

`data/story/dialogues/` 目录下的每个 `.json` 文件可定义单条对话事件对象（也兼容事件对象数组）。`StoryRuntime` 启动或调用 `reload()` 时自动扫描并加载该目录下所有 `.json` 文件。

### 4.1 事件与台词行结构

```json
{
  "id": "cafe_rumor",
  "pool": "cafe",
  "visibility": "public",
  "chapter_date": "09-16",
  "priority": 0,
  "repeatable": false,
  "counts_as_cafe_seen": true,
  "conditions": {},
  "effects": {},
  "lines": [
    {
      "character_id": "saten_ruiko",
      "speaker": "佐天泪子",
      "location_id": "loc_d7_famires_julian",
      "visibility": "public",
      "text": "第三个版本说，是常盘台某位大小姐把机器电坏了。"
    }
  ]
}
```

#### 事件顶层字段

| 字段 | 必填 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `id` | 是 | — | 全局唯一事件 ID。 |
| `pool` | 是 | — | 所属事件池，如 `"cafe"`、`"school_lesson"`、`"market_friend"`、`"market_bench"`、`"depot_mission"`、`"depot_post_mission"`、`"city_street"`。 |
| `visibility` | 是 | — | `"public"` 或 `"classified"`。属于公开场景池的事件必须为 `"public"`。 |
| `chapter_date` | 是 | — | 对应作中日期（`"MM-DD"`，如 `"09-16"`、`"09-18"`），受 `conflicts-sept.md` 9 月原作事件避让约束校验。 |
| `priority` | 否 | `0` | 池内匹配优先级；仅在满足 `conditions` 的候选中选取最高优先级集合。 |
| `repeatable` | 否 | `false` | 为 `false` 时触发一次后记入 `seen_events`（若 `pool == "cafe"` 同时记入 `cafe_seen_ids`），后续不再重复抽取。 |
| `counts_as_cafe_seen` | 否 | `true`（仅 `cafe` 池非重复事件） | 为 `true` 时触发自动将 `cafe_seen` 加 `1`。 |
| `conditions` | 否 | `{}` | 触发前提条件。 |
| `effects` | 否 | `{}` | 触发时立即生效的旗标变更（在打开对话框时写入，确保状态即时更新）。 |
| `lines` | 是 | — | 非空台词数组。 |

#### 单行台词字段（`lines[]`）

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `character_id` | 是 | 必须已注册于 `docs/lore/characters.yaml` 的 `id`，或属于本文档声明的非具名规范白名单 ID。 |
| `speaker` | 是 | 对话框显示的角色名。 |
| `location_id` | 是 | 必须已注册于 `docs/lore/locations.yaml` 的 `id`。 |
| `visibility` | 是 | `"public"` 或 `"classified"`；当事件为 `"public"` 时每行也必须为 `"public"`。 |
| `text` | 是 | 台词正文。 |

#### 非具名角色规范白名单（`lint_story.gd` 同步校验）

| 规范 `character_id` | 默认显示名 | `knows_hunter` | 用途 |
| --- | --- | --- | --- |
| `narrator` | 旁白 | `false` | 场景环境与动作旁白 |
| `system_hint` | 日程提醒 | `false` | 系统日程或流程提示 |
| `encrypted_comm` | 加密通讯 | `true` | 第十一学区保密行动调度频道 |
| `cafe_staff` | 店员 | `false` | 第七学区家庭餐厅店员 |
| `dock_worker` | 装卸员 | `false` | 第十一学区仓库装卸人员 |
| `test_technician` | 测定技师 | `false` | 交付前夜护送证人 |
| `district_notice` | 公告栏 | `false` | 街区公告牌通告文本 |

### 4.2 条件（`conditions`）与效果（`effects`）语法

**条件 `conditions`**：
- 等值匹配：`{"day": 1, "lesson_done": true}`
- 比较运算符字典：`{"day": {"gt": 1}}`、`{"market_task": {"gte": 1, "lte": 2}}`，支持 `eq`、`ne`、`gt`、`gte`、`lt`、`lte`、`in`、`not_in`、`contains`。
- 去重辅助：`{"not_seen": true}` 表示 `id` 尚未存在于 `seen_events`。

**效果 `effects`**：
- `set`：覆盖指定旗标，如 `{"set": {"market_task": 2, "my_custom_flag": true}}`。
- `inc`：对整数旗标做增量，如 `{"inc": {"cafe_seen": 1}}`。
- `append`：向数组旗标追加未存在元素，如 `{"append": {"seen_events": "tag_x"}}`。

---

## 5. 机密词与原作考据红线

`tools/qa/lint_story.gd` 对所有剧情数据及 `game.gd` / `district.gd` 公开 HUD 执行静态与语义检查：

1. **公开机密词拦截**：所有 `visibility == "public"` 的对话、任务文案、场景标签与公开 HUD，严禁包含 `HUNTER`（含空格变体 `H U N T E R`）、`Lv.5`、`Level 5`、`暗部`、`理事长`、`亚雷斯塔`、`没有窗户的大楼`、`测定报告`、`克隆体`、`妹妹们`。
2. **ID 注册与 9 月原作冲突检查**：
   - `character_id` 与 `location_id` 须可追溯至 `docs/lore/characters.yaml`（或白名单）与 `docs/lore/locations.yaml`。
   - 9 月住院中的 `accelerator` 与 `last_order` 不得在非医院公开场合自由出场。
   - `tsuchimikado_maika` 必须以「缭乱家政女学校实地研修协勤」定位处理，严禁写成常盘台在籍理科学生。
   - 常规筹备期校园/商业街事件不得落在 `09-03`–`09-10`（学芸都市见学离境期）、`09-19`–`09-20`（大霸星祭正赛核心冲突日）或 `09-30`（前方之风入侵）。
3. **角色知情边界**：凡 `knows_hunter: false` 的角色，台词（即使出现在 `classified` 场景中）不得说出 `HUNTER`、`暗部`、`理事长`、`亚雷斯塔`、`没有窗户的大楼`、`测定报告`。

---

## 6. 标准扩展流程：只新增一个 JSON 文件为家庭餐厅添加新事件

无需修改任何 `.gd` 脚本代码，按以下步骤即可完成扩展：

1. **新建文件**：在 `data/story/dialogues/` 下新建唯一命名的 JSON 文件，例如 `data/story/dialogues/cafe_billiards_rumor.json`（UTF-8 无 BOM）。
2. **编写事件数据**：
   - 设置 `"pool": "cafe"`，`"visibility": "public"`，`"chapter_date": "09-16"`（或 `"09-18"`）。
   - 如需指定先于常规随机对话触发，可设置更高的 `"priority"`（例如 `10`）；保持与普通池事件同台轮换则设为 `0` 或省略。
   - 如需在触发后记录自定义状态，在 `"effects": { "set": { ... } }` 中写入旗标即可。
   - 每一行台词填写合法的 `character_id`（如 `saten_ruiko`、`uiharu_kazari`、`misaka_mikoto`、`cafe_staff`）、`location_id`（`"loc_d7_famires_julian"`）和 `"visibility": "public"`。

   示例文件 `data/story/dialogues/cafe_special_menu.json`：

   ```json
   {
     "id": "cafe_special_menu",
     "pool": "cafe",
     "visibility": "public",
     "chapter_date": "09-16",
     "priority": 0,
     "repeatable": false,
     "conditions": {},
     "effects": {
       "set": {
         "cafe_autumn_menu_heard": true
       }
     },
     "lines": [
       {
         "character_id": "saten_ruiko",
         "speaker": "佐天泪子",
         "location_id": "loc_d7_famires_julian",
         "visibility": "public",
         "text": "听说餐厅下周要上大霸星祭限定的双层栗子芭菲，御坂学姐要不要一起？"
       },
       {
         "character_id": "misaka_mikoto",
         "speaker": "御坂美琴",
         "location_id": "loc_d7_famires_julian",
         "visibility": "public",
         "text": "别拉着我在人多的柜台前面排队就行。"
       }
     ]
   }
   ```

3. **运行校验**：在项目根目录执行以下命令确认考据、机密词与扩展链路全部通过：

   ```powershell
   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/qa/lint_story.gd
   powershell -ExecutionPolicy Bypass -File tools\regress.ps1
   ```

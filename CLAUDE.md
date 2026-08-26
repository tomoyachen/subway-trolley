# Godot + Claude Code 开发环境

## 项目结构

**仓库根目录就是 Godot 工程**（`project.godot` 在这一层），没有嵌套子文件夹。

- `scenes/` `scripts/` `assets/` `ui/` — 游戏本体：3D 无限跑酷，玩家开地铁躲轨道上的人
- `tests/` — 无头探针模板，见下
- `tools/` — 烘焙弯轨资源的脚本
- `addons/godot_mcp/` — 由 npx 安装，不要手改
- `build/` — APK 输出（已 gitignore）
- `.mcp.json` / `.claude/settings.json` — MCP 配置，只读工具已加入 allowlist

引擎：Godot 4.7.2（`godot` 已在 PATH 上，指向 `/Applications/Godot.app`）。
玩法说明见 `README.md`。

MCP 一次只能服务一个打开的编辑器。

## Node 版本坑

godot-mcp 要求 Node ≥ 20，但这台机器 PATH 里 nvm 默认解析到 **v16.16.0**。
所以 `.mcp.json` 显式指向 `/opt/homebrew/bin/npx` 并覆盖 `PATH`。命令行跑 npx 相关的东西也要带上：

```bash
PATH="/opt/homebrew/bin:/usr/bin:/bin" /opt/homebrew/bin/npx -y @satelliteoflove/godot-mcp@4 --install-addon .
```

## 工作流

改代码时优先**直接编辑文件**（`.tscn` / `.gd` 是纯文本），这是 Godot 官方推荐的版本控制方式。
MCP 工具用于文件改不了的事：编辑器状态、运行游戏、截图、注入输入、读运行时状态。

### 静态检查（不需要编辑器）

```bash
godot --headless --import
```

导入干净退出即通过。唯一可忽略的报错是 `Failed to start server on 127.0.0.1:6550: Already in use`（另一个编辑器占着端口）。

### 无头行为验证（不需要编辑器，适合 CI）

写一个临时 `_probe.gd` + `_probe.tscn`（Node 根，`_physics_process` 里做状态机断言），跑：

```bash
godot --headless res://_probe.tscn --quit-after 400000
```

两个已经踩过的坑：

1. **不要手动调 `_physics_process()` 来加速时间。** SceneTree 不推进帧的话，`queue_free()` 不生效、Area 重叠检测也不跑，测试会假通过/假失败。要用真实的 `_physics_process` 回调累计帧数。
2. **`--quit-after N` 数的是主循环迭代，不是物理帧。** headless 下 process 帧不限速，跑得远快于 60Hz 的物理帧，所以这个值要给得非常大（40 万级）才不会提前退出。

跑完记得删掉 `_probe.*`。探针 `.tscn` 的根节点**不要写 `parent=null`** —— 那是非法的，会让 Godot 直接段错误崩溃，而且报的 backtrace 指向 Metal 着色器，完全误导。

`tests/geometry_probe.*.txt` 是现成的模板，可以直接抄。

### 测试自己会骗人

这个项目里已经出现过九次「测试是绿的但量的东西不对」，全部记下来：

1. 拿**包围盒**对齐车轮 —— 轮毂盖比踏面更靠外且悬空，按包围盒放的钢轨在轨道外侧。要按「触到网格最低点的那段几何」算。
2. 视觉标记（1.1×1.1 正方形）把人物完全包住，导致「居中」断言量的是标记而不是人，**检测不到它本该检测的 bug**。要只量目标子树。
3. 断言里编码了错误假设（「横躺轮廓应该更宽」），而 chibi 模型头到脚 ≈ 肩宽。假设要先验证再写成断言。
4. 测量对象正在被游戏做动画（撞击弹飞、`move_toward` 拉回车道），量到的是中间帧。静态几何测量前要确保对象静止、且相关状态（比如 `lane`，不只是 `position`）都已就位。
5. 期望值恰好等于当前值 → **假通过**。「期望 lane=1」在 lane 本来就是 1 时，什么都没发生也会绿。断言**变化量**，不断言绝对值。
6. 绳子改成人物模型的子节点后，顶点遍历把绳环自己算进了「身体」，变成绳环和自己比。**余量恰好 0.000 这个数字本身就是「量错了」的信号** —— 完美的结果要怀疑。
7. **断言方向整体搞反。** 对身体来说正确方向是「判定框 ≤ 视觉」（否则被空气撞到），我写成了反的。
8. 判定框统一按最大模型设定时，「判定框不大于视觉」对窄模型必然不成立。该断言的是**统一性**（等于声明的最大值）和**不会波及邻道**，而不是逐实例比对。

9. **生产代码和断言共用同一个测量函数时，断言测不出「量错了对象」。** 麻绳圈是按
   `skinned_world_points()` 切片拟合的，测试也拿同一个函数去验「绳圈是否包住身体」，所以
   手臂被算进宽度时两边一起错，slack 一直是正的、测试全绿，而画面上脚踝的绳子松了 83%。
   拟合口径变了，断言口径必须显式跟着变（现在是「包住躯干+腿」，手臂露在绳圈外多少只打印、不做通过条件，另加一个「手臂没被甩飞出去」的上界）。

10. **断言只在一个工作点上取样，改的却是另一个工作点。** 跳跃余量的断言全部卡 `BASE_SPEED`
   （理由正当：低速余量最小）。把 `MAX_SPEED` 从 34 提到 50 之后，高石头在顶速下的余量从
   −8.2 帧变成 **+10 帧**（滞空时长不随速度变，Z 轴重叠时长被速度缩短），"只能绕开"的设计
   保证在顶速失效 —— 而测试全绿，因为它从没在顶速上量过。改的是哪个参数，就得在那个参数上取样。

   **这条现在修进 `geometry` 了**：同一个 slack 在 `BASE_SPEED` 和 `MAX_SPEED` 上各量一次，
   两个数都打印。补上之后立刻看见高石头在 66.667 下是 **+12.2 帧**，
   而在此之前它从 34 一路涨到 50 都没人量过。
   **量到之后才发现这不是 bug 是特性** —— 跑到顶速要 12.5 km，「早期只能绕开、
   跑远了能跳过」是条技术天花板。所以最终只卡低速那一半（玩家没有别的答案的那一端），
   高速那个数只打印。教训是「一个方向的断言要在它最容易被违反的工作点上取样」，
   不是「两个工作点都必须绿」 —— 先把数量出来，再决定它该不该是通过条件。

另外：**缩略图目测颜色不可靠。** 我曾判断「爱心没变暗」，采样像素后是 `(75,37,42)`，正是变暗后的预期值。颜色/位置这类判断要采样，不要眼看。

### 验证改动（需要 Godot 编辑器开着）

1. `godot_editor_edit` action=run —— 启动游戏（可带 `frozen=true` 冻结游戏时钟）
2. `godot_input` —— 注入 `move_left` / `move_right` / `jump` / `dive`
3. `godot_game_time` step / step_until —— 确定性推进游戏时间
4. `godot_runtime_state` digest —— 读结构化状态（优先于截图，省 token）
5. `godot_editor_read` action=screenshot_game —— 只在真的需要看画面时用
6. `godot_editor_read` action=error_log —— 看编辑器报错

MCP 连不上时：确认编辑器打开的是**你要操作的那个工程**，且 Plugins 里 "Godot MCP" 是启用状态。

## Android 打包

```bash
godot --headless --export-debug "Android" "build/subway-trolley.apk"
```

- 需要 **JDK 17**（Godot 4.2+ 要求，本机 brew 已有；编辑器设置 `export/android/java_sdk_path`）。
- 需要导出模板（1.28GB，装在 `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`）。
- **移动端必须 `rendering_method.mobile = "gl_compatibility"`** —— Vulkan 在 Android 模拟器上
  完全渲染不出来（满屏 `Couldn't present to Vulkan queue`，黑屏），真机低端设备也有风险。
- **必须开 `textures/vram_compression/import_etc2_astc`**，否则导出直接被拒。
- 「签名成功」不等于能跑。装到模拟器上启动、看 `adb logcat` 的 `godot.*ERROR` 计数、截图确认。
- **首次启动会黑屏几十秒**（模拟器上实测 40 秒编译着色器）。看到 `OnGodotMainLoopStarted` 才算起来了，
  在那之前截图只会得到全黑，不是渲染坏了。

### 在设备上量卡顿

- **Android 自带的 `Davey!` / `Skipped N frames` 看不到 Godot 的卡顿。** 那两个只监控 Java UI 线程，
  Godot 在自己的 GL 线程上渲染，所以游戏卡成 5 fps 时这两个指标依然一条不报。
- 真实数据用 SurfaceFlinger 的呈现时间戳：`dumpsys SurfaceFlinger --list` 找到
  `...(BLAST)#NNN` 那个图层（**图层名里带空格和括号，要写进脚本 push 到设备上跑**，直接
  `adb shell` 会被 sh 解析报错；还要把结尾的 ` parentId=...` 去掉），再
  `dumpsys SurfaceFlinger --latency "<layer>"`。第二列是实际呈现时间（ns），差分就是真实帧间隔。
  缓冲区只存 128 帧（60fps 下约 2 秒），所以要每秒轮询一次累积。
- 游戏侧配一个临时探针，长帧时把 `Performance.get_monitor()` 的对象数/绘制调用/内存一起打出来，
  才能区分「生成障碍造成的」和「环境造成的」。**先确认游戏真的在跑** —— 我有两次量到的是
  停在结算画面的静止场景（`obstacles`/`draws` 一个数都不变就是信号）。
- **`emulator -no-snapshot-save` 会在退出时丢弃安装的 APK。** 我因此把「关音频后不卡了」归功于
  关音频，其实那次跑的是被还原出来的旧包。装完包别重启模拟器，或者重启后重新安装再测。
- 模拟器的音频 HAL 每分钟报几百次 `pcm_writei ... I/O error`，**这是常态噪音，不是卡顿原因** ——
  流畅的那次也照样报 430 次。

## `git checkout <file>` 曾经在这里毁过一个文件

现在有 baseline commit 了（`7005992`），所以 `git checkout -- <file>` 恢复的是上一次提交的版本，
行为正常。但在那之前，仓库里**一次 commit 都没有**，index 里躺着很早的 `git add` 版本 ——
我拿它当「撤销临时改动」用，一次性清掉了 `person_body.gd` 里造型、蒙皮测量、手臂剔除的全部内容。

所以规矩不变：**撤销临时改动不要用 `git checkout`**，先 `cp` 备份再改，或者把改动反向写回去。
`git checkout` 丢掉的是所有未提交的工作，它不知道哪些是「临时的」。

（那次是从 `~/.claude/projects/.../*.jsonl` 里把这个文件的 Write 基线 + 后续所有
Edit/Bash 改动按时间顺序重放出来救回的，并用会话里几次 Read 的行号快照逐行校验过
—— 266 行全中、总行数一致。但这不该成为常规手段。）

## 约定

- 运行时状态：需要被 agent 观察的节点加进 `mcp_watch` 组，并实现 `_mcp_state() -> Dictionary`。
- **`_mcp_state()` 只能返回标量、字符串、bool 和它们的数组。** 返回 `Vector2` / `Vector3` 会让
  `godot_runtime_state digest` 超时（带 `include=["transform"]` 反而正常，因为那条路不调 `_mcp_state`）。
  位置要拆成 `"x"` / `"y"` 分量。
- `_mcp_state()` 里除了实时值，也放一份**静态上下文**（比如 `lane_x`、`max_speed`、前方障碍列表），
  否则 agent 只能看到数值变化，没法判断对不对。
- 随机性走 `@export var rng_seed`（0 = 随机，非 0 = 复现），方便回归测试。
- GDScript 用 tab 缩进、静态类型标注、`snake_case`。
- **美术随机性和玩法随机性必须用不同的 `RandomNumberGenerator`。** 震屏、模型挑选之类的
  装饰性抽样一旦共用决定关卡布局的那个 rng，`rng_seed` 就失去复现性。

## Godot API 里踩过的坑

- **`Transform3D(...)` 的九个数是「行」不是「列」。** 按列填进去等于填了转置矩阵，旋转方向静默取反
  （相机会朝上看而不是朝下）。手写这玩意儿之前先想清楚，写完用 `godot_node_read get_properties`
  读回 `rotation` 验证。
- **`Camera3D` 不设 `current = true` 就不生效**，画面会静默回退到默认视角 —— 看起来像相机位置算错了。
- **`TextureRect.stretch_mode`：`SCALE = 0`、`TILE = 1`。** 填 1 会平铺。
- **可变字体（如 Noto Sans SC）的默认实例是最细的字重**，直接 `load()` 出来是 Thin 100。
  必须用 `FontVariation` + `variation_opentype = {"wght": N}` 固定。
- Kenney 的 `GLB format/` 目录依赖同级的 `Textures/colormap.png`，模型单独拷走会丢贴图。
  **而且贴图必须先到位再导入** —— 先拷模型后拷贴图，Godot 会把「无贴图」缓存进 `.import`，
  之后补贴图也不会重新导入（`.glb` 没变）。要删 `.import` 和 `.godot/imported` 强制重导。
- **`monitorable` 不能在信号回调里直接赋值**（报 "Function blocked during in/out signal"，
  而且是静默失效）。用 `set_deferred("monitorable", false)`。
- **`Input.action_press()` 只改动作状态，不产生 `InputEvent`。** 所以 `_unhandled_input` 里的
  `event.is_action_pressed()` 收不到合成输入 —— 键盘能用、手指完全无效。这类逻辑要用
  `Input.is_action_just_pressed()` 轮询。
- **合成一次离散输入必须跨帧**：同一帧 press+release，等下游节点 `_physics_process` 跑到时动作
  已经松开，`is_action_just_pressed()` 返回 false。而且「下一帧释放」也不够 —— 输入阶段在所有
  `_physics_process` 之前，若释放节点排在消费节点之前，仍是同一帧。要比较
  `Engine.get_physics_frames()`。
- **`Input.parse_input_event()` 是批量延迟派发的**，headless 下延迟很大。测试要等状态空闲，
  不能按固定帧数排期。
- **headless 下窗口是 0x0**，触摸事件从窗口空间变换到视口空间时坐标被放大 20 倍
  （`window_set_size` 也无效）。测试要**自标定**：注入已知坐标、读回识别器实际收到的值、算比例。
- **手改 `project.godot` 里的设置会被 Godot 重写时丢掉**（剔除等于默认值的键和所有注释）。
  渲染器这类设置要用 `ProjectSettings.set_setting()` + `ProjectSettings.save()` 写。

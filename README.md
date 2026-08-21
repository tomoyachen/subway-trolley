# 地铁跑酷 / Subway Trolley

竖屏手机 3D 无限跑酷。你开的是地铁，轨道上绑着人，要躲开他们。

## 开发环境

Godot 4.7.2（`godot` 在 PATH 上）+ [`@satelliteoflove/godot-mcp`](https://github.com/satelliteoflove/godot-mcp)
（见 `.mcp.json`），让 Claude 能读编辑器状态、跑游戏、注入输入、读运行时状态。

Godot 官方没有发布 MCP server，Anthropic 的 connector 目录里也没有；这个是社区里功能最全、
维护最活跃的一个，已发布到官方 MCP Registry。其余部分 —— 引擎安装、工程结构、
`.tscn`/`.gd` 纯文本版本控制、headless CLI 校验 —— 全部走 Godot 官方流程。

改代码、跑测试、打包的具体流程和踩过的坑见 `CLAUDE.md`。

## 玩法

| 触屏 | 键盘 | 动作 |
|---|---|---|
| 左右滑 | `←` `→` / `A` `D` | 切换轨道 |
| 上滑 或 轻点 | `空格` `↑` `W` | 跳跃 |
| 下滑 | `↓` `S` | 俯冲（空中急速下落） |

### 两种代价，互不相通

**撞人不扣血，扣道德。撞石头不扣道德，扣血。血掉完游戏结束。**

这是这个游戏的核心结构。生存是技术问题（躲石头），道德是选择问题（躲不干净时谁被压）。
早先撞人扣血，结果「少压一个」只是效率优化，和任何跑酷躲障碍没区别 —— 那条道德轴根本不存在。

- **绑在轨道上的人**：一排 1~3 个，**每个独立扣 5 点道德**，不扣血。切轨绕开，或者跳过去。
- **木架上吊着的人**：判定框在贴地车顶之上，所以**跳起来才会撞**，必须贴地通过。同样只扣道德。
- **轨道上的石头**：**唯一会扣血的障碍**，1 点。可以切轨绕开，也可以跳过去。
- 5 点血。金币每 100 恢复 1 点。**道德归零不会结束游戏** —— 它是这一局结束后用来评判你的数字。
- **道德值不显示在 HUD 上**，也不在撞到石头时提示。前者一露出来就变成一项要管理的资源；
  后者是在最需要看轨道的一瞬间往画面上加字。掉一颗心已经说明了一切。
- 每排障碍最多占 2 条轨道，**永远留至少一条空档**。

### 无敌帧只保护车，不保护良心

撞到石头后有 1.3 秒无敌，否则连着两块石头会为「看起来是一次碰撞」的事扣两点血。

但**无敌帧期间撞到的人照样计数、照样扣道德**。车底下过去一个人就是过去一个人，
哪怕那是在撞完石头的下一帧。这条有断言守着。

## 跑起来

```bash
godot --path .
```

Android：`build/subway-trolley.apk`（debug 签名，arm64-v8a）。重新打包见下。

## 关键数值

**`y = 0` 是轨面，不是地面。** 车轮模型底面在它自己的局部 0，所以轨面必须是 0；钢轨、枕木、道砟都在负 Y。

| 物体 | 数值 |
|---|---|
| 钢轨 | X 在车道中心 **±0.425**，宽 0.11，Y -0.16~0 |
| 枕木 | 1.5 宽 × 0.26 厚，间隔 **0.65** |
| 人（判定框） | 1.15 × 0.72 × 1.11，同排间距 1.2 |
| 列车（判定框） | 1.6 × 1.9 × **5.6**（视觉 6.29，两节） |
| 吊着的人 | 判定 Y 2.15~2.75（贴地车顶 1.90，余量 0.25） |
| 跳跃 | `JUMP_VELOCITY 20` / `GRAVITY 55` → 峰值 3.47m，滞空 0.72s |

### 三个不能单独改的耦合

1. **钢轨 X = 0.425 来自实测踏面**，不是包围盒。轮毂盖比踏面靠外 0.11 且悬空 0.1，按包围盒放轨道，车会骑在轨道外侧。判据是「触到网格最低点的那段几何」。
2. **`JUMP_VELOCITY` 是按列车长度调的**。跳跃容错 = 高于人判定框的时长 − Z 轴重叠时长。加第二节车厢把重叠从 0.28s 拉到 0.48s，容错从 9 帧掉到 2 帧；`17 → 20` 才补回来。**改车长必须重算跳跃。**
3. **容错在低速时最小**，所以测试卡 `BASE_SPEED` 而不是 `MAX_SPEED`。当前梯度：1 人 9.2 帧、2 人 4.1 帧、3 人 -1.0 帧（跳不过，只能切轨）。因为是逐人扣血，跳 3 人失手只扣 1~2 点而不是 3 点。

### 人体与麻绳

- **按身体中心对齐，不按最低点。** chibi 模型的头比躯干更突出，按最低点对齐会让**头**着地、把躯干垫高最多 0.17，而且每个模型高度不同。中心对齐（`BODY_CENTRE_HEIGHT = 0.2`）让所有人一致，代价是头部轻微穿模，游戏距离下看不见。
- **麻绳是人物模型的子节点**，用模型自己的局部坐标定位 —— 和地面无关，身体怎么放怎么飞，绳子都跟着。在身体自己的坐标系里长轴就是局部 Y，正好是圆环轴，所以不需要任何旋转。
- **绳环按它所在位置的身体切片实测尺寸**，不是按全身最大值。身体是锥形的（小腿 ±0.22 → 张开的手臂 ±0.38），固定直径会同时"在腿上悬空"和"切进胸口"。
- 一道绳环，位置在**紧贴脖子下方**（`ROPE_BANDS = [0.82]`）。脖子线 = 头部网格最低点 = 局部 y **0.3432**（四个模型一致）。不能按身高比例放 —— chibi 的头占了一半身长，按比例会捆到脸上。
- 木架上的人由**垂直吊绳**连到横梁下沿，位置从绳环和横梁的实际几何读出，不是硬编码 —— 否则身体看起来是凭空悬着的。

## 美术资源

全部 [Kenney](https://kenney.nl)，**CC0 1.0**，商用可用免署名。授权原文在 `assets/kenney/License-*.txt`。

| 用途 | 资源 |
|---|---|
| 地铁（两端驾驶室，同一模型转 180°） | `train-electric-subway-a.glb` · [Train Kit](https://kenney.nl/assets/train-kit) |
| 人（8 种随机，受害者池） | `characters/character-{male-a,b,d,f}` + `{female-b,c,d,f}.glb` · [Mini Characters](https://kenney.nl/assets/mini-characters) |
| 扳道人 / 警察 | `character-male-e.glb` / `character-male-c.glb`（不进受害者池） |
| 石头 | `nature/rock_largeD.glb` · [Nature Kit](https://kenney.nl/assets/nature-kit) |
| 中日韩字体 | `assets/fonts/NotoSansSC.ttf`（17.8 MB）· [Noto Sans SC](https://fonts.google.com/noto/specimen?query=Noto+Sans+SC) · SIL OFL 1.1 |

麻绳纹理是**代码生成**的 24×24 像素斜纹，不是素材。吸铁石也是代码搭的（八段圆柱拼出的半圆弧 + 两条腿）。

**Nature Kit 和其余包不同**：它的模型没有贴图，靠 `dirt`（土橙）和 `grass`（薄荷绿）两个纯色材质
上色 —— 铁轨上一块长草的橙石头像布景而不像障碍。三个 surface 共用同一份顶点，所以整块
`material_override` 一个灰色石材就能同时干掉草和土色。想换石头改 `rock.gd` 的 `MODEL` 一行即可，
那个包里 30 个石头模型都是以自身底面为原点，直接换都能落地。

**车头朝向**：Kenney 车头朝 `+Z`，而前进方向是 `-Z`，所以前车必须转 180°。这个错误静默存在过很久 —— 判据是模型自带的网格命名（`wheels-front` 在 +Z），测试里有断言。

**字体是可变字体，默认实例是 Thin(100)**，直接用 `.ttf` 会细成发丝，必须用 `FontVariation` 固定字重。

## 验证

六套无头测试：

```bash
for t in geometry damage rope touch coins rails; do
  cp tests/${t}_probe.gd.txt _p.gd
  sed 's|res://_[a-z]*\.gd|res://_p.gd|' tests/${t}_probe.tscn.txt > _p.tscn
  echo "=== $t ==="; godot --headless res://_p.tscn --quit-after 400000 | grep -E "FAIL|RESULT"
  rm -f _p.gd _p.gd.uid _p.tscn
done
```

| 套件 | 覆盖 |
|---|---|
| `geometry` | 钢轨对准四组转向架、车头朝向、人/吊人/石头的判定框、跳跃容错梯度、障碍回收 |
| `damage` | 人只扣道德不扣血、石头只扣血不扣道德、石头无敌帧不豁免道德、道德归零不结束、石头能打完血 |
| `rope` | 每个模型每道绳环都包住对应身体切片（正向余量且贴身）、身体中心对齐 |
| `touch` | 滑动切轨/跳跃/俯冲、边界钳制、斜向忽略、阈值内当轻点 |
| `coins` | 安全/诱饵/拱形三种金币布局、诱饵留出的逃生距离、拱形在任意速度下的收益、拱形不压龙门架也不压石头 |
| `rails` | 弯轨接轨与列车实际路径同相、只从车道中心起弧、快速连续切轨不错位 |

`rng_seed` 默认 0（每局随机），设非 0 可复现。

## 打 Android 包

```bash
godot --headless --export-debug "Android" "build/subway-trolley.apk"
```

前置条件（本机已配好）：

- Godot 4.7.2 导出模板（`~/Library/Application Support/Godot/export_templates/4.7.2.stable/`）
- **JDK 17**（Godot 4.2+ 要求；编辑器设置里 `export/android/java_sdk_path` 指向 `/opt/homebrew/opt/openjdk@17/...`）
- Android SDK platform-35 + build-tools

两个必须的项目设置：

- `rendering/renderer/rendering_method.mobile = "gl_compatibility"` —— **Vulkan 在 Android 模拟器上完全渲染不出来**（满屏 `Couldn't present to Vulkan queue`，黑屏），对低端真机也是风险。
- `textures/vram_compression/import_etc2_astc = true` —— 不开导出会直接被拒。

**手改 `project.godot` 里的渲染器设置会被 Godot 重写时丢掉**（它会剔除等于默认值的键和注释）。要用 `ProjectSettings.set_setting()` + `save()` 写。

## 已知缺口 / 未验证

- **真机滑动切轨没拿到干净证据。** 手势逻辑有 21 条 headless 断言（含输入坐标标定），APK 里"轻点重开"是实测确认过的，但基于像素的真机滑动测量不可靠（无敌帧闪烁破坏亮度法）。要硬确认得临时在 HUD 上加车道读数。
- 麻绳换成麻色后**远距离可读性下降**（原来的红色地面标记已按要求删除）。
- 没有开始菜单、最高分存档。
- 启动画面还是 Godot 默认，**也没有应用图标** —— 导出时 Godot 会就此报一条警告。
- APK 里包含了 `addons/godot_mcp`，因为 `project.godot` 注册了它的 autoload。正式发布前应先摘掉 autoload 再排除该目录。

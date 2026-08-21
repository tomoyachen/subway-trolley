# Godot + Claude Code 开发环境

一个可以直接跑起来的 Godot 4 工程 + MCP 桥接，让 Claude 能读编辑器状态、跑游戏、注入输入、读运行时状态。

## 已装好的东西

| 组件 | 版本 | 装在哪 |
|---|---|---|
| Godot Engine | 4.7.2 | `/Applications/Godot.app`，`godot` 已在 PATH |
| godot-mcp（MCP server） | 4.1.0 | 通过 `npx` 按需拉取，见 `.mcp.json` |
| Godot MCP 编辑器插件 | 4.1.0 | `godot-demo/addons/godot_mcp/` |
| Demo 工程 | — | `godot-demo/` |

> Godot 官方没有发布官方 MCP server，Anthropic 的 connector 目录里也没有。这里用的是社区里功能最全、维护最活跃的 [`@satelliteoflove/godot-mcp`](https://github.com/satelliteoflove/godot-mcp)（已发布到官方 MCP Registry，`io.github.satelliteoflove/godot-mcp`）。其余部分（引擎安装、工程结构、`.tscn`/`.gd` 纯文本版本控制、headless CLI 校验）全部走 Godot 官方流程。

## 跑起来

打开工程（编辑器）：

```bash
godot --editor --path "godot-demo"
```

直接玩 demo：

```bash
godot --path "godot-demo"
```

方向键移动蓝色方块，吃掉 5 个金币，左上角计分。

## ⚠️ Node 版本

godot-mcp 要求 **Node ≥ 20**。这台机器的 PATH 里 nvm 默认解析到 `v16.16.0`，直接写 `npx` 会让 server 启动即崩（`node:util` 没有 `parseArgs`）。所以 `.mcp.json` 显式指向 Homebrew 的 `/opt/homebrew/bin/npx` 并覆盖 `PATH`。

如果想让 `npx` 全局也用新版，改 nvm 默认：

```bash
nvm alias default 24
```

## 让 Claude 接上编辑器

1. 用上面的命令打开 Godot 编辑器（保持开着）。
2. 首次打开时在 **Project > Project Settings > Plugins** 确认 "Godot MCP" 已启用（`project.godot` 里已预先启用）。
3. 重启 Claude Code，让它读取 `.mcp.json`。
4. 试一句：*"跑一下游戏，按住方向上键 1 秒，然后告诉我 player 的位置和分数"*。

Claude 会走这条链路：

```
Claude Code ──stdio──> godot-mcp (Node) ──WebSocket :6550──> 编辑器插件 ──debugger──> 运行中的游戏
```

## 无头校验（不需要编辑器）

```bash
cd godot-demo && godot --headless --import
```

导入干净退出、无报错 = 场景和脚本没问题。CI 里可以直接用这条。

## Demo 里的 agent 友好设计

`Main` / `Player` / `Coin` 都加进了 `mcp_watch` 组并实现了 `_mcp_state()`，所以 `godot_runtime_state digest` 能直接拿到结构化 JSON：

```json
{ "score": 1, "total_coins": 5, "coins_remaining": 4 }
```

比截图便宜得多。新写的节点建议照这个模式来。

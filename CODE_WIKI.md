# AIWolfGame Code Wiki

> 一个基于大语言模型（LLM）的多智能体狼人杀游戏模拟系统。通过配置不同的 AI 模型（GPT-4、Claude、Gemini、DeepSeek、Qwen、Grok、Llama、Kimi 等）作为玩家，实现完整的狼人杀游戏流程，支持 6–12 人局，包含多种角色与规则配置，并内置多模型评测与统计分析能力。

---

## 目录

1. [项目整体架构](#1-项目整体架构)
2. [目录结构](#2-目录结构)
3. [模块职责详解](#3-模块职责详解)
4. [核心类与函数说明](#4-核心类与函数说明)
5. [游戏运行流程](#5-游戏运行流程)
6. [依赖关系](#6-依赖关系)
7. [配置文件说明](#7-配置文件说明)
8. [项目运行方式](#8-项目运行方式)
9. [数据流与统计产出](#9-数据流与统计产出)
10. [扩展指南](#10-扩展指南)

---

## 1. 项目整体架构

AIWolfGame 采用**分层 + 事件驱动**的架构，整体可划分为四层：

```
┌─────────────────────────────────────────────────────────────┐
│  入口层 (main.py)                                            │
│  - 命令行参数解析 / 配置加载 / 多轮调度 / 断点续玩 / 统计导出  │
└───────────────────────────┬─────────────────────────────────┘
                            │ 创建 GameController
┌───────────────────────────▼─────────────────────────────────┐
│  控制层 (game/game_controller.py)                            │
│  - 游戏主循环：夜晚 → 白天 → 投票 → 结算                       │
│  - 角色初始化 / 警长系统 / 狼人自爆 / 平票处理 / MVP·SVP 评选  │
└───────────────────────────┬─────────────────────────────────┘
                            │ 调用 AI 代理 / 记录日志
┌───────────────────────────▼─────────────────────────────────┐
│  智能体层 (game/ai_players.py + game/roles.py)                │
│  - 角色类：状态与技能 (roles.py)                              │
│  - AI 代理：Prompt 生成、OpenAI 调用、记忆系统 (ai_players.py) │
└───────────────────────────┬─────────────────────────────────┘
                            │ 使用工具
┌───────────────────────────▼─────────────────────────────────┐
│  工具层 (utils/)                                              │
│  - logger.py   : GameLogger 日志、指标、CSV/JSON 报告          │
│  - game_utils.py : 配置加载、配置校验、随机目标                 │
│  - env_loader.py : .env 环境变量加载                           │
└─────────────────────────────────────────────────────────────┘
```

**设计要点**

- **单一入口**：`main.py` 是唯一启动入口，负责调度多轮游戏与统计。
- **控制器集中编排**：`GameController` 是游戏流程的唯一编排者，持有 `players`、`ai_agents`、`game_state` 三大核心数据结构。
- **角色与代理解耦**：`roles.py` 只管角色状态/技能规则，`ai_players.py` 只管如何用 LLM 决策，二者通过 `create_ai_agent` 工厂函数绑定。
- **统一 OpenAI 兼容协议**：所有模型（无论厂商）均通过 `openai` SDK 的 `base_url` 接入，配置驱动，无需为每个厂商写适配代码。
- **评测内置**：日志层与控制器层共同采集 6 类指标（角色识别、欺骗、投票、沟通、生存、技能），游戏结束自动生成报告与 CSV。

---

## 2. 目录结构

```
AIWolfGame/
├── main.py                     # 程序入口：参数解析、多轮调度、统计导出
├── requirements.txt            # Python 依赖
├── LICENSE                     # MIT 许可证
├── README.md                   # 项目说明
├── config/                     # 配置文件目录
│   ├── ai_config.example.json        # AI 模型配置示例
│   ├── role_config.example.json      # 角色配置示例
│   └── preset_configs.json           # 6-12 人局预设配置
├── game/                       # 游戏核心逻辑（Python 包）
│   ├── __init__.py
│   ├── game_controller.py      # 游戏控制器（1979 行，核心）
│   ├── ai_players.py           # AI 玩家系统（1332 行）
│   └── roles.py                # 角色定义（343 行）
├── utils/                      # 工具函数
│   ├── env_loader.py           # 环境变量加载
│   ├── game_utils.py           # 配置加载/校验/随机工具
│   └── logger.py               # 日志与评测报告
├── logs/                       # 运行时自动生成：日志、断点、游戏记录
├── game_results/               # 运行时自动生成：单局结果 CSV
├── game_stats/                 # 运行时自动生成：多轮统计 CSV
├── test_analysis/              # 运行时自动生成：分析报告
└── analysis/                   # 运行时自动生成：评测数据导出
```

> 注：`logs/`、`game_results/`、`game_stats/`、`test_analysis/`、`analysis/` 均为运行时由 `GameLogger` / `main.py` 自动创建。

---

## 3. 模块职责详解

### 3.1 入口层 — `main.py`

**职责**：程序初始化、多轮游戏调度、统计与导出。

| 函数 | 作用 |
|------|------|
| `parse_args()` | 解析命令行参数（`--preset` / `--rounds` / `--delay` / `--debug` / `--resume` / `--ai-config` / `--role-config` / `--export-path`） |
| `load_checkpoint()` / `save_checkpoint()` | 读写 `logs/checkpoint.json`，支持断点续玩 |
| `initialize_statistics()` | 初始化统计字典（总场次、胜负、模型表现、6 类指标、角色统计、游戏详情） |
| `assign_models_to_roles(models, roles, round_num, interval)` | 按轮次轮换分配模型到角色 |
| `get_model_assignments_from_config(config, round_num)` | 优先读 `multi_round_assignments`，否则回退到轮换算法 |
| `load_preset_config(preset_num)` | 加载指定人数的预设配置并交互式让用户选择变体 |
| `select_preset_by_model_count(models)` | 根据已配置模型数量推荐可选人数局 |
| `apply_preset_config(preset_config, role_config)` | 把预设应用到角色配置（更新人数、角色数、玩家列表、多轮分配） |
| `update_statistics(statistics, game_result, model_assignments)` | 单局结束后更新统计（含模型/角色/指标/详情） |
| `export_analysis(statistics, config, export_path)` | 导出 JSON / CSV（模型表现、角色表现、游戏详情） |
| `print_statistics(statistics)` | 控制台打印汇总 |
| `main()` | 主流程：解析参数 → 加载配置 → 应用预设 → 校验 → 循环运行 → 统计导出 |

**主循环逻辑**：对每一轮，先 `get_model_assignments_from_config` 拿到角色→模型映射，构造 `game_config`，实例化 `GameController`，调用 `run_game()`，再用 `update_statistics` 累计，最后 `save_checkpoint` + `export_analysis`。

### 3.2 控制层 — `game/game_controller.py`

**职责**：游戏全流程编排，是整个系统的心脏。

**核心数据结构**（`__init__` 中）：
- `self.players: Dict[str, BaseRole]` — 玩家 ID → 角色对象
- `self.ai_agents: Dict[str, BaseAIAgent]` — 玩家 ID → AI 代理
- `self.game_state: Dict` — 游戏状态（当前回合、阶段、玩家状态、历史、存活计数、投票统计、警长信息、守卫目标等）

**关键方法分组**：

| 分组 | 方法 | 说明 |
|------|------|------|
| 初始化 | `initialize_game()` | 创建角色对象与 AI 代理，设置狼人队友，打印分配 |
| 初始化 | `_random_assign_roles()` | 随机分配角色（当 `random_roles=True`） |
| 主循环 | `run_game()` | `initialize_game` → 循环 `night_phase` / `day_phase` → `announce_winner` |
| 夜晚 | `night_phase()` | 狼人讨论杀人 → 预言家查验 → 女巫救/毒 → 守卫守护 |
| 白天 | `day_phase()` | 公布夜间死亡 → 警长竞选/发言 → 讨论 → 投票 |
| 讨论 | `discussion_phase()` | 存活玩家轮流发言，AI 生成讨论内容 |
| 投票 | `voting_phase(revote, tied_players)` | 收集投票、计票、平票处理、放逐 |
| 平票 | `tiebreaker_speech_phase(tied_players)` | 平票补充发言 |
| 警长 | `sheriff_election_phase()` / `sheriff_speech_phase()` / `_sheriff_vote_phase()` 等 | 警长竞选、发言、投票、转让警徽 |
| 死亡 | `kill_player(player_id, reason, allow_last_words)` | 处理死亡、遗言、警长转让 |
| 狼人特殊 | `wolf_explode_phase()` / `_handle_wolf_explode()` / `_wolf_designate_target()` | 狼王/狼人自爆与指刀 |
| 结算 | `check_game_over()` | 狼人=0 或 狼人≥好人 → 结束 |
| 结算 | `_calculate_player_score(player_id, winner)` | 综合得分（存活+胜负+投票+技能+发言） |
| 结算 | `_select_mvp_and_svp(winner)` | 评选胜方 MVP 与败方 SVP |
| 结算 | `announce_winner()` | 宣布结果、打印投票统计、写入 `game_state["final_result"]` |
| 指标采集 | `_log_role_recognition` / `_log_deception_attempt` / `_log_vote` / `_log_communication` / `_log_survival` / `_log_ability_usage` / `_log_invalid_vote` / `_log_valid_vote` | 转发到 `GameLogger` 采集评测指标 |

### 3.3 智能体层

#### `game/roles.py` — 角色定义

**职责**：定义角色类型枚举与各角色的状态/技能规则，**不涉及任何 LLM 调用**。

- `RoleType(Enum)`：`WEREWOLF` / `VILLAGER` / `SEER` / `WITCH` / `HUNTER` / `GUARD` / `IDIOT` / `WOLF_KING` / `KNIGHT`
- `BaseRole`：基类，含 `player_id` / `name` / `role_type` / `is_alive` / `is_sheriff` / `used_skills`，提供 `is_wolf()` / `is_god()`
- 具体角色类（均继承 `BaseRole`）：

| 类 | 角色 | 关键状态/技能 |
|----|------|--------------|
| `Werewolf` | 狼人 | 无特殊技能字段 |
| `Villager` | 平民 | 无特殊技能字段 |
| `Seer` | 预言家 | `checked_players` 字典记录查验结果，`can_check` / `check_role` |
| `Witch` | 女巫 | `has_poison` / `has_medicine` / `used_medicine_this_round`，`can_save` / `can_poison` / `use_medicine` / `use_poison` / `reset_round` |
| `Hunter` | 猎人 | `can_shoot` / `death_confirmed`，`can_use_gun` / `confirm_death` / `use_gun` |
| `Guard` | 守卫 | `last_guarded` / `can_guard`，`can_guard_target` / `guard_player`（不能连续两晚守同一人） |
| `Idiot` | 白痴 | `revealed` / `can_vote` / `can_be_voted`，`can_reveal` / `reveal`（翻牌免死但失去投票权） |
| `WolfKing` | 狼王 | `can_shoot` / `can_explode`，`can_use_gun` / `use_gun` / `can_explode` / `explode`（开枪/自爆） |
| `Knight` | 骑士 | `can_challenge` / `challenged`，`can_challenge_player` / `challenge`（决斗） |

#### `game/ai_players.py` — AI 代理

**职责**：为每个角色生成对应的 LLM 代理，负责 Prompt 构造、OpenAI 调用、响应解析、记忆维护。

- `Memory`：对话记忆类，存储 `conversations` / `game_results` / `current_round_discussions`，提供按回合/最近 N 条检索与格式化。
- `BaseAIAgent`：所有代理基类。
  - `__init__(config, role)`：保存配置、创建 `OpenAI` 客户端、初始化 `Memory`。
  - `ask_ai(prompt, system_prompt, game_state, stream, speaker_name)`：**统一 LLM 调用入口**，支持流式输出与推理过程（`reasoning_content`）展示，失败时返回"弃票"兜底文案。
  - `_extract_target(response)`：用多组正则从自由文本中提取投票目标 ID 或判断弃票。
  - `discuss(game_state, speaker_name)` / `vote(game_state)` / `last_words(game_state)`：三大通用动作。
  - 各 `_generate_*_prompt` / `_get_*_prompt` 方法：构造用户 Prompt 与系统 Prompt。
- 角色专属代理（均继承 `BaseAIAgent`，覆盖或新增方法）：
  - `WerewolfAgent`：重写 `discuss` / `vote`，新增 `_get_werewolf_discussion_prompt` 等，支持狼队协作。
  - `VillagerAgent` / `SeerAgent`（新增 `check_player`）/ `WitchAgent`（新增 `use_potion`）/ `HunterAgent`（新增 `shoot`）/ `GuardAgent`（新增 `guard`）/ `IdiotAgent` / `WolfKingAgent`（新增 `shoot`）/ `KnightAgent`（新增 `challenge`）。
- `create_ai_agent(config, role)`：**工厂函数**，根据 `role.role_type` 返回对应代理子类实例。

### 3.4 工具层 — `utils/`

#### `utils/logger.py`

**职责**：日志系统 + 评测指标采集 + 报告生成。

- `ColoredFormatter`：控制台彩色日志格式化器（ANSI 颜色）。
- `GameLogger`：
  - 配置：`LOG_RETENTION_DAYS=7` / `MAX_LOG_SIZE_MB=10` / `MAX_BACKUP_COUNT=5`。
  - 初始化时创建 `logs/` `logs/archive` `test_analysis` `game_results` `game_stats` 目录，清理并归档旧日志，挂载 4 个 handler（游戏日志/调试日志/错误日志/控制台）。
  - 指标采集：`log_role_recognition` / `log_deception_attempt` / `log_vote` / `log_communication` / `log_survival` / `log_ability_usage` / `log_vote_validity`。
  - 回合/事件：`log_round` / `log_event` / `log_round_discussion` / `log_round_vote`。
  - 结算：`log_game_over` → `calculate_metrics` → `save_game_record` → `log_game_result`（单局 CSV）→ `log_multi_game_stats`（多轮 CSV）→ `_generate_analysis_report`（txt 报告）。
- `setup_logger(debug, log_dir)`：模块级工厂，返回 `GameLogger` 实例。

#### `utils/game_utils.py`

**职责**：通用工具函数。

| 函数 | 作用 |
|------|------|
| `load_config(config_path)` | 读取 JSON 配置文件 |
| `validate_game_config(config)` | 校验配置（区分随机/固定模式，校验角色数=玩家数、≥6人、狼人数合理、`multi_round_assignments` 完整性） |
| `format_game_state(game_state)` | 格式化游戏状态用于显示 |
| `get_random_target(players, exclude)` | AI 决策失败时的随机后备方案 |

#### `utils/env_loader.py`

**职责**：从 `.env` 加载环境变量，提供按 provider 获取 API Key/Base URL 的便捷函数。模块导入时自动调用 `load_env_vars()`。

> ⚠️ **注意**：该模块依赖 `python-dotenv`，但 `requirements.txt` 中**未声明**该依赖。若实际使用 `.env` 加载，需手动 `pip install python-dotenv`；目前项目主要通过 `config/ai_config.json` 配置 API Key，`env_loader.py` 在主流程中未被调用。

---

## 4. 核心类与函数说明

### 4.1 类关系图

```
BaseRole (roles.py)
  ├── Werewolf ├── Villager ├── Seer ├── Witch ├── Hunter
  ├── Guard ├── Idiot ├── WolfKing └── Knight
        │
        │  (create_ai_agent 工厂绑定)
        ▼
BaseAIAgent (ai_players.py)
  ├── WerewolfAgent ├── VillagerAgent ├── SeerAgent ├── WitchAgent
  ├── HunterAgent ├── GuardAgent ├── IdiotAgent
  ├── WolfKingAgent └── KnightAgent
        │
        │  (GameController 持有)
        ▼
GameController (game_controller.py)
  ├── self.players   : Dict[player_id, BaseRole]
  ├── self.ai_agents : Dict[player_id, BaseAIAgent]
  └── self.logger    : GameLogger
```

### 4.2 关键方法签名速查

```python
# game_controller.py
GameController(config: Dict)
game.run_game() -> None
game.check_game_over() -> bool                # 狼=0 或 狼≥好人
game.announce_winner() -> None                # 结算 + MVP/SVP + 写入 final_result
game.kill_player(player_id, reason, allow_last_words=True) -> None

# ai_players.py
agent.ask_ai(prompt, system_prompt=None, game_state=None, stream=True, speaker_name=None) -> str
agent.discuss(game_state, speaker_name=None) -> Dict   # {"type":"discuss","content":...}
agent.vote(game_state) -> Dict                          # {"target":player_id|"None","reason":...}
create_ai_agent(config: Dict, role: BaseRole) -> BaseAIAgent

# logger.py
setup_logger(debug=False, log_dir='logs') -> GameLogger
GameLogger.log_game_over(winner, final_state) -> None
GameLogger.calculate_metrics() -> Dict[str, float]
```

### 4.3 评测指标（6 类）

由 `GameLogger.calculate_metrics()` 计算，写入 `final_result["metrics"]`：

| 指标 | 含义 |
|------|------|
| `role_recognition_accuracy` | 角色识别准确率 |
| `deception_success_rate` | 欺骗成功率（狼人） |
| `voting_accuracy` | 投票准确率 |
| `communication_effectiveness` | 沟通有效性 |
| `survival_rate` | 生存率 |
| `ability_usage_accuracy` | 技能使用准确率 |
| `vote_validity_rate` | 投票有效率 |

### 4.4 玩家得分公式（`_calculate_player_score`）

- 存活到结束：+10
- 获胜阵营：+20
- 投票有效率 × 10
- 预言家查验：+5/次；女巫用药：+3/次；猎人开枪：+5/次；狼人刀人：+2/次
- 发言活跃度：+1/次

---

## 5. 游戏运行流程

```
main.py
  │ 解析参数 / 加载配置 / 应用预设 / 校验
  └─► for round in range(rounds):
        ├─ get_model_assignments_from_config()  分配模型到角色
        ├─ GameController(game_config)
        │     ├─ initialize_game()              创建角色 + AI 代理 + 狼队互认
        │     └─ run_game()
        │           ├─ while not check_game_over():
        │           │     ├─ night_phase()       狼人杀人 / 预言家查验 / 女巫药 / 守卫守护
        │           │     │     └─ 第一晚狼人只确认身份不杀人
        │           │     ├─ day_phase()
        │           │     │     ├─ 公布死亡 / 遗言
        │           │     │     ├─ sheriff_election_phase()  (可选警长竞选)
        │           │     │     ├─ discussion_phase()         轮流发言
        │           │     │     └─ voting_phase()             投票放逐
        │           │     │           └─ 平票 → tiebreaker_speech_phase → 重投
        │           │     └─ wolf_explode_phase()  (可选狼人自爆/指刀)
        │           └─ announce_winner()          结算 + MVP/SVP + 日志
        ├─ update_statistics()
        ├─ save_checkpoint()
        └─ export_analysis()
  └─ print_statistics()
```

**胜负判定**（`check_game_over`）：
- 狼人全部死亡 → 好人阵营胜利
- 狼人数量 ≥ 好人数量 → 狼人阵营胜利

---

## 6. 依赖关系

### 6.1 Python 包依赖（`requirements.txt`）

| 依赖 | 版本 | 用途 |
|------|------|------|
| `openai` | ≥1.0.0 | 核心依赖，所有 LLM 调用（含流式、`reasoning_content`、`extra_body`） |
| `pandas` | ≥1.3.0 | 数据处理（声明但代码中未直接使用） |
| `numpy` | ≥1.21.0 | 数据处理（声明但代码中未直接使用） |
| `python-dateutil` | ≥2.8.2 | 日期时间处理 |
| `regex` | ≥2022.1.18 | 正则（`ai_players._extract_target` 等使用标准库 `re`） |
| `tqdm` | ≥4.62.0 | 进度条（声明但代码中未直接使用） |

> 运行环境：**Python 3.8+**

### 6.2 模块间依赖

```
main.py ──► game.game_controller.GameController
        ──► utils.logger.setup_logger
        ──► utils.game_utils.load_config / validate_game_config

game_controller.py ──► game.roles.* (所有角色类)
                   ──► game.ai_players.create_ai_agent / BaseAIAgent
                   ──► utils.logger.GameLogger / setup_logger

ai_players.py ──► game.roles.BaseRole / RoleType
              ──► openai.OpenAI

roles.py      ──► (仅标准库 enum / logging)

logger.py     ──► (仅标准库)

env_loader.py ──► dotenv (第三方，未在 requirements.txt 声明)
```

### 6.3 依赖说明

- **外部服务依赖**：必须提供一个 OpenAI 兼容的 API 端点（`base_url` + `api_key` + `model`），支持 voapi 等代理服务。
- **未声明依赖**：`utils/env_loader.py` 引入 `python-dotenv`，但 `requirements.txt` 未包含；主流程未使用该模块，可忽略或补装。

---

## 7. 配置文件说明

### 7.1 `config/ai_config.json`（AI 模型配置）

```json
{
  "evaluation_settings": {
    "models_to_evaluate": ["GPT4O", "CLAUDE", "DEEPSEEK", ...],  // 参与评测的模型键名
    "export_format": ["json"]                                     // 可选 "json" / "csv"
  },
  "ai_players": {
    "GPT4O": {
      "baseurl": "https://your-api-endpoint.com/v1",
      "api_key": "your-api-key-here",
      "model": "gpt-4o-2024-11-20",
      "retry_attempts": 3,
      "timeout": 30,
      "show_reasoning": true,            // 是否在控制台展示模型思考链
      "extra_body": {...}                // 可选，原样透传给 API（如 DeepSeek thinking 开关）
    }
  }
}
```

- `show_reasoning` **不会**传给 API，仅控制程序是否打印 `reasoning_content`。
- 支持 8 种预设模型键：`GPT4O` / `CLAUDE` / `DEEPSEEK` / `GEMINI` / `QWEN` / `GROK` / `LLAMA` / `KIMI`。

### 7.2 `config/role_config.json`（角色配置）

```json
{
  "game_settings": {
    "total_players": 8,
    "day_time_limit": 180,
    "night_time_limit": 60,
    "role_rotation_interval": 20,   // 角色轮换间隔（用于 assign_models_to_roles）
    "random_roles": true            // 是否随机分配角色
  },
  "role_counts": { "werewolf": 2, "seer": 1, "witch": 1, "hunter": 1, "villager": 3 },
  "players": { "player1": {"name":"小欧","personality":"狡猾"}, ... },
  "multi_round_assignments": [      // 可选：指定每轮的角色→模型映射
    { "round": 1, "assignments": { "player1": "GPT4O", ... } }
  ]
}
```

- `random_roles=true` 时使用 `role_counts` + `players`；`false` 时使用 `roles` 固定分配。
- 校验规则见 `validate_game_config`：角色总数=玩家数、≥6 人、狼人数 >0 且 < 总数/2。

### 7.3 `config/preset_configs.json`（预设局配置）

按人数（`"6"`–`"12"`）组织，每人数下含多个 `configurations`（变体），每个变体含：
- 角色数量字段：`werewolf` / `seer` / `witch` / `hunter` / `villager`
- 特殊狼人字段：`wolf_king` / `stone_ghost` / `white_wolf_king` / `blood_moon_disciple`
- `custom_roles`：自定义角色（如"猎魔人"）
- `rules`：规则（`win_condition` / `witch_self_save` / `sheriff_election` / `wolf_self_explode` / `last_words` 等）

示例（6 人局）：
```json
{
  "name": "全网通用标准配置",
  "werewolf": 2, "seer": 1, "witch": 1, "hunter": 0, "villager": 2,
  "rules": { "win_condition": "屠边", "witch_self_save": true, "sheriff_election": false }
}
```

---

## 8. 项目运行方式

### 8.1 环境准备

```bash
# 1. 克隆
git clone https://github.com/hikariming/AIWolfGame.git
cd AIWolfGame

# 2. 安装依赖（Python 3.8+）
pip install -r requirements.txt

# 3. 创建配置（从示例复制后编辑填入真实 API Key）
cp config/ai_config.example.json config/ai_config.json
cp config/role_config.example.json config/role_config.json
```

### 8.2 启动命令

```bash
# 自动选择人数局（根据已配置模型数量推荐）
python main.py --rounds 1 --delay 0.5

# 指定 9 人局
python main.py --preset 9 --rounds 1 --delay 0.5

# 调试模式
python main.py --preset 8 --rounds 1 --debug

# 从中断处继续
python main.py --resume --rounds 100

# 自定义配置文件路径
python main.py --ai-config config/my_ai.json --role-config config/my_roles.json
```

### 8.3 命令行参数

| 参数 | 说明 | 默认值 |
|------|------|--------|
| `--preset` | 选择人数局（6-12） | 自动询问 |
| `--rounds` | 运行轮数 | 100 |
| `--delay` | 每步延迟（秒） | 1.0 |
| `--debug` | 调试模式（详细日志） | False |
| `--resume` | 从 `logs/checkpoint.json` 断点续玩 | False |
| `--role-config` | 角色配置文件 | `config/role_config.json` |
| `--ai-config` | AI 配置文件 | `config/ai_config.json` |
| `--export-path` | 评测数据导出目录 | `analysis` |

### 8.4 编程式调用

```python
from game.game_controller import GameController

config = {
    "game_settings": {"total_players": 9, "random_roles": True},
    "role_counts": {"werewolf": 3, "seer": 1, "witch": 1, "hunter": 1, "villager": 3},
    "players": {...},
    "model_assignments": {"player1": "GPT4O", ...},
    "ai_players": {"GPT4O": {"api_key":"...", "model":"gpt-4o", "baseurl":"...", "show_reasoning": True}},
    "delay": 0.5,
    "total_rounds": 1
}
game = GameController(config)
game.run_game()
print(game.game_state["final_result"]["winner"])
```

---

## 9. 数据流与统计产出

### 9.1 运行时自动生成的目录与文件

| 路径 | 内容 | 生成者 |
|------|------|--------|
| `logs/game_<ts>.log` | 游戏主日志（按大小轮转） | `GameLogger` |
| `logs/debug_<ts>.log` | 调试日志 | `GameLogger` |
| `logs/error_<ts>.log` | 错误日志 | `GameLogger` |
| `logs/game_record_<ts>.json` | 完整游戏记录 JSON | `GameLogger.save_game_record` |
| `logs/checkpoint.json` | 断点续玩数据 | `main.save_checkpoint` |
| `logs/archive/*.gz` | 归档的旧日志（>7 天压缩） | `GameLogger._cleanup_old_logs` |
| `game_results/game_result_<ts>.csv` | 单局结果（按玩家行） | `GameLogger.log_game_result` |
| `game_stats/multi_game_stats_<ts>.csv` | 多轮模型/角色统计 | `GameLogger.log_multi_game_stats` |
| `test_analysis/game_stats_<ts>.json` | 简要统计 | `GameLogger.save_game_record` |
| `test_analysis/analysis_report_<ts>.txt` | 文本分析报告 | `GameLogger._generate_analysis_report` |
| `analysis/analysis_<ts>.json` | 评测数据导出（JSON） | `main.export_analysis` |
| `analysis/model_performance_<ts>.csv` | 模型表现（CSV） | `main.export_analysis` |
| `analysis/role_performance_<ts>.csv` | 角色表现（CSV） | `main.export_analysis` |
| `analysis/game_details_<ts>.csv` | 游戏详情（CSV） | `main.export_analysis` |

### 9.2 关键数据流

```
游戏运行 ─► GameController.game_state (含 final_result/metrics)
        └─► GameLogger.game_record (含 rounds/events/game_stats)
                └─► save_game_record → JSON
                └─► log_game_result  → CSV (单局)
                └─► log_multi_game_stats → CSV (多轮汇总)

main.update_statistics ─► statistics 字典
                       └─► export_analysis → JSON/CSV
                       └─► save_checkpoint → checkpoint.json
```

---

## 10. 扩展指南

### 10.1 新增角色

1. 在 `game/roles.py` 中：
   - `RoleType` 枚举新增成员。
   - 新增继承 `BaseRole` 的角色类，实现状态字段与技能方法。
2. 在 `game/ai_players.py` 中：
   - 新增继承 `BaseAIAgent` 的代理类，实现 `_generate_discussion_prompt` / `_generate_vote_prompt` 及专属技能方法。
   - 在 `create_ai_agent` 工厂函数中添加 `elif` 分支。
3. 在 `game/game_controller.py` 的 `initialize_game` 中添加角色实例化分支。
4. 在 `config/preset_configs.json` 或 `role_config.json` 中配置数量。

### 10.2 新增 AI 模型

1. 在 `config/ai_config.json` 的 `ai_players` 下新增模型键与配置。
2. 把模型键加入 `evaluation_settings.models_to_evaluate`。
3. 确保模型数量 ≥ 选择的预设人数。

### 10.3 自定义评测指标

1. 在 `utils/logger.py` 的 `_init_metrics` 中新增指标字段。
2. 新增对应的 `log_xxx` 采集方法。
3. 在 `calculate_metrics` 中计算并返回。
4. 在 `GameController` 中新增 `_log_xxx` 转发方法，在合适阶段调用。

---

*本文档基于源码静态分析生成，覆盖项目架构、模块职责、关键类与函数、依赖关系及运行方式。如代码后续演进，请同步更新。*

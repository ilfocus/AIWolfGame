.PHONY: help install config run run-preset debug resume clean lint

# 默认 Python 解释器
PYTHON ?= python3

# 默认运行参数
PRESET ?= 9
ROUNDS ?= 1
DELAY ?= 0.5

help: ## 显示帮助信息
	@echo "AI狼人杀模拟器 - Make 命令帮助"
	@echo ""
	@echo "可用命令:"
	@echo "  make install      安装项目依赖"
	@echo "  make config       从示例复制配置文件（需自行编辑填入 API Key）"
	@echo "  make run          自动选择人数局运行游戏"
	@echo "  make run-preset   指定人数局运行（默认 9 人，可通过 PRESET=6|7|...|12 覆盖）"
	@echo "  make debug        调试模式运行"
	@echo "  make resume       从中断处继续游戏"
	@echo "  make clean        清理运行时生成的日志与数据目录"
	@echo ""
	@echo "示例:"
	@echo "  make run ROUNDS=5 DELAY=1.0"
	@echo "  make run-preset PRESET=12 ROUNDS=3"
	@echo "  make debug PRESET=8"

install: ## 安装项目依赖
	$(PYTHON) -m pip install --upgrade pip
	$(PYTHON) -m pip install -r requirements.txt

config: ## 从示例复制配置文件
	@if [ ! -f config/ai_config.json ]; then \
		cp config/ai_config.example.json config/ai_config.json; \
		echo "已创建 config/ai_config.json，请编辑填入真实 API Key"; \
	else \
		echo "config/ai_config.json 已存在，跳过"; \
	fi
	@if [ ! -f config/role_config.json ]; then \
		cp config/role_config.example.json config/role_config.json; \
		echo "已创建 config/role_config.json，请按需编辑"; \
	else \
		echo "config/role_config.json 已存在，跳过"; \
	fi

run: ## 自动选择人数局运行游戏
	$(PYTHON) main.py --rounds $(ROUNDS) --delay $(DELAY)

run-preset: ## 指定人数局运行（PRESET=6..12）
	$(PYTHON) main.py --preset $(PRESET) --rounds $(ROUNDS) --delay $(DELAY)

debug: ## 调试模式运行
	$(PYTHON) main.py --preset $(PRESET) --rounds $(ROUNDS) --delay $(DELAY) --debug

resume: ## 从中断处继续游戏
	$(PYTHON) main.py --resume --rounds $(ROUNDS)

clean: ## 清理运行时生成的日志与数据目录
	rm -rf logs/ game_results/ game_stats/ test_analysis/ analysis/
	@echo "已清理运行时生成目录"

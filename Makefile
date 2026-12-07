# DeskLink Sunshine 分支的规范校验、测试与本地 CI 命令入口
# 创建日期：2026-12-05
# 修改日期：2026-12-07

.PHONY: lint lint-all check verify verify-all ci-local latency-bench

lint: ## 规范校验(只查相对已合入上游提交的改动，含 workflow 清单检查)
	bash scripts/ci-local.sh lint

lint-all: ## 规范校验(全量，存量违规见 docs/charles-coding-baseline.md)
	bash scripts/check.sh --all

check: ## 运行测试(Vitest + macOS 原生构建与 test_sunshine)
	bash scripts/test.sh

verify: ## 交付闸门(增量规范校验 + 测试)
	bash scripts/ci-local.sh lint
	bash scripts/test.sh

verify-all: ## 全量闸门(全量规范校验 + 测试)，存量违规清零前不会通过
	bash scripts/check.sh --all
	bash scripts/test.sh

ci-local: ## 推送前在本机复现 GitHub CI(规范校验、提交信息扫描、macOS 构建与单元测试)
	bash scripts/ci-local.sh

latency-bench: ## 本机测量抓屏到编码延迟，用法 make latency-bench LABEL=<标签>，需先 make check 完成构建
	DESKLINK_LATENCY_BENCH=1 bash scripts/desklink_latency_bench.sh "$(LABEL)"

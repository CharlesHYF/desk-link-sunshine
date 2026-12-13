#!/usr/bin/env bash
# 在本机复现 GitHub CI 的规范校验、提交信息扫描与 macOS 构建测试，CI 各 job 也调用本脚本的对应步骤
# 创建日期：2026-12-05
# 修改日期：2026-12-11

set -uo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "${REPO_ROOT}" || exit 1

UPSTREAM_URL="https://github.com/SunshineStream/Sunshine.git"
UPSTREAM_REF="refs/remotes/upstream/master"

# 本仓库只运行这些 workflow，build-windows.yml 产出 DeskLink 内置的 Windows 组件；ci-macos.yml 只有 workflow_call 触发且没有调用方，保留它是因为上游测试读取该文件
ALLOWED_WORKFLOWS=(
	".github/workflows/verify.yml"
	".github/workflows/independent-verification.yml"
	".github/workflows/ci-macos.yml"
	".github/workflows/build-windows.yml"
)

# 获取上游 master 最新提交，离线时沿用本地已有的上游引用
fetch_upstream() {

	if ! git fetch --no-tags --quiet "${UPSTREAM_URL}" "+refs/heads/master:${UPSTREAM_REF}"; then
		echo "[WARN] 获取上游 master 失败，沿用本地已有的 ${UPSTREAM_REF}。" >&2
	fi
}

# 计算当前提交已合入的最新上游提交，作为规范校验与提交扫描的基线，取不到时输出空串
get_upstream_base() {

	if ! git rev-parse --verify --quiet "${UPSTREAM_REF}" >/dev/null; then
		return
	fi

	git merge-base HEAD "${UPSTREAM_REF}" || true
}

# 校验 workflow 目录只含允许的文件，防止同步上游时带入新的上游 workflow
check_workflows() {
	local workflow_file allowed is_allowed
	local status=0

	for workflow_file in .github/workflows/*; do

		if [ ! -f "${workflow_file}" ]; then
			continue
		fi

		is_allowed=0

		for allowed in "${ALLOWED_WORKFLOWS[@]}"; do

			if [ "${workflow_file}" = "${allowed}" ]; then
				is_allowed=1
			fi
		done

		if [ "${is_allowed}" = "0" ]; then
			echo "  [FAIL] ${workflow_file} 不在允许的 workflow 清单内，同步上游后须删除(清单见 scripts/ci-local.sh 与 AGENTS.md)"
			status=1
		fi
	done

	if ! grep -Eq '^  workflow_call:' .github/workflows/ci-macos.yml || grep -Eq '^  (push|pull_request|pull_request_target|schedule|workflow_dispatch|workflow_run|release):' .github/workflows/ci-macos.yml; then
		echo "  [FAIL] .github/workflows/ci-macos.yml 出现了 workflow_call 以外的触发方式，会在本仓库运行"
		status=1
	fi

	return "${status}"
}

# 仅执行 workflow 清单检查，供单元测试与本地快速排查使用
run_workflows() {
	echo "=== workflow 清单检查 ==="
	check_workflows
}

# 规范校验：只查本分支相对已合入上游提交的改动，同步上游带来的上游文件不计入
run_lint() {
	echo "=== 规范校验 ==="
	fetch_upstream

	local base
	base="$(get_upstream_base)"

	if [ -z "${base}" ]; then
		echo "[WARN] 取不到上游基线，退回与 master 的分叉点。" >&2
	fi

	check_workflows || return 1

	# shellcheck disable=SC2086
	bash scripts/check.sh --changed ${base}
}

# 提交信息扫描：只扫本仓库自己的提交，排除目标分支与上游已有的提交
run_commit_scan() {
	echo "=== 提交信息扫描 ==="
	fetch_upstream

	local target_ref="${CI_TARGET_REF:-origin/master}"
	local exclude_args=()

	if git rev-parse --verify --quiet "${target_ref}" >/dev/null; then
		exclude_args+=("^${target_ref}")
	fi

	if git rev-parse --verify --quiet "${UPSTREAM_REF}" >/dev/null; then
		exclude_args+=("^${UPSTREAM_REF}")
	fi

	local messages
	messages="$(git log --format='%B' HEAD ${exclude_args[@]+"${exclude_args[@]}"})"

	# 目标分支自身推送时范围为空，改扫最新一条非上游提交
	if [ -z "${messages}" ]; then
		messages="$(git log -1 --format='%B' HEAD "^${UPSTREAM_REF}" 2>/dev/null || true)"
	fi

	local status=0

	if printf '%s' "${messages}" | perl -CSD -e 'while(<>){exit 0 if /[\x{2010}-\x{2015}\x{2212}\x{2e3a}\x{2e3b}\x{ff0d}\x{2018}\x{2019}\x{201c}\x{201d}\x{300c}-\x{300f}\x{ff02}\x{ff07}\x{1F300}-\x{1FAFF}\x{1F1E6}-\x{1F1FF}\x{2600}-\x{27BF}\x{FE0F}]/} exit 1'; then
		echo "[NG] 提交信息含被禁字符(Unicode 破折号/引号/Emoji),请改用半角。"
		status=1
	fi

	if printf '%s' "${messages}" | grep -iEq 'co-authored-by:.*(claude|gpt|copilot|cursor|gemini|anthropic)|generated with .*(claude|copilot|cursor)|noreply@anthropic'; then
		echo "[NG] 提交信息含 AI 联合署名/水印,须仅署名提交者本人。"
		status=1
	fi

	if [ "${status}" = "0" ]; then
		echo "[OK] 提交信息干净。"
	fi

	return "${status}"
}

# macOS 构建与测试：Web 界面 Vitest、原生构建与 test_sunshine
run_test() {
	echo "=== macOS 构建与单元测试 ==="
	bash scripts/test.sh
}

# 按名称执行一个步骤，失败时中止
run_step() {
	local step_name="$1"
	local started_at
	started_at="$(date +%s)"

	if ! "run_${step_name}"; then
		echo "[NG] ${step_name} 未通过，请修复后再推送。"
		exit 1
	fi

	echo "[OK] ${step_name} 通过，用时 $(($(date +%s) - started_at)) 秒。"
}

STEP="${1:-all}"

case "${STEP}" in
	lint | commit_scan | test | workflows)
		run_step "${STEP}"
		;;
	all)
		run_step lint
		run_step commit_scan
		run_step test
		echo "[OK] 本地 CI 全部通过，可以推送。"
		;;
	*)
		echo "用法: ci-local.sh [lint|commit_scan|test|workflows|all]"
		exit 2
		;;
esac

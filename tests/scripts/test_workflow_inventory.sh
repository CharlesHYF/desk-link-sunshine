#!/usr/bin/env bash
# 校验 scripts/ci-local.sh 的 workflow 清单检查能拦截清单外 workflow 与 ci-macos.yml 的额外触发方式
# 创建日期：2026-12-07
# 修改日期：2026-12-11

set -uo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CI_LOCAL_SCRIPT="${PROJECT_ROOT}/scripts/ci-local.sh"

# 清除 pre-push 钩子导出的 GIT_DIR 等仓库定位变量，沙箱里的 git 只作用于沙箱仓库
while IFS= read -r git_env_name; do
	unset "${git_env_name}"
done < <(git rev-parse --local-env-vars)
unset GIT_NAMESPACE GIT_CEILING_DIRECTORIES GIT_DISCOVERY_ACROSS_FILESYSTEM GIT_QUARANTINE_PATH

SANDBOX_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/workflow-inventory.XXXXXX")"
trap 'rm -rf -- "${SANDBOX_ROOT}"' EXIT

FAILED_COUNT=0
PASSED_COUNT=0

# 在沙箱仓库中创建合规的 workflow 目录，ci-macos.yml 只含 workflow_call 触发
build_sandbox_repo() {
	local repo_dir="$1"

	mkdir -p "${repo_dir}/.github/workflows"
	git -C "${repo_dir}" init --quiet

	printf 'name: verify\non:\n  push:\n' >"${repo_dir}/.github/workflows/verify.yml"
	printf 'name: independent-verification\non:\n  pull_request:\n' >"${repo_dir}/.github/workflows/independent-verification.yml"
	printf 'name: CI-macOS\non:\n  workflow_call:\n    inputs:\n      release_version:\n        type: string\n' >"${repo_dir}/.github/workflows/ci-macos.yml"
}

# 在沙箱仓库中执行 workflow 清单检查，输出结果写入 ${SANDBOX_ROOT}/output.txt，返回检查的退出码
run_inventory_check() {
	local repo_dir="$1"

	(cd "${repo_dir}" && bash "${CI_LOCAL_SCRIPT}" workflows) >"${SANDBOX_ROOT}/output.txt" 2>&1
}

# 记录单个用例的断言结果
report_case() {
	local case_name="$1"
	local is_ok="$2"
	local detail="$3"

	if [ "${is_ok}" = "1" ]; then
		PASSED_COUNT=$((PASSED_COUNT + 1))
		echo "[OK] ${case_name}"
		return
	fi

	FAILED_COUNT=$((FAILED_COUNT + 1))
	echo "[NG] ${case_name}: ${detail}"
	sed 's/^/     /' "${SANDBOX_ROOT}/output.txt"
}

# WI-001：合规的 workflow 目录通过检查
test_compliant_repo_passes() {
	local repo_dir="${SANDBOX_ROOT}/compliant"
	build_sandbox_repo "${repo_dir}"

	if run_inventory_check "${repo_dir}"; then
		report_case "WI-001 合规目录通过检查" 1 ""
	else
		report_case "WI-001 合规目录通过检查" 0 "期望退出码 0，实际检查失败"
	fi
}

# WI-002：出现清单外的 workflow 时检查失败并点名该文件
test_unlisted_workflow_fails() {
	local repo_dir="${SANDBOX_ROOT}/unlisted"
	build_sandbox_repo "${repo_dir}"
	printf 'name: upstream\non:\n  push:\n' >"${repo_dir}/.github/workflows/ci-linux.yml"

	if run_inventory_check "${repo_dir}"; then
		report_case "WI-002 清单外 workflow 被拦截" 0 "期望检查失败，实际通过"
		return
	fi

	if grep -q '\.github/workflows/ci-linux\.yml 不在允许的 workflow 清单内' "${SANDBOX_ROOT}/output.txt"; then
		report_case "WI-002 清单外 workflow 被拦截" 1 ""
	else
		report_case "WI-002 清单外 workflow 被拦截" 0 "检查失败但没有点名 ci-linux.yml"
	fi
}

# WI-003：ci-macos.yml 增加 workflow_call 以外的触发方式时检查失败
test_extra_trigger_fails() {
	local trigger_name
	local repo_dir

	for trigger_name in push pull_request schedule workflow_dispatch; do
		repo_dir="${SANDBOX_ROOT}/trigger-${trigger_name}"
		build_sandbox_repo "${repo_dir}"
		printf 'name: CI-macOS\non:\n  workflow_call:\n  %s:\n' "${trigger_name}" >"${repo_dir}/.github/workflows/ci-macos.yml"

		if run_inventory_check "${repo_dir}"; then
			report_case "WI-003 ci-macos.yml 额外触发 ${trigger_name} 被拦截" 0 "期望检查失败，实际通过"
			continue
		fi

		if grep -q 'workflow_call 以外的触发方式' "${SANDBOX_ROOT}/output.txt"; then
			report_case "WI-003 ci-macos.yml 额外触发 ${trigger_name} 被拦截" 1 ""
		else
			report_case "WI-003 ci-macos.yml 额外触发 ${trigger_name} 被拦截" 0 "检查失败但没有给出触发方式提示"
		fi
	done
}

# WI-004：ci-macos.yml 完全没有 workflow_call 时检查失败
test_missing_workflow_call_fails() {
	local repo_dir="${SANDBOX_ROOT}/no-call"
	build_sandbox_repo "${repo_dir}"
	printf 'name: CI-macOS\non:\n  merge_group:\n' >"${repo_dir}/.github/workflows/ci-macos.yml"

	if run_inventory_check "${repo_dir}"; then
		report_case "WI-004 缺少 workflow_call 被拦截" 0 "期望检查失败，实际通过"
	else
		report_case "WI-004 缺少 workflow_call 被拦截" 1 ""
	fi
}

test_compliant_repo_passes
test_unlisted_workflow_fails
test_extra_trigger_fails
test_missing_workflow_call_fails

echo "通过 ${PASSED_COUNT} 项，失败 ${FAILED_COUNT} 项。"

if [ "${FAILED_COUNT}" != "0" ]; then
	exit 1
fi

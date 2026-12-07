#!/usr/bin/env bash
# 启动运动画面并运行抓屏到编码延迟基准，输出一行 Markdown 表格行
# 创建日期：2026-12-07
# 修改日期：2026-12-07

set -uo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "${REPO_ROOT}" || exit 1

BUILD_DIR="${SUNSHINE_BUILD_DIR:-cmake-build-ci}"
TEST_BINARY="${BUILD_DIR}/tests/test_sunshine"
MOTION_SOURCE="tools/macos-latency-bench/desklink_motion_window.mm"
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/desklink-latency.XXXXXX")"
MOTION_BINARY="${WORK_DIR}/desklink_motion_window"
RAW_OUTPUT="${WORK_DIR}/bench_output.txt"
RESULT_FILE="${WORK_DIR}/bench_result.txt"
MOTION_PID=""

# 关闭运动画面程序并删除临时目录，正常结束与异常退出都会执行
cleanup() {

	if [ -n "${MOTION_PID}" ]; then
		kill "${MOTION_PID}" 2>/dev/null || true
		wait "${MOTION_PID}" 2>/dev/null || true
	fi

	rm -rf "${WORK_DIR}"
}
trap cleanup EXIT INT TERM

# 从 DESKLINK_LATENCY 行中读取指定键的值，未找到时输出空串
get_field() {
	local line="$1"
	local key="$2"
	local field

	for field in ${line}; do
		if [ "${field%%=*}" = "${key}" ]; then
			echo "${field#*=}"
			return
		fi
	done
}

if [ $# -ne 1 ] || [ -z "$1" ]; then
	echo "用法：scripts/desklink_latency_bench.sh <标签>" >&2
	exit 2
fi
LABEL="$1"

if [ ! -x "${TEST_BINARY}" ]; then
	echo "[NG] 找不到 ${TEST_BINARY}，请先运行 make check 完成构建。" >&2
	exit 1
fi

export DESKLINK_LATENCY_BENCH="${DESKLINK_LATENCY_BENCH:-1}"
SECONDS_TOTAL="${DESKLINK_LATENCY_SECONDS:-180}"

echo "=== 编译运动画面程序 ===" >&2
if ! clang++ -std=c++17 -fobjc-arc -framework Cocoa -framework QuartzCore "${MOTION_SOURCE}" -o "${MOTION_BINARY}"; then
	echo "[NG] 运动画面程序编译失败。" >&2
	exit 1
fi

# 存活时间比测量时长多 60 秒，脚本被强杀时程序也会自行退出
"${MOTION_BINARY}" "$((SECONDS_TOTAL + 60))" &
MOTION_PID=$!
sleep 2

echo "=== 运行延迟基准(${SECONDS_TOTAL} 秒) ===" >&2
DESKLINK_LATENCY_OUTPUT="${RESULT_FILE}" "${TEST_BINARY}" --gtest_filter='DeskLinkLatencyBench.*' >"${RAW_OUTPUT}" 2>&1
TEST_STATUS=$?
grep -a -v "^profiling:" "${RAW_OUTPUT}" >&2

if [ "${TEST_STATUS}" -ne 0 ]; then
	echo "[NG] 基准用例失败，退出码 ${TEST_STATUS}。" >&2
	exit 1
fi

if [ -f "${RESULT_FILE}" ]; then
	cat "${RESULT_FILE}" >&2
else
	touch "${RESULT_FILE}"
fi

LATENCY_LINE="$(grep '^DESKLINK_LATENCY label=capture_to_encoded ' "${RESULT_FILE}" | tail -n 1)"
INTERVAL_LINE="$(grep '^DESKLINK_LATENCY label=frame_interval ' "${RESULT_FILE}" | tail -n 1)"
META_LINE="$(grep '^DESKLINK_LATENCY_META ' "${RESULT_FILE}" | tail -n 1)"

if [ -z "${LATENCY_LINE}" ] || [ -z "${META_LINE}" ]; then
	echo "[NG] 基准没有产生测量结果(用例被跳过，原因见上方 DESKLINK_LATENCY_SKIP 行)，不输出表格行。" >&2
	exit 1
fi

DATE_TEXT="$(date +%Y-%m-%d)"
COMMIT_TEXT="$(git rev-parse --short HEAD)"
MODEL_TEXT="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || uname -m) / macOS $(sw_vers -productVersion)"
CODEC_TEXT="$(get_field "${META_LINE}" codec)"
RESOLUTION_TEXT="$(get_field "${META_LINE}" width)x$(get_field "${META_LINE}" height)@$(get_field "${META_LINE}" fps)"
DURATION_TEXT="$(get_field "${META_LINE}" seconds) 秒"
FRAMES_TEXT="$(get_field "${META_LINE}" frames)"
DUPLICATE_TEXT="$(get_field "${META_LINE}" duplicate_frames)"
LATENCY_P50="$(get_field "${LATENCY_LINE}" p50_ms)"
LATENCY_P95="$(get_field "${LATENCY_LINE}" p95_ms)"
INTERVAL_P50="-"
INTERVAL_P95="-"
if [ -n "${INTERVAL_LINE}" ]; then
	INTERVAL_P50="$(get_field "${INTERVAL_LINE}" p50_ms)"
	INTERVAL_P95="$(get_field "${INTERVAL_LINE}" p95_ms)"
fi

echo "| ${DATE_TEXT} | ${COMMIT_TEXT} | ${LABEL} | ${MODEL_TEXT} | ${CODEC_TEXT} | ${RESOLUTION_TEXT} | ${DURATION_TEXT} | ${FRAMES_TEXT} | ${LATENCY_P50} / ${LATENCY_P95} | ${INTERVAL_P50} / ${INTERVAL_P95} | ${DUPLICATE_TEXT} |"

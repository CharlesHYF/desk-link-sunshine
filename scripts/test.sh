#!/usr/bin/env bash
# 运行 Web 界面与校验脚本单元测试，并在 macOS 上构建 Sunshine 后运行原生单元测试 test_sunshine
# 创建日期：2026-12-05
# 修改日期：2026-12-07

set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "${REPO_ROOT}"

# 构建目录沿用上游 cmake-build- 前缀约定，已被 .gitignore 的 cmake-*/ 忽略
BUILD_DIR="${SUNSHINE_BUILD_DIR:-cmake-build-ci}"

# 与上游 ci-macos.yml 一致：预编译依赖要求的最低 macOS 版本
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-15.0}"

# 初始化原生构建依赖的 lizardbyte-common 子模块(含 googletest)，新克隆或新 worktree 默认不含子模块内容
init_submodules() {
	echo "=== 初始化子模块 ==="

	git submodule update --init --recursive third-party/lizardbyte-common
}

# 安装 npm 依赖并运行 Vitest；锁文件未变化时跳过重复安装
run_web_tests() {
	echo "=== Web 界面单元测试(Vitest) ==="

	if [ ! -f node_modules/.package-lock.json ] || [ package-lock.json -nt node_modules/.package-lock.json ]; then
		npm ci --ignore-scripts
	fi

	npm test
}

# 运行独立验证证据校验脚本的 Python 单元测试
run_script_tests() {
	echo "=== 校验脚本单元测试(unittest) ==="

	python3 -m unittest discover -s tests/scripts -p "test_*.py"
}

# 运行 workflow 清单检查的 shell 自测
run_workflow_inventory_tests() {
	echo "=== workflow 清单检查自测(shell) ==="

	bash tests/scripts/test_workflow_inventory.sh
}

# 按上游 ci-macos.yml 的参数配置并构建，再运行 test_sunshine
run_native_tests() {
	echo "=== macOS 原生构建与单元测试(test_sunshine) ==="

	if [ "$(uname -s)" != "Darwin" ]; then
		echo "[NG] 原生测试只支持 macOS，本仓库的 CI 与本地闸门都在 macOS 上运行。"
		exit 1
	fi

	# Homebrew 的 FFmpeg 头文件会先于上游预编译 FFmpeg 被引用，头文件与静态库版本不一致导致 test_cbs 失败
	if [ -d "$(brew --prefix)/include/libavcodec" ]; then
		echo "[NG] 检测到 Homebrew FFmpeg 头文件 $(brew --prefix)/include/libavcodec，会遮住上游预编译 FFmpeg 的头文件。"
		echo "     先执行 brew unlink ffmpeg 再构建，构建完成后用 brew link ffmpeg 恢复。"
		exit 1
	fi

	local icu4c_root openssl_root opus_root qtbase_root qtsvg_root
	icu4c_root="$(brew --prefix icu4c@78)"
	openssl_root="$(brew --prefix openssl@4)"
	opus_root="$(brew --prefix opus)"
	qtbase_root="$(brew --prefix qtbase)"
	qtsvg_root="$(brew --prefix qtsvg)"

	export CPPFLAGS="${CPPFLAGS:+${CPPFLAGS} }-I${icu4c_root}/include"
	export LDFLAGS="${LDFLAGS:+${LDFLAGS} }-L${icu4c_root}/lib"
	export LIBRARY_PATH="${icu4c_root}/lib${LIBRARY_PATH:+:${LIBRARY_PATH}}"

	local launcher_args=()

	if command -v ccache >/dev/null 2>&1; then
		launcher_args=(
			-DCMAKE_C_COMPILER_LAUNCHER=ccache
			-DCMAKE_CXX_COMPILER_LAUNCHER=ccache
			-DCMAKE_OBJC_COMPILER_LAUNCHER=ccache
			-DCMAKE_OBJCXX_COMPILER_LAUNCHER=ccache
		)
	fi

	cmake \
		-B "${BUILD_DIR}" \
		-S . \
		-G Ninja \
		-DBUILD_DOCS=OFF \
		-DBUILD_TESTS=ON \
		-DBUILD_WERROR=ON \
		-DCMAKE_BUILD_TYPE=Release \
		-DICU_ROOT="${icu4c_root}" \
		-DOPENSSL_ROOT_DIR="${openssl_root}" \
		-DOpus_ROOT_DIR="${opus_root}" \
		-DQt6_DIR="${qtbase_root}/lib/cmake/Qt6" \
		-DQt6Svg_DIR="${qtsvg_root}/lib/cmake/Qt6Svg" \
		${launcher_args[@]+"${launcher_args[@]}"}

	cmake --build "${BUILD_DIR}" -j "$(sysctl -n hw.ncpu)"

	(cd "${BUILD_DIR}/tests" && ./test_sunshine --gtest_color=yes --gtest_output=xml:test_results.xml)
}

init_submodules
run_web_tests
run_script_tests
run_workflow_inventory_tests
run_native_tests

echo "[OK] 测试执行完毕(Web 界面、校验脚本与 macOS 原生单元测试)。"

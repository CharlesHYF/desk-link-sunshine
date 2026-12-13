# Windows 构建缺少 libtiff 回归用例
> 对应代码：`.github/workflows/build-windows.yml` 的"安装 MSYS2 UCRT64 依赖"步骤，`cmake/dependencies/common.cmake` 的 `pkg_check_modules(SUNSHINE_STATIC_TIFF REQUIRED IMPORTED_TARGET libtiff-4)`
> 自动化测试位置：GitHub Actions `build-windows` workflow（windows-2022），推送 `feature/**` 或 `master` 时运行
> 根因：静态链接 Qt 时 CMake 通过 pkg-config 查找 `libtiff-4`，依赖清单沿用上游列表，当前 MSYS2 的 `qt6-static` 6.12.1 运行依赖只剩 `vulkan-loader`，静态 Qt 需要的 libtiff、harfbuzz、freetype 等库不再连带安装，配置阶段先后报 `libtiff-4` 与 `WrapHarfbuzz` 找不到
> 状态：修复前 build-windows 运行 49085836919（缺 libtiff-4）与 49088431641（缺 harfbuzz）在"构建 Sunshine"步骤失败，49089329192 在"对比便携目录与构建树的代码段"步骤报 `cmp: command not found`；依赖清单按 qt6-static 6.12.1 的构建依赖补齐，修复后运行 49091020252 全部通过

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| WB-001 | P0 | 在 windows-2022 上运行 build-windows 的依赖安装与 CMake 配置 | 找到 `libtiff-4`，配置完成，不出现 `Package 'libtiff-4' not found` 或 `WrapHarfbuzz` 找不到 |
| WB-002 | P0 | 同一运行完成构建、PE 格式与交付标记校验 | 上传 `desk-link-sunshine-windows-amd64-lite` 产物，`sunshine.exe` 为 `pei-x86-64` |

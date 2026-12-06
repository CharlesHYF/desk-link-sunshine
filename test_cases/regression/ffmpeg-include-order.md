# FFmpeg 头文件优先级回归用例
> 对应文件：`cmake/compile_definitions/common.cmake`
> 自动化测试位置：`tests/unit/test_ffmpeg_headers.cpp`，由 `make check` 通过 `test_sunshine` 运行
> 根因：`include_directories(BEFORE SYSTEM ...)` 会反转参数顺序，`${Boost_INCLUDE_DIRS}` 实际排在最前，本机装有 Homebrew FFmpeg 时 `/opt/homebrew/include` 先于上游预编译 FFmpeg 头文件，头文件版本与静态库不一致，`CodedBitstreamTest.RewrittenParameterSetsRetainValidVuiMetadata/1` 失败
> 状态：修复前 2 个新用例与 `test_cbs` 的 HEVC 用例失败，修复后全部通过
> 上游文件改动：`cmake/compile_definitions/common.cmake` 把 Boost 目录拆到单独的 `include_directories(SYSTEM ...)` 调用

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| FI-001 | P0 | `AV_VERSION_MAJOR(avcodec_version())` 与 `LIBAVCODEC_VERSION_MAJOR` 对比 | 相等 |
| FI-002 | P0 | `AV_VERSION_MAJOR(avutil_version())` 与 `LIBAVUTIL_VERSION_MAJOR` 对比 | 相等 |
| FI-003 | P0 | `brew link ffmpeg` 状态下运行 `CodedBitstreamTest` | 全部通过 |

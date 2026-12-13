# 生成并安装 DeskLink 交付标记 desklink-sunshine.json，供打包时机器校验组件来源、提交与已带上的修复
# 创建日期：2026-12-11
# 修改日期：2026-12-13

# 标记里的来源名，DeskLink 打包工具按它识别本分支构建
set(DESKLINK_SUNSHINE_SOURCE "desk-link-sunshine")

# 本分支已交付的修复与功能，新增功能合入后在这里追加
set(DESKLINK_SUNSHINE_FEATURES
        "async-pin-approval"
        "pairing-unique-id"
        "privacy-mode")

# 留空时构建阶段读取源码目录的 git HEAD，无 git 的源码包构建须显式传入完整提交哈希
set(DESKLINK_SUNSHINE_COMMIT "" CACHE STRING "desklink-sunshine.json 记录的完整提交哈希，留空时读取 git HEAD")

set(DESKLINK_SUNSHINE_MARKER_NAME "desklink-sunshine.json")
set(DESKLINK_SUNSHINE_MARKER_BUILD_PATH "${CMAKE_BINARY_DIR}/${DESKLINK_SUNSHINE_MARKER_NAME}")
set(DESKLINK_SUNSHINE_MARKER_OUTPUTS "${DESKLINK_SUNSHINE_MARKER_BUILD_PATH}")

# macOS .app 构建在构建树的 Sunshine.app/Contents/Resources 下再写一份，便于直接运行与测试
if(APPLE AND NOT SUNSHINE_BUILD_HOMEBREW)
    list(APPEND DESKLINK_SUNSHINE_MARKER_OUTPUTS
            "${CMAKE_BINARY_DIR}/${CMAKE_PROJECT_NAME}.app/Contents/Resources/${DESKLINK_SUNSHINE_MARKER_NAME}")
endif()

# 构建参数写进配置文件，避免列表里的分号经过命令行被拆开
set(DESKLINK_SUNSHINE_MARKER_PARAMS "${CMAKE_BINARY_DIR}/desklink_marker_params.cmake")
file(CONFIGURE
        OUTPUT "${DESKLINK_SUNSHINE_MARKER_PARAMS}"
        CONTENT [=[
set(DESKLINK_SUNSHINE_SOURCE "@DESKLINK_SUNSHINE_SOURCE@")
set(DESKLINK_SUNSHINE_FEATURES "@DESKLINK_SUNSHINE_FEATURES@")
set(DESKLINK_SUNSHINE_COMMIT "@DESKLINK_SUNSHINE_COMMIT@")
set(DESKLINK_SUNSHINE_SOURCE_DIR "@CMAKE_SOURCE_DIR@")
set(DESKLINK_SUNSHINE_MARKER_OUTPUTS "@DESKLINK_SUNSHINE_MARKER_OUTPUTS@")
]=]
        @ONLY)

# 每次构建都重新读取提交哈希，内容不变时不改写文件
add_custom_target(desklink_sunshine_marker ALL
        COMMAND "${CMAKE_COMMAND}"
                "-DDESKLINK_SUNSHINE_MARKER_PARAMS=${DESKLINK_SUNSHINE_MARKER_PARAMS}"
                -P "${CMAKE_SOURCE_DIR}/cmake/scripts/desklink_write_marker.cmake"
        COMMENT "Generating ${DESKLINK_SUNSHINE_MARKER_NAME}"
        VERBATIM)

# .app 目录由 sunshine 目标生成，先构建它再写入 Resources
add_dependencies(desklink_sunshine_marker sunshine)

if(WIN32)
    install(FILES "${DESKLINK_SUNSHINE_MARKER_BUILD_PATH}"
            DESTINATION "."
            COMPONENT application)
elseif(APPLE AND NOT SUNSHINE_BUILD_HOMEBREW)
    install(FILES "${DESKLINK_SUNSHINE_MARKER_BUILD_PATH}"
            DESTINATION "${CMAKE_PROJECT_NAME}.app/Contents/Resources"
            COMPONENT Runtime)
endif()

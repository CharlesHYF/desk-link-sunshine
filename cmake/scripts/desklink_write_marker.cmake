# 按构建参数写出 DeskLink 交付标记 desklink-sunshine.json，记录来源、完整提交哈希与功能列表
# 创建日期：2026-12-11
# 修改日期：2026-12-11

include("${DESKLINK_SUNSHINE_MARKER_PARAMS}")

set(commit_hash "${DESKLINK_SUNSHINE_COMMIT}")

if(commit_hash STREQUAL "")
    find_package(Git QUIET)

    if(NOT GIT_EXECUTABLE)
        message(FATAL_ERROR "未找到 git，无法读取提交哈希；请用 -DDESKLINK_SUNSHINE_COMMIT=<完整提交哈希> 指定")
    endif()

    execute_process(
            COMMAND "${GIT_EXECUTABLE}" rev-parse HEAD
            WORKING_DIRECTORY "${DESKLINK_SUNSHINE_SOURCE_DIR}"
            OUTPUT_VARIABLE commit_hash
            RESULT_VARIABLE git_result
            OUTPUT_STRIP_TRAILING_WHITESPACE)

    if(NOT git_result EQUAL 0)
        message(FATAL_ERROR "读取 ${DESKLINK_SUNSHINE_SOURCE_DIR} 的 git HEAD 失败；请用 -DDESKLINK_SUNSHINE_COMMIT=<完整提交哈希> 指定")
    endif()
endif()

string(TOLOWER "${commit_hash}" commit_hash)

# CMake 正则不支持 {n} 量词，长度单独校验
string(LENGTH "${commit_hash}" commit_length)

if(NOT commit_hash MATCHES "^[0-9a-f]+$" OR NOT commit_length EQUAL 40)
    message(FATAL_ERROR "提交哈希须为 40 位十六进制完整哈希，实际为: ${commit_hash}")
endif()

set(features_json "")

foreach(feature IN LISTS DESKLINK_SUNSHINE_FEATURES)

    if(NOT features_json STREQUAL "")
        string(APPEND features_json ",")
    endif()

    string(APPEND features_json "\"${feature}\"")
endforeach()

set(marker_content "{\"source\":\"${DESKLINK_SUNSHINE_SOURCE}\",\"commit\":\"${commit_hash}\",\"features\":[${features_json}]}\n")

foreach(output_path IN LISTS DESKLINK_SUNSHINE_MARKER_OUTPUTS)
    set(existing_content "")

    if(EXISTS "${output_path}")
        file(READ "${output_path}" existing_content)
    endif()

    if(NOT existing_content STREQUAL marker_content)
        get_filename_component(output_dir "${output_path}" DIRECTORY)
        file(MAKE_DIRECTORY "${output_dir}")
        file(WRITE "${output_path}" "${marker_content}")
        message(STATUS "已写入 ${output_path}: commit ${commit_hash}")
    endif()
endforeach()

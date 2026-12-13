# Windows 组件构建与交付标记（windows-build）
> 模块职责：从本分支源码构建 Sunshine Windows x64 lite 便携目录，供 DeskLink Windows 安装包内置，并用交付标记记录来源与提交
> 负责人：Claude Opus 5.5
> 需求来源：DeskLink Windows 安装包内置的上游 LizardByte v2026.914.233613 没有本分支的 `async-pin-approval` 修复
> 关联代码：`.github/workflows/build-windows.yml`、`cmake/packaging/desklink_marker.cmake`、`cmake/scripts/desklink_write_marker.cmake`、`cmake/packaging/common.cmake`
> 关联测试：`tests/integration/test_desklink_marker.cpp`，用例见 `test_cases/unit/desklink-marker.md`
> 状态：已实现

## 功能描述
`build-windows.yml` 在 GitHub 托管的 windows-2022 上用 MSYS2 UCRT64 工具链构建，依赖清单与 cmake 参数取自上游 `ci-windows.yml` 的 Windows-AMD64 配置，去掉文档、MSI 安装器、签名与覆盖率相关步骤。构建完成后执行 `cpack -G ZIP`，与 LizardByte 发布的 `Sunshine-Windows-AMD64-lite.zip` 使用同一个生成器，解压后上传为 artifact `desk-link-sunshine-windows-amd64-lite`。

触发方式：推送 `master`、`feature/**`、`agents/**` 或手动触发。该 workflow 不跑单元测试，不属于 `ci` 必需检查。

## 交付标记
构建产出 `desklink-sunshine.json`，单行 JSON，字段如下：

| 字段 | 含义 |
| ---- | ---- |
| `source` | 固定为 `desk-link-sunshine`，DeskLink 打包工具按它区分本分支构建与上游构建 |
| `commit` | 构建所用源码的 40 位完整提交哈希，默认读取 `git rev-parse HEAD`，无 git 的源码包构建用 `-DDESKLINK_SUNSHINE_COMMIT=<哈希>` 传入 |
| `features` | 已带上的修复与功能，集中维护在 `cmake/packaging/desklink_marker.cmake` 的 `DESKLINK_SUNSHINE_FEATURES` |

安装位置：Windows 在 `sunshine.exe` 同级目录；macOS 在 `Sunshine.app/Contents/Resources/`，构建树里的 `.app` 同时写一份供测试读取。

## 修复核验
cpack 打包时剥离符号(`CPACK_STRIP_FILES`)，因此 workflow 在构建树未剥离的 `build/sunshine.exe` 上用 `nm -C` 核验 `nvhttp::submit_pin`、`nvhttp::register_pairing_result_callback`、`nvhttp::expire_pin_submission` 三个异步 PIN 审批修复引入的函数存在，再用 `objcopy --only-section=.text` 对比构建树与便携目录 `sunshine.exe` 的代码段一致。未剥离的 `sunshine.exe` 另行上传为 artifact `desk-link-sunshine-windows-amd64-unstripped`(保留 14 天)，供本机复核，不随安装包分发。

workflow 在上传前校验便携目录含 `sunshine.exe`、`tools/sunshinesvc.exe`、`assets/web` 与交付标记，且标记的 `commit` 等于 `github.sha`、`features` 含 `async-pin-approval`，`sunshine.exe` 与 `tools/sunshinesvc.exe` 经 `objdump -f` 核验文件格式为 `pei-x86-64`，任一不符则构建失败。

## 上游文件改动
- `cmake/packaging/common.cmake`：在平台打包之前 include `desklink_marker.cmake`，使 macOS 签名覆盖标记文件。

## 异常场景
- 构建机没有 git 且未传 `DESKLINK_SUNSHINE_COMMIT`：构建失败并提示传入完整提交哈希。
- 提交哈希不是 40 位十六进制：构建失败。
- 可执行文件依赖了未随包分发的 MSYS2 DLL：workflow 的 `ldd` 检查失败。

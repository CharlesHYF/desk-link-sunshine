# 输入注入基准运行说明
`DeskLinkInputBench.MouseMove` 以 1000 Hz 调用 `platf::move_mouse` 注入鼠标移动，统计单次调用耗时 p50 与 p95，并用 listen-only `CGEventTap` 统计系统实际投递的 mouseMoved 事件数与水平位移总和，对比发送数与位移是否一致。检查结论与依据见 `docs/modules/macos-capture.md` 的 M6 小节。

## 权限要求
- 输入监控：运行测试的终端或宿主程序需在 系统设置 > 隐私与安全性 > 输入监控 中授权，否则无法创建事件监听。
- 辅助功能：部分系统版本创建事件监听也要求该权限，缺失时同样无法创建。
- virtualhid 运行时：需要 libvirtualhid 能创建虚拟鼠标；运行时不可用时用例直接 SKIPPED。

缺少以上任一条件时，用例 SKIPPED 并在结果文件写入 `DESKLINK_INPUT_SKIP reason=<原因>`，不算通过的测量。

## 运行
```bash
make check
DESKLINK_INPUT_BENCH=1 DESKLINK_INPUT_OUTPUT=/tmp/desklink_input.txt cmake-build-ci/tests/test_sunshine --gtest_filter='DeskLinkInputBench.*'
cat /tmp/desklink_input.txt
```

测试进程的标准输出被测试框架接管，结果以文件为准，必须设置 `DESKLINK_INPUT_OUTPUT`。未设置 `DESKLINK_INPUT_BENCH=1` 时用例 SKIPPED，`make check` 不受影响。

| 环境变量 | 默认值 | 说明 |
| -------- | ------ | ---- |
| `DESKLINK_INPUT_BENCH` | 未设置 | 设为 1 才执行 |
| `DESKLINK_INPUT_SECONDS` | 30 | 发送时长，1 到 600 的整数，非法值直接 FAIL |
| `DESKLINK_INPUT_OUTPUT` | 未设置 | 结果文件路径，追加写入 |

## 输出字段
- `DESKLINK_LATENCY label=input_move_mouse_call ...`：单次 `platf::move_mouse` 调用耗时，字段含义同抓屏基准。
- `DESKLINK_INPUT`：`sent_events` 与 `received_events` 为发送与监听到的事件数；`sent_signed_dx` 与 `received_signed_dx` 为带符号水平位移总和；`sent_abs_dx` 与 `received_abs_dx` 为位移绝对值总和。

发送的位移序列为 3、-1、2、-3、1、-2 循环，带符号总和每 6 次归零，光标基本停在原位；绝对值总和用于避免带符号相互抵消后漏判。运行期间物理鼠标不要移动，否则会被计入接收事件。

## 判定
用例断言 `received_events >= sent_events` 且 `received_abs_dx >= sent_abs_dx`，任一不满足即 FAIL；接收值大于发送值只在物理鼠标被移动时出现，不判失败。带符号总和只输出不断言。

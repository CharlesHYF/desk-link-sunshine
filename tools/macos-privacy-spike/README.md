# macOS 防窥预研原型
一次性实测代码，不参与构建；结论见 `docs/modules/macos-privacy.md`。

编译与运行（终端需已授予屏幕录制权限）：

```bash
clang++ -std=c++17 -fobjc-arc -framework Cocoa -framework ScreenCaptureKit -framework CoreMedia -framework CoreVideo desklink_overlay_exclude_spike.mm -o overlay_spike && ./overlay_spike
clang++ -std=c++17 -fobjc-arc -framework Cocoa -framework ScreenCaptureKit -framework CoreMedia -framework CoreVideo desklink_virtual_display_spike.mm -o virtual_display_spike && ./virtual_display_spike
```

运行遮罩原型时物理屏会被黑色遮罩覆盖约 20 秒。

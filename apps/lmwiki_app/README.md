# lmwiki_app

失传媒体中文维基的**非官方**第三方 Android 客户端（Flutter）。

- 数据引擎：[`packages/lmwiki_core`](../../packages/lmwiki_core)，本目录不重复实现解析、数据库或网络层。
- 平台策略：Android 为唯一正式目标，macOS 仅辅助调试，iOS 延期（见 `docs/adr/0010-android-first.md`）。
- 应用内所有正文、标签与元信息来自上游 Wiki，正文授权 CC BY-SA 4.0；
  关于页固定展示非官方声明、来源与授权入口。

## 运行

```bash
export PATH="$HOME/development/flutter-sdk/bin:$PATH"
flutter pub get
flutter devices          # 需要一台开启 USB 调试的 Android 真机
flutter run -d <deviceId>
```

构建安装包（V1.0 通过 GitHub Releases 分发 APK）：

```bash
flutter build apk --debug     # 开发验证
flutter build apk --release   # 发布签名待后续阶段配置
```

## 测试

```bash
flutter analyze
flutter test test                 # 单元 / Widget / Golden
flutter test integration_test -d <deviceId>   # Android 真机能力验证
```

性能采样写入应用私有目录的 `perf.json`（启动、首帧、同步、搜索），不上报；
取法：`adb shell run-as community.lmwiki.lmwiki_app cat files/lmwiki/perf.json`。

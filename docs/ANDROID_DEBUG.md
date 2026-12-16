# Android 本机调试

## 工具链

使用根目录 `flutter.ps1` 和 `android-env.ps1`，只设置子进程环境，不修改全局 PATH。

| 工具 | 已有配置 |
| --- | --- |
| Flutter / Dart | 3.47.8 / 3.13.7 |
| Oracle JDK | 25.0.5.0.3，须含 jlink，不能用缺失 jlink 的 JBR |
| Platform / Build Tools | 36（JNI 另需 35）/ 36.0.0 |
| NDK / CMake | 28.2.13676358 / 3.22.1 |
| Gradle / AGP / Kotlin | 9.3.1 / 9.1.0 / 2.4.0，以当前工程为准 |
| Android | 最低 API 24，target/compile 36 |

SDK 在工程外的现有工具目录，实际路径从 `android-env.ps1` / `flutter.ps1` 读取。PUB_CACHE、临时文件和本地配置在 `.tools/`，不提交。已有依赖优先复用；SDK 缓存/loopback 权限不足属于环境失败，不计测试通过。

## 调试入口

```powershell
. ./android-env.ps1
adb devices -l
./scripts/android/run_android_debug.ps1
# 多设备时明确指定
./scripts/android/run_android_debug.ps1 -DeviceId '<设备ID>'
```

先确认设备在线、授权和解锁。脚本按设备 ABI 构建，APK 经工具目录 `horizon-artifacts/` 英文路径暂存再启动 Flutter；Windows aapt/ADB 对中文路径有已知兼容问题，暂存不能省略。

`r` 热重载、`R` 热重启、`q` 退出。`-SkipBuild` 仅用于源码/配置未变的已有包重试。Kotlin、清单、Gradle、插件或 define 改动后重新构建。帧率评估使用 `-Mode profile`，不以 Debug 代表 Release 性能。


## 按范围验证

```powershell
```

静态分析使用同 SDK 的 Dart 分析器（验证入口已封装）。此前 Flutter 分析服务发生过 LSP 初始化异常，工具崩溃不能当业务报错或分析通过。直接 Flutter 调用在 `flutter_app/` 下使用显式 `-FlutterArguments` 数组：

```powershell
../flutter.ps1 -FlutterArguments @('test','--no-pub','test/connection_sheet_test.dart')
```

## 设备数据与截图

每次安装重新读取签名、版本、实际设置/存档及同意文件基线；同签名覆盖后逐项核对。签名不一致时停止，不卸载、清数据或更换密钥。MIUI `INSTALL_FAILED_USER_RESTRICTED` 由用户在手机上允许安装。

```powershell
python scripts/android/capture_android_app.py --device '<设备ID>' --name home
```

截图脚本只捕获本 App 前台，拒绝锁屏和其他 App。USB 不转发游戏 UDP；手机与游戏须在互通 LAN，Data Out 指向手机 IPv4 和端口。Web 只用于布局预览。

## 官方依赖替代流程

- 已批准的官方 SDK 下载入口是 `scripts/android/install_android_sdk.ps1`，配合 `install_android_packages.py --offline`；按官方清单验证大小/哈希后安装，JDK/Gradle ZIP 另核对 SHA-256。
- 本机官方 Maven 缓存仅监听 `127.0.0.1:18765`，由 `ensure_android_cache.ps1` 按需启动；固定上游为 Google Android Maven、Maven Central、Gradle Plugin Portal 和 Flutter storage，保留证书校验，不监听 LAN。
- 对应 init 配置位于工具目录 `gradle-cache/init.d/`。历史代理 `127.0.0.1:7890` 不是固定前提，先查当前设置，不改全局代理。不要因任意错误清空缓存或反复预热。
- 新增联网安装失败先询问；不关闭 TLS 校验绕过。


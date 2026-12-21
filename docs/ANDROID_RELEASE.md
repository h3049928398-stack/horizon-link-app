# Android 签名构建与升级


## 本机配置与构建

1. 公开资料参考 `config/release.example.json`，本机实际文件为 `.tools/release/public-metadata.json`，包含公开开发者、联系邮箱、政策 URL/生效日期和备案号，不包含签名口令。
2. 保管人在当前本机私密会话设置 `HL_KEYSTORE`（绝对路径）、`HL_STORE_PASSWORD`、`HL_KEY_ALIAS`、`HL_KEY_PASSWORD`；不打印或保存到聊天、日志、命令参数。
3. `./scripts/android/build_android_release.ps1 -CheckOnly` 做预检；省略该参数构建 APK，`-Format appbundle` 构建 AAB。预检不能证明备案真实性或线上政策可访问。
4. Android 应用内更新的打包渠道、COS 清单与发行步骤见 [Android 应用内更新](ANDROID_UPDATES.md)。
5. 脚本自动合并 `config/weekly-content.json` 的 FH6/FH5 周内容、公告和车图 define。Release 缺必要配置/签名失败，无 debug 回退。
6. Profile/Release 使用新英文源码副本、固定依赖离线解析，副本仅追加既有 Kotlin 增量编译例外；最终 APK 经英文路径暂存。不能复用旧包冒充本轮构建。
7. 脚本核对 APK 签名并拒绝标准 Android Debug 证书，记录公开证书与 SHA-256；AAB 另核对上传证书。不会自动安装、上传或发布。

默认保留三 ABI、原 package ID 和生产证书。公开证书指纹是安装更新身份，不是 APK 文件哈希；口令与私钥不进入证据。密钥须长期安全保存并有独立加密备份。

构建日志成功只显示摘要，详细日志留在 `artifacts/verification/`；失败保留退出码及有限错误上下文。预检、签名校验和英文暂存步骤不因日志精简而省略。

## 数据保留

- 安装前重新检查当前设备、签名、版本、真实记录/设置及同意文件，保存只读基线，不沿用历史记录数。
- 设置 → 数据备份与恢复，通过系统文件选择器导出 version 2 JSON，立即读回并独立保存；测试安装中恢复后核对记录 ID、采样、时间、设置及回放。
- 导入整体验证，用户确认后替换；写盘失败不改内存，不迁移隐私同意、周缓存或 Cookie。
- Android 不允许不同签名直接覆盖同包名。签名不兼容时停止；仅在备份读回、独立恢复及用户确认迁移步骤后另行安排迁移，不直接卸载或清数据。
- 后续同生产证书、更高 versionCode 覆盖升级后核对实际数据。不要生成新密钥解决不匹配。

自动保存保持 version 2、串行写入、录制约五秒检查点与 inactive/paused 刷盘；未结束快照 `ended: null` 可查看但不判完赛。损坏文件阻止自动覆盖。强杀仍可能丢失未落盘样本，不能承诺零损失。`allowBackup=false` 不依赖系统云备份。


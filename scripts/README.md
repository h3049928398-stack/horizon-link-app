# Horizon Link 脚本

从仓库根目录运行文档中的命令。

| 目录 | 用途 | 常用入口 |
| --- | --- | --- |
| [android](android/) | Android SDK、缓存、构建和真机调试 | `run_android_debug.ps1`、`build_android_release.ps1` |
| [ios](ios/) | iOS 源码导出、构建与打包 | `prepare_ios.py` |
| [assets](assets/) | 字体、车辆图片、车标和应用图标 | `prepare_flutter_fonts.py`、`prepare_hd_car_images.py` |
| [maps](maps/) | FH5 / FH6 地图处理、地点导入与校准 | `extract_fh5_map.py`、`extract_fh6_map.py` |
| [weekly](weekly/) | 周赛内容校验、发布与网关配置 | `publish_weekly_content.py`、`configure_weekly_gateway.py` |
| [release](release/) | 发行预检与隐私政策导出 | `release_preflight.py`、`export_privacy_policy.py` |
| [shared](shared/) | 构建和验证共用的日志工具 | `check_log.py` |
| [vendor](vendor/) | 随项目维护的第三方地图解析器及许可证 | `fh6_nav/` |

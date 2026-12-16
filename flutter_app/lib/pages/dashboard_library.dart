import 'package:flutter/material.dart';

import '../widgets/app_menu.dart';

import '../app_controller.dart';
import '../widgets/app_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/dash_canvas.dart';
import 'dashboard_screen.dart';
import 'custom_dashboard_editor.dart';

import 'package:flutter/services.dart';

import 'settings_page.dart';

class DashboardLibrary extends StatelessWidget {
  final AppController app;
  const DashboardLibrary({super.key, required this.app});
  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.fromLTRB(
      appGutter,
      10,
      appGutter,
      24 + LiquidGlass.bottomClearanceOf(context),
    ),
    children: [
      Material(
        color: Colors.transparent,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            app.connected ? Icons.wifi_rounded : Icons.wifi_off_rounded,
            color: app.connected ? context.appAccentText : context.appMuted,
            size: 20,
          ),
          title: LText('${app.status} · ${app.packets} 个数据包'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LText('连接', style: TextStyle(color: context.appAccentText)),
              const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
          onTap: () => showConnection(context, app),
        ),
      ),
      const SectionLabel('仪表样式'),
      _featuredDashboard(context),
      const SizedBox(height: 12),
      AppGroup(
        children: [
          _dashboardTile(
            context,
            DashboardStyle.professional,
            '专业仪表',
            '换挡灯 · 圈速 · 驾驶输入',
          ),
          const Divider(indent: 12, endIndent: 12),
          _dashboardTile(
            context,
            DashboardStyle.gt,
            'GT 竞速',
            '中央大挡位 · 圈速分区 · 高对比',
          ),
          const Divider(indent: 12, endIndent: 12),
          _dashboardTile(
            context,
            DashboardStyle.endurance,
            '耐力赛',
            '弧形转速 · 圈速对照 · 燃油',
          ),
          const Divider(indent: 12, endIndent: 12),
          _dashboardTile(
            context,
            DashboardStyle.rally,
            '拉力赛',
            '超大车速 · 醒目挡位 · 踏板输入',
          ),
        ],
      ),
      SectionLabel(
        app.settings.language == 'en' ? 'Custom dashboards' : '自定义仪表盘',
      ),
      for (final entry in app.settings.customDashboards.entries) ...[
        Material(
          color: context.appSurface,
          shape: context.panelShape(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              InkWell(
                onTap: () => openDashboardSelection(
                  context,
                  app,
                  DashboardRef.custom(entry.key),
                ),
                child: AspectRatio(
                  aspectRatio: 1280 / 540,
                  child: IgnorePointer(
                    child: DashCanvas(
                      frame: app.frame,
                      shiftTargetRpm: app.limiter.shiftTargetRpm,
                      settings: app.settings,
                      style: DashboardStyle.professional,
                      customLayout: entry.value,
                      hasData: app.hasTelemetry,
                      navigation: app.navigation,
                    ),
                  ),
                ),
              ),
              ListTile(
                title: Text(entry.value.name),
                onTap: () => openDashboardSelection(
                  context,
                  app,
                  DashboardRef.custom(entry.key),
                ),
                trailing: AppMenu<String>(
                  key: ValueKey('custom-menu-${entry.key}'),
                  onChanged: (action) async {
                    if (action == 'edit') {
                      await showCustomDashboardEditor(
                        context,
                        app,
                        id: entry.key,
                      );
                    } else if (action == 'copy') {
                      await Clipboard.setData(
                        ClipboardData(text: entry.value.code),
                      );
                    } else {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialog) => LiquidGlassAlertDialog(
                          title: Text(
                            app.settings.language == 'en'
                                ? 'Delete layout?'
                                : '删除自定义方案？',
                          ),
                          content: Text(
                            app.settings.language == 'en'
                                ? 'The active layout returns to Basic. If this is the race target, automatic switching is disabled. Back up first.'
                                : '若正在使用则回基础仪表；若为赛事目标则改为不切换。请先备份。',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog, false),
                              child: Text(
                                app.settings.language == 'en' ? 'Cancel' : '取消',
                              ),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(dialog, true),
                              child: Text(
                                app.settings.language == 'en' ? 'Delete' : '删除',
                              ),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        try {
                          await app.saveCustomDashboard(entry.key, null);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  app.settings.language == 'en'
                                      ? 'Delete failed; original layout retained.'
                                      : '删除失败，原方案已保留。',
                                ),
                              ),
                            );
                          }
                        }
                      }
                    }
                  },
                  name: entry.value.name,
                  symbol: 'ellipsis.circle',
                  icon: const Icon(Icons.more_vert),
                  destructive: 2,
                  options: [
                    ('edit', app.settings.language == 'en' ? 'Edit' : '编辑'),
                    (
                      'copy',
                      app.settings.language == 'en' ? 'Copy code' : '复制代码',
                    ),
                    ('delete', app.settings.language == 'en' ? 'Delete' : '删除'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      OutlinedButton.icon(
        key: const ValueKey('add-custom-dashboard'),
        onPressed:
            app.settings.customDashboards.length >= CustomDashboard.maxSchemes
            ? null
            : () => showCustomDashboardEditor(context, app),
        icon: const Icon(Icons.add),
        label: Text(
          app.settings.language == 'en' ? 'Add custom dashboard' : '新增自定义仪表盘',
        ),
      ),
    ],
  );
  Widget _preview(DashboardStyle style) => AspectRatio(
    aspectRatio: 1280 / 540,
    child: IgnorePointer(
      child: DashCanvas(
        frame: app.frame,
        shiftTargetRpm: app.limiter.shiftTargetRpm,
        settings: app.settings,
        style: style,
        destination: app.navigationLabel ?? app.destination,
        navigation: app.navigation,
      ),
    ),
  );

  Widget _featuredDashboard(BuildContext context) => Material(
    color: DashboardPainter.background,
    shape: context.panelShape(15),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        InkWell(
          onTap: () => openDashboard(context, app, DashboardStyle.basic),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 11, 9, 5),
            child: _preview(DashboardStyle.basic),
          ),
        ),
        const Divider(color: Color(0xff383f45), indent: 14, endIndent: 14),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          title: const LText(
            '基础仪表',
            style: TextStyle(color: Color(0xfff3f5f4), fontSize: 21),
          ),
          subtitle: const LText(
            '双表盘 · 车速 · 简洁导航',
            style: TextStyle(color: appMuted),
          ),
          trailing: const Icon(
            Icons.arrow_outward_rounded,
            color: appAccent,
            size: 22,
          ),
          onTap: () => openDashboard(context, app, DashboardStyle.basic),
        ),
      ],
    ),
  );

  Widget _dashboardTile(
    BuildContext context,
    DashboardStyle style,
    String title,
    String detail,
  ) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    leading: SizedBox(
      width: 92,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: _preview(style),
      ),
    ),
    title: LText(title),
    subtitle: LText(detail),
    trailing: const Icon(Icons.chevron_right_rounded, size: 21),
    onTap: () => openDashboard(context, app, style),
  );
}

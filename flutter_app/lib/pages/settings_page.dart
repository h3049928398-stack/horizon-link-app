import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/vivo_push_tile.dart';

import '../widgets/ios_options.dart';
import '../widgets/theme_color_picker.dart';
import '../widgets/app_menu.dart';

import '../app_controller.dart';
import '../core/horizon_game.dart';
import '../widgets/race_dashboard_selector.dart';
import '../widgets/app_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/ios_glass_controls.dart';
import 'dashboard_screen.dart';
import '../widgets/connection_tutorial.dart';
import '../services/release_info.dart';
import '../services/problem_feedback.dart';
import '../widgets/version_check_tile.dart';
import 'release_about_page.dart';
import 'data_management_page.dart';
import 'problem_feedback_page.dart';
import 'announcements_page.dart';
import 'creators_page.dart';
import 'workshop_page.dart';
import 'support_page.dart';

class SettingsPage extends StatelessWidget {
  final AppController app;
  const SettingsPage({super.key, required this.app});

  Widget _appearanceTile(BuildContext context) {
    const options = [
      (AppAppearance.dark, '深色'),
      (AppAppearance.light, '浅色'),
      (AppAppearance.system, '跟随系统'),
    ];
    final current = app.settings.appearance;
    void select(AppAppearance value) {
      if (value != current) app.updateSettings((s) => s.appearance = value);
    }

    return ListTile(
      leading: const Icon(Icons.brightness_6_outlined),
      title: const LText('主题'),
      trailing: AppMenu<AppAppearance>(
        key: const ValueKey('appearance-selector'),
        name: context.tr('主题'),
        value: current,
        options: [for (final (id, label) in options) (id, context.tr(label))],
        onChanged: select,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.fromLTRB(
      appGutter,
      0,
      appGutter,
      30 + LiquidGlass.bottomClearanceOf(context),
    ),
    children: [
      WorkshopProfile(api: app.workshop, game: app.game, app: app),
      const SectionLabel('游戏连接'),
      AppGroup(
        children: [
          ListTile(
            leading: Icon(
              app.connected ? Icons.wifi_rounded : Icons.wifi_off_rounded,
            ),
            title: LText(app.connected ? '已连接' : '未连接'),
            subtitle: LText(
              app.status,
              style: TextStyle(fontSize: 11, color: context.appMuted),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showConnection(context, app),
          ),
        ],
      ),
      const SectionLabel('外观'),
      AppGroup(
        children: [
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: const LText('语言'),
            trailing: AppMenu<String>(
              key: const ValueKey('language-selector'),
              name: context.tr('语言'),
              value: app.settings.language,
              options: const [('zh', '中文'), ('en', 'English')],
              onChanged: (v) => app.updateSettings((s) => s.language = v),
            ),
          ),
          const Divider(indent: 52, endIndent: 16),
          _appearanceTile(context),
          const Divider(indent: 52, endIndent: 16),
          ListTile(
            key: const ValueKey('theme-color-selector'),
            leading: const Icon(Icons.palette_outlined),
            title: const LText('主题色'),
            subtitle: const LText('自由选择，自动适配深浅主题'),
            trailing: Icon(Icons.circle, color: context.appAccent),
            onTap: () => showThemeColorPicker(context, app),
          ),
        ],
      ),
      const SectionLabel('驾驶偏好'),
      AppGroup(
        children: [
          RaceDashboardSelector(app: app),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile.adaptive(
            key: const ValueKey('auto-race-recording'),
            title: const LText('进入比赛自动开始数据记录', style: TextStyle(fontSize: 14)),
            subtitle: LText(
              '下一场比赛生效，不影响当前录制；关闭后仍可手动录制',
              style: TextStyle(fontSize: 10, color: context.appMuted),
            ),
            value: app.settings.autoRecord,
            onChanged: (v) => app.updateSettings((s) => s.autoRecord = v),
          ).forPhone(context),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile.adaptive(
            title: const LText('名次提升特效', style: TextStyle(fontSize: 14)),
            value: app.settings.effects,
            onChanged: (v) => app.updateSettings((s) => s.effects = v),
          ).forPhone(context),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            title: const LText('车速单位', style: TextStyle(fontSize: 14)),
            trailing: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  label: LText('km/h', style: TextStyle(fontSize: 11)),
                ),
                ButtonSegment(
                  value: true,
                  label: LText('mph', style: TextStyle(fontSize: 11)),
                ),
              ],
              selected: {app.settings.mph},
              onSelectionChanged: (v) =>
                  app.updateSettings((s) => s.mph = v.first),
            ).forPhone(context, context.tr('车速单位'), trailing: true),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            title: const LText('仪表组件与换挡灯', style: TextStyle(fontSize: 14)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showDashSettings(context, app),
          ),
        ],
      ),
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
        const SectionLabel('通知'),
        AppGroup(
          children: [VivoPushTile(english: app.settings.language == 'en')],
        ),
      ],
      const SectionLabel('关于与帮助'),
      AppGroup(
        children: [
          ListTile(
            key: const ValueKey('announcements'),
            leading: const Icon(Icons.campaign_outlined),
            title: Text(
              app.settings.language == 'en' ? 'Announcements' : '公告栏',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => AnnouncementsPage(
                  service: app.announcements,
                  english: app.settings.language == 'en',
                ),
              ),
            ),
          ),
          const Divider(indent: 52, endIndent: 16),
          ListTile(
            key: const ValueKey('creators'),
            leading: const Icon(Icons.groups_outlined),
            title: Text(app.settings.language == 'en' ? 'Creators' : '创作者名单'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    CreatorsPage(english: app.settings.language == 'en'),
              ),
            ),
          ),
          const Divider(indent: 52, endIndent: 16),
          ListTile(
            key: const ValueKey('data-management'),
            leading: const Icon(Icons.save_alt),
            title: Text(
              app.settings.language == 'en' ? 'Backup & restore' : '数据备份与恢复',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => DataManagementPage(app: app),
              ),
            ),
          ),
          const Divider(indent: 52, endIndent: 16),
          ListTile(
            key: const ValueKey('about-privacy'),
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(
              app.settings.language == 'en' ? 'About & privacy' : '关于与隐私',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ReleaseAboutPage(app: app),
              ),
            ),
          ),
          if (feedbackPlatform case final platform? when supportEnabled)
            ListTile(
              key: const ValueKey('support-us'),
              leading: const Icon(Icons.favorite_border_rounded),
              title: Text(
                app.settings.language == 'en' ? 'Support us' : '支持我们',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SupportPage(
                    english: app.settings.language == 'en',
                    platform: platform,
                  ),
                ),
              ),
            ),
          if (feedbackPlatform case final platform?)
            ListTile(
              key: const ValueKey('problem-feedback'),
              leading: const Icon(Icons.feedback_outlined),
              title: Text(
                app.settings.language == 'en' ? 'Report a problem' : '问题反馈',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ProblemFeedbackPage(
                    english: app.settings.language == 'en',
                    platform: platform,
                  ),
                ),
              ),
            ),
          ListTile(
            key: const ValueKey('open-source-licenses'),
            leading: const Icon(Icons.description_outlined),
            title: const LText('开源许可', style: TextStyle(fontSize: 14)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final version = await ReleaseInfo.installedVersion();
              if (!context.mounted) return;
              showLicensePage(
                context: context,
                applicationName: 'Horizon Link',
                applicationVersion: version,
              );
            },
          ),
          const Divider(indent: 55),
          const VersionCheckTile(),
        ],
      ),
      Padding(
        padding: EdgeInsets.only(top: 25),
        child: LText(
          '驾驶数据优先保存在本机。暂停、回溯或断流不会直接判定为完赛。',
          style: TextStyle(fontSize: 10, color: context.appMuted, height: 1.8),
        ),
      ),
    ],
  );
}

void showConnection(BuildContext context, AppController app) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ConnectionSheet(app: app),
  );
}

class _ConnectionSheet extends StatefulWidget {
  final AppController app;
  const _ConnectionSheet({required this.app});

  @override
  State<_ConnectionSheet> createState() => _ConnectionSheetState();
}

class _ConnectionSheetState extends State<_ConnectionSheet> {
  AppController get app => widget.app;
  late final TextEditingController port;
  String? error;

  @override
  void initState() {
    super.initState();
    port = TextEditingController(text: '${app.settings.port}');
  }

  @override
  void dispose() {
    // The modal's pop Future completes before its exit animation finishes.
    // Keep the controller alive until the text field is actually unmounted.
    port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight:
                (MediaQuery.sizeOf(context).height * .86 -
                        MediaQuery.viewInsetsOf(context).bottom -
                        24)
                    .clamp(120, double.infinity),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final content = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const LText(
                    '连接游戏',
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LText(
                            '手机与游戏设备连接同一局域网。游戏中打开 Data Out，目标 IP 填手机的局域网地址，端口与下方一致。',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.appMuted,
                              height: 1.55,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (app.game == HorizonGame.fh6)
                            const ConnectionTutorial()
                          else
                            const LText('FH5：设置 → 抬头显示与游戏 → 数据输出'),
                          const SizedBox(height: 20),
                          TextField(
                            controller: port,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: context.tr('UDP 接收端口'),
                              helperText: context.tr('默认 8000，避开 5200–5300'),
                              errorText: error == null
                                  ? null
                                  : context.tr(error!),
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (kIsWeb)
                            LText(
                              '浏览器仅预览仪表，不能直接接收 UDP。安卓/iOS 安装版由 Dart 原生套接字接收。',
                              style: TextStyle(
                                fontSize: 11,
                                color: context.appAccentText,
                                height: 1.8,
                              ),
                            ),
                          if (app.addresses.isNotEmpty)
                            SelectableText(
                              context.tr('手机地址：') + app.addresses.join(' / '),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.appAccentText,
                              ),
                            ),
                          const SizedBox(height: 12),
                          AppGroup(
                            children: [
                              ListTile(
                                leading: Icon(
                                  app.connected
                                      ? Icons.wifi_rounded
                                      : Icons.wifi_off_rounded,
                                ),
                                title: LText(app.status),
                                subtitle: LText(
                                  '数据包 ${app.packets} · 无效 ${app.rejected}',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (LiquidGlass.enabledOf(context))
                    IosGlassControls(
                      labels: [context.tr('关闭'), context.tr('开始监听')],
                      onAction: (index) {
                        if (index == 0) {
                          Navigator.pop(context);
                        } else {
                          _startListening();
                        }
                      },
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            child: const LText('关闭'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: kIsWeb ? null : _startListening,
                            child: const LText('开始监听'),
                          ),
                        ),
                      ],
                    ),
                ],
              );
              final scaler = MediaQuery.textScalerOf(context);
              final compactHeight =
                  144 + scaler.scale(25) + 2 * scaler.scale(17);
              if (LiquidGlass.enabledOf(context) &&
                  constraints.maxHeight < compactHeight) {
                return SingleChildScrollView(child: content);
              }
              return content;
            },
          ),
        ),
      ),
    ),
  );

  Future<void> _startListening() async {
    final value = int.tryParse(port.text);
    if (value == null ||
        value < 1024 ||
        value > 65535 ||
        (value >= 5200 && value <= 5300)) {
      setState(() => error = '请输入有效端口并避开 5200–5300');
      return;
    }
    app.updateSettings((s) => s.port = value);
    await app.connect();
  }
}

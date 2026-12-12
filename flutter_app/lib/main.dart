import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_controller.dart';
import 'core/horizon_game.dart';
import 'privacy_bootstrap.dart';
import 'services/privacy_consent.dart';
import 'services/bundled_licenses.dart';
import 'services/vivo_push.dart';
import 'widgets/announcement_dialog.dart';
import 'widgets/app_theme.dart';
import 'widgets/ios_glass_controls.dart';
import 'widgets/ios_options.dart';
import 'widgets/liquid_glass.dart';
import 'pages/dashboard_library.dart';
import 'pages/map_page.dart';
import 'pages/guides_page.dart';
import 'pages/settings_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(PrivacyBootstrap(consent: PrivacyConsent()));
}

class HorizonApp extends StatefulWidget {
  final AppController controller;
  const HorizonApp({super.key, required this.controller});
  @override
  State<HorizonApp> createState() => _HorizonAppState();
}

class _HorizonAppState extends State<HorizonApp> {
  (int?, TargetPlatform)? _themeKey;
  late ThemeData _lightTheme, _darkTheme;
  AppController get controller => widget.controller;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      controller.language,
      controller.appearance,
      controller.themeColor,
    ]),
    builder: (context, _) {
      final key = (controller.themeColor.value, defaultTargetPlatform);
      if (_themeKey != key) {
        _lightTheme = buildTheme(
          brightness: Brightness.light,
          themeColor: key.$1,
        );
        _darkTheme = buildTheme(themeColor: key.$1);
        _themeKey = key;
      }
      return MaterialApp(
        title: 'Horizon Link',
        locale: Locale(controller.language.value),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: [
          AppCopy.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        debugShowCheckedModeBanner: false,
        theme: _lightTheme,
        darkTheme: _darkTheme,
        themeMode: switch (controller.appearance.value) {
          AppAppearance.dark => ThemeMode.dark,
          AppAppearance.light => ThemeMode.light,
          AppAppearance.system => ThemeMode.system,
        },
        builder: (context, child) => LiquidGlass(child: child!),
        home: AppShell(app: controller),
      );
    },
  );
}

class AppShell extends StatefulWidget {
  final AppController app;
  const AppShell({super.key, required this.app});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  void _notificationOpened() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => tab = 0);
  }

  int _focusSerial = 0;
  int tab = 0;
  late List<Widget?> _pages;
  Object? _mapViewState;
  Object? _settingsViewState, _guidesViewState;
  bool _backgrounded = false,
      _announcementVisible = false,
      _announcementScheduled = false;
  int _presentedOpening = 0;

  void _checkAnnouncement() {
    if (!mounted || _announcementScheduled) return;
    _announcementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _announcementScheduled = false;
      if (!mounted ||
          _announcementVisible ||
          !widget.app.ready ||
          !(ModalRoute.of(context)?.isCurrent ?? false) ||
          (WidgetsBinding.instance.lifecycleState != null &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed)) {
        return;
      }
      final service = widget.app.announcements;
      if (service.checking || service.opening <= _presentedOpening) return;
      final content = service.unread;
      if (content == null) return;
      _presentedOpening = service.opening;
      _announcementVisible = true;
      try {
        await showAnnouncement(
          context,
          service,
          content,
          english: widget.app.settings.language == 'en',
        );
      } finally {
        _announcementVisible = false;
        if (service.content?.identity == content.identity) {
          _presentedOpening = service.opening;
        }
        _checkAnnouncement();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _updatedPage(int index) {
    if (index == 1 && _pages[index]?.key != ValueKey(widget.app.game)) {
      _pages[index] = null;
    }
    if (index != tab) return _pages[index] ?? const SizedBox.shrink();
    if (index == 1) {
      final state = MapPage.viewState(widget.app);
      if (state == _mapViewState && _pages[index] != null) {
        return _pages[index]!;
      }
      _mapViewState = state;
    } else if (index == 2) {
      final state = (
        widget.app.game,
        widget.app.settings.language,
        widget.app.guideUrl,
        widget.app.weekly.content,
        widget.app.weekly.displayed,
        widget.app.weekly.current,
        widget.app.weekly.status,
        widget.app.weekly.lastChecked,
      );
      if (state == _guidesViewState && _pages[index] != null) {
        return _pages[index]!;
      }
      _guidesViewState = state;
    } else if (index == 3) {
      final s = widget.app.settings;
      final state = (
        s,
        s.language,
        s.appearance,
        s.autoRecord,
        s.raceDashboard,
        s.effects,
        s.miniNav,
        s.expandedNav,
        s.tires,
        s.inputs,
        s.mph,
        s.port,
        widget.app.connected,
        widget.app.status,
      );
      if (state == _settingsViewState && _pages[index] != null) {
        return _pages[index]!;
      }
      _settingsViewState = state;
    }
    return _pages[index] = _page(index);
  }

  Widget _page(int index) => switch (index) {
    0 => DashboardLibrary(app: widget.app),
    1 => MapPage(key: ValueKey(widget.app.game), app: widget.app),
    2 => GuidesPage(app: widget.app),
    _ => SettingsPage(app: widget.app),
  };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VivoPush.instance.notificationOpened.addListener(_notificationOpened);
    _pages = List.filled(4, null);
    widget.app.addListener(_checkAnnouncement);
    widget.app.announcements.addListener(_checkAnnouncement);
    unawaited(widget.app.announcements.open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VivoPush.instance.notificationOpened.removeListener(_notificationOpened);
    widget.app.removeListener(_checkAnnouncement);
    widget.app.announcements.removeListener(_checkAnnouncement);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgrounded = true;
    }
    if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(widget.app.announcements.open());
    }
    widget.app.setLimiterForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      widget.app.weekly.onForeground();
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(
        widget.app.flushSaved().catchError((Object _) {
          widget.app.notifyMessage('本地保存失败，请先导出重要记录');
        }),
      );
    }
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app != widget.app) {
      oldWidget.app.removeListener(_checkAnnouncement);
      oldWidget.app.announcements.removeListener(_checkAnnouncement);
      widget.app.addListener(_checkAnnouncement);
      widget.app.announcements.addListener(_checkAnnouncement);
      _presentedOpening = 0;
      unawaited(widget.app.announcements.open());
      _focusSerial = 0;
      _pages = List.filled(4, null);
      _mapViewState = null;
      _settingsViewState = _guidesViewState = null;
    }
  }

  Widget _connectionButton(BuildContext context, bool glass) {
    final button = TextButton(
      onPressed: () => showConnection(context, widget.app),
      style: TextButton.styleFrom(
        foregroundColor: widget.app.connected
            ? context.appAccentText
            : glass
            ? Theme.of(context).colorScheme.onSurface
            : context.appMuted,
        minimumSize: glass ? const Size(44, 44) : null,
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.circle, size: 8),
          const SizedBox(width: 4),
          Flexible(
            child: LText(
              widget.app.connected ? '已连接' : '未连接',
              style: const TextStyle(fontSize: 10),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    if (!glass) return button;
    return Center(
      widthFactor: 1,
      child: LiquidGlassSurface(capsule: true, child: button),
    );
  }

  void _selectTab(int value) {
    setState(() => tab = value);
    if (value == 1 || value == 2) {
      unawaited(widget.app.weekly.refresh());
    }
  }

  Widget _gameToolbar(BuildContext context, bool glass) {
    final app = widget.app;
    return Row(
      children: [
        Expanded(
          child: LText(
            ['仪表盘', '地图', '攻略'][tab],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SegmentedButton<HorizonGame>(
          key: const ValueKey('horizon-game-selector'),
          segments: [
            for (final game in HorizonGame.values)
              ButtonSegment(value: game, label: Text(game.label)),
          ],
          selected: {app.game},
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onSelectionChanged: app.canSelectGame
              ? (selection) => app.selectGame(selection.single)
              : null,
        ).forPhone(context, context.tr('选择游戏')),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: _connectionButton(context, glass),
          ),
        ),
      ],
    );
  }

  Widget? _navigationBar(BuildContext context, bool floating) {
    final labels = ['仪表盘', '地图', '攻略', '设置'].map(context.tr).toList();
    if (floating) {
      if (MediaQuery.viewInsetsOf(context).bottom > 0) return null;
      return IosGlassControls(
        key: const ValueKey('glass-navigation'),
        selectedIndex: tab,
        labels: labels,
        onAction: _selectTab,
      );
    }
    return NavigationBar(
      height: 74,
      selectedIndex: tab,
      onDestinationSelected: _selectTab,
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.speed_outlined),
          selectedIcon: const Icon(Icons.speed_rounded),
          label: labels[0],
        ),
        NavigationDestination(
          icon: const Icon(Icons.map_outlined),
          selectedIcon: const Icon(Icons.map_rounded),
          label: labels[1],
        ),
        NavigationDestination(
          icon: const Icon(Icons.menu_book_outlined),
          selectedIcon: const Icon(Icons.menu_book_rounded),
          label: labels[2],
        ),
        NavigationDestination(
          icon: const Icon(Icons.settings_outlined),
          selectedIcon: const Icon(Icons.settings_rounded),
          label: labels[3],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: AnimatedBuilder(
          // Covered routes keep their state without rebuilding the library
          // behind the driving screen on every telemetry packet.
          animation: TickerMode.valuesOf(context).enabled
              ? widget.app
              : const AlwaysStoppedAnimation(0),
          builder: (context, _) {
            _checkAnnouncement();
            final glass = LiquidGlass.enabledOf(context);
            final focus = widget.app.mapFocus;
            if (focus != null && focus.serial != _focusSerial) {
              _focusSerial = focus.serial;
              tab = 1;
            }
            return Scaffold(
              extendBody: glass,
              appBar: AppBar(
                title: tab == 3
                    ? const LText('设置')
                    : _gameToolbar(context, glass),
              ),
              body: Column(
                children: [
                  if (widget.app.storageReadFailed)
                    MaterialBanner(
                      content: Text(
                        widget.app.settings.language == 'en'
                            ? 'Saved data could not be read. Automatic saving is paused to protect the original. Open Settings → Backup & restore.'
                            : '旧存档读取失败，已暂停自动保存以保护原文件。请前往设置 → 数据备份与恢复。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => setState(() => tab = 3),
                          child: Text(
                            widget.app.settings.language == 'en'
                                ? 'Settings'
                                : '设置',
                          ),
                        ),
                      ],
                    ),
                  Expanded(
                    child: IndexedStack(
                      index: tab,
                      // Preserve every page's state while only updating the visible
                      // page on the 10 Hz telemetry notifications.
                      children: List.generate(
                        4,
                        (index) => TickerMode(
                          enabled: index == tab,
                          child: _updatedPage(index),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: _navigationBar(context, glass),
            );
          },
        ),
      ),
    ),
  );
}

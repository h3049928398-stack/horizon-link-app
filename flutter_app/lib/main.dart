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
import 'widgets/vehicle_change_overlay.dart';
import 'widgets/app_theme.dart';
import 'widgets/ios_glass_controls.dart';
import 'widgets/ios_options.dart';
import 'widgets/liquid_glass.dart';
import 'pages/dashboard_library.dart';
import 'pages/data_page.dart';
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

enum _HomeTab {
  dashboard('仪表盘', Icons.speed_outlined, Icons.speed_rounded),
  map('地图', Icons.map_outlined, Icons.map_rounded),
  data('数据', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  guides('攻略', Icons.menu_book_outlined, Icons.menu_book_rounded),
  settings('设置', Icons.settings_outlined, Icons.settings_rounded);

  const _HomeTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  void _notificationOpened() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => tab = _HomeTab.dashboard);
  }

  int _focusSerial = 0;
  _HomeTab tab = _HomeTab.dashboard;
  late List<Widget?> _pages;
  Object? _mapViewState;
  Object? _settingsViewState, _guidesViewState, _dataViewState;
  bool _foreground = true;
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

  Widget _updatedPage(_HomeTab page) {
    final index = page.index;
    if (page == _HomeTab.map &&
        _pages[index]?.key != ValueKey(widget.app.game)) {
      _pages[index] = null;
    }
    if (page == _HomeTab.data && (_pages[index] != null || tab == page)) {
      final active = tab == page;
      final app = widget.app;
      final state = active
          ? (app.game, app.settings.drivingGrid, app.drivingStatsRevision)
          : null;
      if (_pages[index] != null && state == _dataViewState) {
        return _pages[index]!;
      }
      _dataViewState = state;
      return _pages[index] = DataPage(app: app, active: active);
    }
    if (page != tab) return _pages[index] ?? const SizedBox.shrink();
    if (page == _HomeTab.map) {
      final state = MapPage.viewState(widget.app);
      if (state == _mapViewState && _pages[index] != null) {
        return _pages[index]!;
      }
      _mapViewState = state;
    } else if (page == _HomeTab.guides) {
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
    } else if (page == _HomeTab.settings) {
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
    return _pages[index] = switch (page) {
      _HomeTab.dashboard => DashboardLibrary(app: widget.app),
      _HomeTab.map => MapPage(key: ValueKey(widget.app.game), app: widget.app),
      _HomeTab.data => DataPage(app: widget.app, active: true),
      _HomeTab.guides => GuidesPage(app: widget.app),
      _HomeTab.settings => SettingsPage(app: widget.app),
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VivoPush.instance.notificationOpened.addListener(_notificationOpened);
    _pages = List.filled(_HomeTab.values.length, null);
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
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground != foreground) {
      setState(() => _foreground = foreground);
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgrounded = true;
    }
    if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(widget.app.announcements.open());
    }
    widget.app.setLimiterForeground(foreground);
    if (foreground) {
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
      _pages = List.filled(_HomeTab.values.length, null);
      _mapViewState = null;
      _settingsViewState = _guidesViewState = _dataViewState = null;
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
    if (value < 0 || value >= _HomeTab.values.length) return;
    final selected = _HomeTab.values[value];
    setState(() => tab = selected);
    if (selected == _HomeTab.map || selected == _HomeTab.guides) {
      unawaited(widget.app.weekly.refresh());
    }
  }

  Widget _gameToolbar(BuildContext context, bool glass) {
    final app = widget.app;
    return Row(
      children: [
        Expanded(
          child: LText(tab.label, maxLines: 1, overflow: TextOverflow.ellipsis),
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
    if (floating) {
      if (MediaQuery.viewInsetsOf(context).bottom > 0) return null;
      return IosGlassControls(
        key: const ValueKey('glass-navigation'),
        selectedIndex: tab.index,
        labels: [for (final page in _HomeTab.values) context.tr(page.label)],
        onAction: _selectTab,
      );
    }
    return NavigationBar(
      height: 74,
      selectedIndex: tab.index,
      onDestinationSelected: _selectTab,
      destinations: [
        for (final page in _HomeTab.values)
          NavigationDestination(
            icon: Icon(page.icon),
            selectedIcon: Icon(page.selectedIcon),
            label: context.tr(page.label),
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
              tab = _HomeTab.map;
            }
            return VehicleChangeOverlay(
              app: widget.app,
              active: tab == _HomeTab.dashboard && _foreground,
              child: Scaffold(
                extendBody: glass,
                appBar: AppBar(
                  title: tab == _HomeTab.settings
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
                            onPressed: () =>
                                setState(() => tab = _HomeTab.settings),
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
                        index: tab.index,
                        // Preserve every page's state while only updating the visible
                        // page on the 10 Hz telemetry notifications.
                        children: [
                          for (final page in _HomeTab.values)
                            TickerMode(
                              key: ValueKey(page),
                              enabled:
                                  page == tab &&
                                  (page != _HomeTab.data || _foreground),
                              child: _updatedPage(page),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                bottomNavigationBar: _navigationBar(context, glass),
              ),
            );
          },
        ),
      ),
    ),
  );
}

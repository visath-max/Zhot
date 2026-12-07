import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/theme/zhot_theme.dart';
import 'package:zhot/features/detail/screenshot_detail_screen.dart';
import 'package:zhot/features/home/home_screen.dart';
import 'package:zhot/features/lock/app_lock_screen.dart';
import 'package:zhot/features/onboarding/permission_screen.dart';
import 'package:zhot/features/search/search_screen.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/services/notification_service.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/update_dialog_sheet.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LucideIcons.forceCompileTimeTreeShaking();
  runApp(const ZhotApp());
}

class ZhotApp extends StatefulWidget {
  const ZhotApp({super.key});

  @override
  State<ZhotApp> createState() => _ZhotAppState();
}

class _ZhotAppState extends State<ZhotApp> with WidgetsBindingObserver {
  static const MethodChannel _widgetChannel =
      MethodChannel('com.zhot.app/widget');

  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final ZhotController _controller;

  String? _pendingNotificationPayload;
  bool _pendingQuickSearch = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ZhotController();
    _widgetChannel.setMethodCallHandler(_handleWidgetMethodCall);
    _bootApp();
  }

  Future<void> _handleWidgetMethodCall(MethodCall call) async {
    if (call.method == 'openQuickSearch') {
      _pendingQuickSearch = true;
      _flushPendingDeepLinks();
    }
  }

  Future<void> _bootApp() async {
    await NotificationService.instance.initialize(
      onNotificationTap: _onNotificationTapped,
    );
    await _controller.initialize();

    final launchPayload =
        NotificationService.instance.consumePendingLaunchPayload();
    if (launchPayload != null) {
      _pendingNotificationPayload = launchPayload;
    }

    try {
      final fromWidget = await _widgetChannel
          .invokeMethod<bool>('consumePendingQuickSearch');
      if (fromWidget == true) {
        _pendingQuickSearch = true;
      }
    } catch (_) {}

    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _flushPendingDeepLinks();
      });
    }
  }

  void _onNotificationTapped(String payload) {
    _pendingNotificationPayload = payload;
    _flushPendingDeepLinks();
  }

  Future<void> _flushPendingDeepLinks() async {
    if (!mounted ||
        _controller.isBooting ||
        !_controller.hasPermission ||
        _controller.isAppLocked) {
      return;
    }

    final nav = _navigatorKey.currentState;
    if (nav == null) return;

    if (_pendingQuickSearch) {
      _pendingQuickSearch = false;
      nav.push(
        MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
      );
      return;
    }

    final payload = _pendingNotificationPayload;
    if (payload == null) return;
    _pendingNotificationPayload = null;

    if (payload.startsWith('reminder:')) {
      final assetId = payload.substring('reminder:'.length).trim();
      if (assetId.isNotEmpty) {
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => ScreenshotDetailScreen(assetId: assetId),
          ),
        );
      }
      return;
    }

    if (payload == 'update') {
      const updateService = AppUpdateService();
      final result = await updateService.checkForUpdate(
        currentBuildNumber: _controller.appBuildNumber,
        currentVersion: _controller.appVersion,
      );
      final liveCtx = _navigatorKey.currentContext;
      if (liveCtx != null &&
          liveCtx.mounted &&
          result.status == UpdateCheckStatus.updateAvailable &&
          result.release != null) {
        await showUpdateDialogSheet(
          context: liveCtx,
          release: result.release!,
          updateService: updateService,
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.onAppResumed().then((_) => _flushPendingDeepLinks());
    } else if (state == AppLifecycleState.paused) {
      _controller.onAppPaused();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ZhotController>.value(
      value: _controller,
      child: Consumer<ZhotController>(
        builder: (context, controller, _) {
          Widget currentView;
          if (controller.isBooting) {
            currentView = const _BootSplashView(key: ValueKey('splash'));
          } else if (controller.isAppLocked) {
            currentView = AppLockScreen(
              key: const ValueKey('lock'),
              mode: AppLockScreenMode.unlock,
              onUnlocked: () {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _flushPendingDeepLinks();
                });
              },
            );
          } else if (controller.hasPermission) {
            currentView = const HomeScreen(key: ValueKey('home'));
          } else {
            currentView = const PermissionScreen(key: ValueKey('permission'));
          }

          return MaterialApp(
            navigatorKey: _navigatorKey,
            title: 'Zhot',
            debugShowCheckedModeBanner: false,
            theme: ZhotTheme.light(),
            darkTheme: ZhotTheme.dark(),
            themeMode: controller.themeMode,
            home: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: currentView,
            ),
          );
        },
      ),
    );
  }
}

/// Single seamless WhatsApp-style launch screen (solid #0D0E10 native handoff
/// -> centered Zhot mark + bottom 'from ThePhylax' signature, zero double jump).
class _BootSplashView extends StatelessWidget {
  const _BootSplashView({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: palette.obsidian,
        body: SafeArea(
          child: Column(
            children: [
              const Spacer(),
              const Center(
                child: ZhotBrandMark(size: 88, borderRadius: 22),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'from',
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.textOnObsidian.withValues(alpha: 0.55),
                        fontSize: 12,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'ThePhylax',
                      style: textTheme.titleMedium?.copyWith(
                        color: palette.textOnObsidian,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

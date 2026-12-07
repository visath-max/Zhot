import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/theme/zhot_theme.dart';
import 'package:zhot/features/home/home_screen.dart';
import 'package:zhot/features/onboarding/permission_screen.dart';
import 'package:zhot/state/zhot_controller.dart';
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
  late final ZhotController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ZhotController()..initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.recheckPermissionAfterResume();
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
          return MaterialApp(
            title: 'Zhot',
            debugShowCheckedModeBanner: false,
            theme: ZhotTheme.light(),
            darkTheme: ZhotTheme.dark(),
            themeMode: controller.themeMode,
            home: controller.isBooting
                ? const _BootSplashView()
                : controller.hasPermission
                    ? const HomeScreen()
                    : const PermissionScreen(),
          );
        },
      ),
    );
  }
}

class _BootSplashView extends StatelessWidget {
  const _BootSplashView();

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

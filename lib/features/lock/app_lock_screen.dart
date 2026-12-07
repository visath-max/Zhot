import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

enum AppLockScreenMode {
  unlock,
  setupPin,
  changePin,
}

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({
    super.key,
    required this.mode,
    this.onUnlocked,
  });

  final AppLockScreenMode mode;
  final VoidCallback? onUnlocked;

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  String _entered = '';
  String? _firstPin; // used during setupPin / changePin confirmation step
  String? _errorText;
  bool _verifying = false;

  @override
  void initState() {
    super.initState();
    if (widget.mode == AppLockScreenMode.unlock) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctrl = context.read<ZhotController>();
        if (ctrl.appLockBiometricEnabled) {
          _tryBiometric();
        }
      });
    }
  }

  Future<void> _tryBiometric() async {
    if (_verifying || !mounted) return;
    setState(() {
      _verifying = true;
      _errorText = null;
    });
    final ok = await context.read<ZhotController>().unlockWithBiometric();
    if (!mounted) return;
    setState(() => _verifying = false);
    if (ok) {
      widget.onUnlocked?.call();
    }
  }

  Future<void> _onDigitTap(String digit) async {
    if (_verifying || _entered.length >= 4) return;
    HapticFeedback.selectionClick();
    setState(() {
      _entered += digit;
      _errorText = null;
    });

    if (_entered.length == 4) {
      await _handleCompletePin(_entered);
    }
  }

  void _onBackspace() {
    if (_verifying || _entered.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
      _errorText = null;
    });
  }

  Future<void> _handleCompletePin(String pin) async {
    final controller = context.read<ZhotController>();

    if (widget.mode == AppLockScreenMode.unlock) {
      setState(() => _verifying = true);
      final ok = await controller.unlockWithPin(pin);
      if (!mounted) return;
      setState(() => _verifying = false);
      if (ok) {
        widget.onUnlocked?.call();
      } else {
        HapticFeedback.heavyImpact();
        setState(() {
          _entered = '';
          _errorText = 'Incorrect PIN. Please try again.';
        });
      }
      return;
    }

    // Setup or Change PIN flow (2 steps: enter -> confirm)
    if (_firstPin == null) {
      setState(() {
        _firstPin = pin;
        _entered = '';
        _errorText = null;
      });
      return;
    }

    if (_firstPin != pin) {
      HapticFeedback.heavyImpact();
      setState(() {
        _firstPin = null;
        _entered = '';
        _errorText = 'PINs did not match. Start again.';
      });
      return;
    }

    setState(() => _verifying = true);
    if (widget.mode == AppLockScreenMode.setupPin) {
      await controller.enableAppLockWithPin(pin);
    } else {
      await controller.changeAppLockPin(pin);
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  String get _title {
    switch (widget.mode) {
      case AppLockScreenMode.unlock:
        return 'Unlock Zhot';
      case AppLockScreenMode.setupPin:
        return _firstPin == null ? 'Create 4-Digit PIN' : 'Confirm Your PIN';
      case AppLockScreenMode.changePin:
        return _firstPin == null ? 'Enter New PIN' : 'Confirm New PIN';
    }
  }

  String get _subtitle {
    switch (widget.mode) {
      case AppLockScreenMode.unlock:
        return 'Enter your PIN or use Fingerprint to continue.';
      case AppLockScreenMode.setupPin:
        return _firstPin == null
            ? 'Protect your screenshots every time Zhot opens.'
            : 'Re-enter the same 4-digit PIN to confirm.';
      case AppLockScreenMode.changePin:
        return _firstPin == null
            ? 'Choose a new 4-digit PIN for Zhot App Lock.'
            : 'Re-enter your new PIN to save.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final showBiometric = widget.mode == AppLockScreenMode.unlock &&
        context.select<ZhotController, bool>((c) => c.appLockBiometricEnabled);
    final canPop = widget.mode != AppLockScreenMode.unlock;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: palette.obsidian,
        appBar: canPop
            ? AppBar(
                backgroundColor: palette.obsidian,
                foregroundColor: palette.textOnObsidian,
                leading: IconButton(
                  icon: const Icon(LucideIcons.arrowLeft, size: 20),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              )
            : null,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const ZhotBrandMark(size: 56, borderRadius: 15),
                    const SizedBox(height: 20),
                    Text(
                      _title,
                      style: textTheme.titleLarge?.copyWith(
                        color: palette.textOnObsidian,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _subtitle,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.textOnObsidian.withValues(alpha: 0.65),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // 4-Dot PIN Indicator
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(4, (index) {
                        final filled = index < _entered.length;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filled
                                ? palette.headerCard
                                : Colors.transparent,
                            border: Border.all(
                              color: filled
                                  ? palette.headerCard
                                  : palette.textOnObsidian
                                      .withValues(alpha: 0.35),
                              width: 1.6,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 14),

                    SizedBox(
                      height: 20,
                      child: _errorText != null
                          ? Text(
                              _errorText!,
                              style: textTheme.bodySmall?.copyWith(
                                color: palette.accentDanger,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 20),

                    // Clean Soft UI Numpad
                    for (final row in const [
                      ['1', '2', '3'],
                      ['4', '5', '6'],
                      ['7', '8', '9'],
                    ]) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: row
                            .map(
                              (d) => _PinKeyButton(
                                label: d,
                                onTap: () => _onDigitTap(d),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        if (showBiometric)
                          _PinIconButton(
                            icon: LucideIcons.fingerprintPattern,
                            tooltip: 'Unlock with Fingerprint',
                            onTap: _tryBiometric,
                          )
                        else
                          const SizedBox(width: 72, height: 72),
                        _PinKeyButton(
                          label: '0',
                          onTap: () => _onDigitTap('0'),
                        ),
                        _PinIconButton(
                          icon: LucideIcons.delete,
                          tooltip: 'Backspace',
                          onTap: _onBackspace,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinKeyButton extends StatelessWidget {
  const _PinKeyButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.obsidianControl.withValues(alpha: 0.65),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 72,
          height: 72,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: palette.textOnObsidian,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinIconButton extends StatelessWidget {
  const _PinIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 72,
            height: 72,
            child: Center(
              child: Icon(
                icon,
                size: 24,
                color: palette.textOnObsidian.withValues(alpha: 0.85),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

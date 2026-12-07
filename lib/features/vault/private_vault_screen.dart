import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';
import 'package:zhot/features/detail/screenshot_detail_screen.dart';
import 'package:zhot/state/zhot_controller.dart';
import 'package:zhot/widgets/screenshot_thumbnail.dart';
import 'package:zhot/widgets/zhot_shared_widgets.dart';

class PrivateVaultScreen extends StatefulWidget {
  const PrivateVaultScreen({super.key});

  @override
  State<PrivateVaultScreen> createState() => _PrivateVaultScreenState();
}

class _PrivateVaultScreenState extends State<PrivateVaultScreen> {
  bool _unlocked = false;
  bool _isAuthenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _authenticate();
    });
  }

  Future<void> _authenticate() async {
    if (_isAuthenticating) return;
    setState(() => _isAuthenticating = true);
    final ok = await context.read<ZhotController>().authenticatePrivateVault();
    if (!mounted) return;
    setState(() {
      _isAuthenticating = false;
      _unlocked = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final controller = context.watch<ZhotController>();
    final lockedItems = _unlocked ? controller.listLockedScreenshots() : const [];

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Private Vault'),
      ),
      body: SafeArea(
        top: false,
        child: ZhotResponsiveBody(
          builder: (context, width, pad) {
            if (!_unlocked) {
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: ZhotEmptyState(
                  icon: LucideIcons.shieldCheck,
                  title: 'Private Vault is Locked',
                  subtitle:
                      'Authenticate with Fingerprint, Face Unlock, or device PIN to view hidden bank slips, IDs, and passwords.',
                  action: ElevatedButton.icon(
                    onPressed: _isAuthenticating ? null : _authenticate,
                    icon: const Icon(LucideIcons.fingerprintPattern, size: 18),
                    label: Text(
                      _isAuthenticating ? 'Verifying...' : 'Unlock Vault',
                    ),
                  ),
                ),
              );
            }

            if (lockedItems.isEmpty) {
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: const ZhotEmptyState(
                  icon: LucideIcons.lock,
                  title: 'No locked screenshots yet',
                  subtitle:
                      'Open any sensitive screenshot (bank slip, ID card, Wi-Fi password) and tap the Lock icon to hide it here.',
                ),
              );
            }

            final gridCols = ZhotResponsive.screenshotGridColumns(width);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 6, pad, 14),
                  child: ZhotSectionHeader(
                    title: 'Locked Items',
                    trailing:
                        '${lockedItems.length} ${lockedItems.length == 1 ? 'item' : 'items'}',
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: gridCols,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.72,
                    ),
                    itemCount: lockedItems.length,
                    itemBuilder: (context, index) {
                      final record = lockedItems[index];
                      return Material(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ScreenshotDetailScreen(
                                  assetId: record.assetId,
                                ),
                              ),
                            );
                          },
                          child: Hero(
                            tag: 'shot_${record.assetId}',
                            child: ScreenshotThumbnail(
                              assetId: record.assetId,
                              thumbSize: 260,
                              borderRadius: 18,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

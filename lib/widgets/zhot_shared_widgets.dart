import 'package:flutter/material.dart';
import 'package:zhot/core/theme/zhot_colors.dart';
import 'package:zhot/core/utils/responsive.dart';

/// Shared Zhot brand mark widget used consistently across splash,
/// onboarding/permission, and dashboard header surfaces.
class ZhotBrandMark extends StatelessWidget {
  const ZhotBrandMark({
    super.key,
    this.size = 40,
    this.borderRadius = 12,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        'assets/branding/zhot_logo.jpg',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

/// Shared subtle handle bar for Soft UI Evolution bottom sheets and drawers.
class ZhotSheetHandle extends StatelessWidget {
  const ZhotSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(
          color: context.palette.border,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

/// Shared responsive container that centers content with adaptive max-width
/// and horizontal padding across compact phones, large phones, and tablets.
class ZhotResponsiveBody extends StatelessWidget {
  const ZhotResponsiveBody({
    super.key,
    required this.builder,
  });

  final Widget Function(
    BuildContext context,
    double width,
    double horizontalPadding,
  ) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final pad = ZhotResponsive.horizontalPadding(width);
        final maxWidth = ZhotResponsive.maxContentWidth(width);
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: builder(context, width, pad),
          ),
        );
      },
    );
  }
}

/// Shared matte Soft UI surface card (zero glow, zero neon, crisp rounded corners).
class ZhotSoftCard extends StatelessWidget {
  const ZhotSoftCard({
    super.key,
    required this.child,
    this.color,
    this.borderRadius = 22,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.border,
  });

  final Widget child;
  final Color? color;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Border? border;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(borderRadius);

    return Material(
      color: color ?? palette.card,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: padding,
          decoration: border != null
              ? BoxDecoration(borderRadius: radius, border: border)
              : null,
          child: child,
        ),
      ),
    );
  }
}

/// Shared circular icon button used in top headers.
class ZhotCircleIconButton extends StatelessWidget {
  const ZhotCircleIconButton({
    super.key,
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
        color: palette.iconButtonFill,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, size: 19, color: palette.textPrimary),
          ),
        ),
      ),
    );
  }
}

/// Shared calm empty-state layout using Lucide icons (zero emojis).
class ZhotEmptyState extends StatelessWidget {
  const ZhotEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.iconBackground,
    this.iconColor,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color? iconBackground;
  final Color? iconColor;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: iconBackground ?? palette.card,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(
            icon,
            size: 26,
            color: iconColor ?? palette.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        if (action != null) ...[
          const SizedBox(height: 18),
          action!,
        ],
      ],
    );
  }
}

/// Shared section header with title on the left and tabular counter/metadata on the right.
class ZhotSectionHeader extends StatelessWidget {
  const ZhotSectionHeader({
    super.key,
    required this.title,
    required this.trailing,
  });

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            title,
            style: textTheme.titleMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          trailing,
          style: textTheme.bodySmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

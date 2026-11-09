import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

EdgeInsets appPagePadding(
  BuildContext context, {
  double top = 24,
  double bottom = 32,
  double minHorizontal = 20,
  double maxContentWidth = 760,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final horizontal = width > maxContentWidth + minHorizontal * 2
      ? (width - maxContentWidth) / 2
      : minHorizontal;
  return EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
}

class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    this.accent = AppColors.plateBlue,
    this.compact = false,
  }) : assert(
         title != null || subtitle != null,
         'AppPageHeader needs a title or a subtitle',
       );

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Color accent;

  /// Shrinks the rail and title for pages that must fit a single screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headline = title;
    final railHeight = compact ? 32.0 : (headline == null ? 40.0 : 56.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 5,
          height: railHeight,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (headline != null)
                Text(
                  headline,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontSize: compact ? 24 : 34,
                  ),
                ),
              if (subtitle != null) ...[
                if (headline != null) const SizedBox(height: 5),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

class PlateDot extends StatelessWidget {
  const PlateDot({super.key, required this.color, this.size = 12});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Center(
        child: Container(
          width: size * 0.32,
          height: size * 0.32,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class LoadPill extends StatelessWidget {
  const LoadPill({
    super.key,
    required this.label,
    this.color = AppColors.plateBlue,
    this.foreground,
  });

  final String label;
  final Color color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final textColor = foreground ?? color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PlateDot(color: color, size: 9),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class LoadTrack extends StatelessWidget {
  const LoadTrack({
    super.key,
    required this.value,
    this.color = AppColors.plateBlue,
    this.trackColor,
    this.segments = 8,
    this.height = 8,
  });

  final double value;
  final Color color;
  final Color? trackColor;
  final int segments;
  final double height;

  @override
  Widget build(BuildContext context) {
    final progress = value.clamp(0.0, 1.0);
    return Semantics(
      label: '训练进度',
      value: '${(progress * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: AppMotion.respectingReducedMotion(
          context,
          AppMotion.deliberate,
        ),
        curve: Curves.easeOutCubic,
        builder: (context, animatedValue, child) {
          final filled = (animatedValue * segments).ceil();
          return Row(
            children: [
              for (var index = 0; index < segments; index++) ...[
                if (index > 0) const SizedBox(width: 3),
                Expanded(
                  child: AnimatedContainer(
                    duration: AppMotion.respectingReducedMotion(
                      context,
                      AppMotion.quick,
                    ),
                    height: height,
                    decoration: BoxDecoration(
                      color: index < filled
                          ? color
                          : trackColor ??
                                Theme.of(context).colorScheme.outlineVariant
                                    .withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Continuous progress bar with the percentage label, used where a plan needs
/// a precise reading instead of the segmented session track.
class PlanProgressBar extends StatelessWidget {
  const PlanProgressBar({
    super.key,
    required this.completed,
    required this.total,
    this.color = AppColors.plateBlue,
    this.trackColor,
    this.labelColor,
  });

  final int completed;
  final int total;
  final Color color;
  final Color? trackColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final value = total <= 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
    final percent = (value * 100).round();
    return Semantics(
      label: '计划完成进度',
      value: '$percent%',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              key: const ValueKey('plan-progress-bar'),
              height: 10,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color:
                          trackColor ??
                          Theme.of(context).colorScheme.outlineVariant
                              .withValues(alpha: 0.8),
                    ),
                  ),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: AppMotion.respectingReducedMotion(
                        context,
                        AppMotion.deliberate,
                      ),
                      curve: Curves.easeOutCubic,
                      builder: (context, scale, child) => FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: scale,
                        child: child,
                      ),
                      child: ColoredBox(color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$percent% · 已完成 $completed / 共 $total 次训练',
            key: const ValueKey('plan-progress-label'),
            style: AppType.dataSmall.copyWith(
              color: labelColor ?? AppColors.steel,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class SleeveSurface extends StatelessWidget {
  const SleeveSurface({
    super.key,
    required this.child,
    this.color,
    this.accent = AppColors.plateBlue,
    this.padding = const EdgeInsets.all(20),
    this.radius = 22,
  });

  final Widget child;
  final Color? color;
  final Color accent;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: color ?? theme.colorScheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: accent),
            Expanded(
              child: Padding(padding: padding, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

class LoadedRow extends StatelessWidget {
  const LoadedRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color = AppColors.plateBlue,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A workout metric cell: a small label row on top of a big value slot.
///
/// The label row is a fixed 20 px (or 15 px for the compact drop-set height),
/// so the value sits on the same baseline whether the label is "kg", "次" or
/// "RPE". [active] marks the cell the in-app keypad is editing.
class MetricCell extends StatelessWidget {
  const MetricCell({
    super.key,
    required this.fieldKey,
    required this.valueKey,
    required this.label,
    required this.child,
    required this.accented,
    required this.active,
    this.showChevron = false,
    this.height = 62,
    this.activeColor = AppColors.plateBlue,
    this.lineColor,
    this.mutedColor,
  });

  final Key fieldKey;
  final Key valueKey;
  final String label;
  final Widget child;
  final bool accented;
  final bool active;
  final bool showChevron;
  final double height;
  final Color activeColor;
  final Color? lineColor;
  final Color? mutedColor;

  @override
  Widget build(BuildContext context) {
    final labelHeight = height < 56 ? 15.0 : 20.0;
    final line = lineColor ?? AppColors.surfaceMuted;
    final muted = mutedColor ?? AppColors.steel;
    return SizedBox(
      key: fieldKey,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          color: active
              ? (accented
                    ? Colors.white.withValues(alpha: 0.2)
                    : activeColor.withValues(alpha: 0.08))
              : accented
              ? Colors.white.withValues(alpha: 0.13)
              : line.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? (accented ? Colors.white : activeColor)
                : accented
                ? Colors.white.withValues(alpha: 0.3)
                : line,
            width: active ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            SizedBox(
              height: labelHeight,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: accented ? Colors.white : muted,
                        fontSize: height < 56 ? 9 : 11,
                        height: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (showChevron)
                    Positioned(
                      right: 2,
                      top: 4,
                      child: Icon(
                        Icons.arrow_drop_down,
                        size: 14,
                        color: accented ? Colors.white70 : muted,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              key: valueKey,
              child: Center(
                child: SizedBox(width: double.infinity, child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

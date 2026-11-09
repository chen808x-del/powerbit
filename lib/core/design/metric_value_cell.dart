import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A tappable workout metric cell with a label row and a value slot.
///
/// Used by the correction page: tapping it opens the in-app keypad, and while
/// [active] the typed [editBuffer] replaces the stored text so the digits stay
/// readable. Same shape as [MetricCell] so both screens line up.
class MetricValueCell extends StatelessWidget {
  const MetricValueCell({
    super.key,
    required this.label,
    required this.text,
    required this.active,
    this.editBuffer,
    this.onTap,
    this.height = 54,
    this.accented = false,
    this.activeColor = AppColors.plateBlue,
  });

  final String label;
  final String text;
  final bool active;
  final String? editBuffer;
  final VoidCallback? onTap;
  final double height;
  final bool accented;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final buffer = editBuffer;
    final shown = active && buffer != null && buffer.isNotEmpty ? buffer : text;
    final valueColor = accented
        ? Colors.white
        : active
        ? activeColor
        : AppColors.carbon;
    final labelHeight = height < 56 ? 15.0 : 20.0;
    return SizedBox(
      height: height,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: active
                  ? activeColor.withValues(alpha: 0.08)
                  : accented
                  ? Colors.white.withValues(alpha: 0.13)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active
                    ? activeColor
                    : accented
                    ? Colors.white.withValues(alpha: 0.3)
                    : AppColors.surfaceMuted,
                width: active ? 1.6 : 1,
              ),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: labelHeight,
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: accented ? Colors.white70 : AppColors.steel,
                        fontSize: height < 56 ? 9 : 10,
                        height: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      shown,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: AppType.data.copyWith(
                        fontSize: height < 56 ? 17 : 19,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: valueColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/format/weight_unit.dart';
import '../../core/theme/app_theme.dart';

/// Actions offered by the workout keypad.
enum WorkoutKeypadAction {
  unit,
  warmup,
  dropSet,
  addSet,
  copyUp,
  copyDown,
  rpe,
}

const double _keyHeight = 56;
const double _keyGap = 6;

/// The app's own number pad for the workout page.
///
/// It replaces the phone keyboard for set values and adds the training actions
/// (warm-up, drop sets, duplicate set, copy up/down, RPE) next to the digits.
class WorkoutKeypad extends StatelessWidget {
  const WorkoutKeypad({
    super.key,
    required this.unit,
    required this.onDigit,
    required this.onDecimal,
    required this.onBackspace,
    required this.onAction,
    required this.onDone,
    this.isWarmup = false,
    this.actionsEnabled = true,
  });

  final WeightUnit unit;
  final ValueChanged<String> onDigit;
  final VoidCallback onDecimal;
  final VoidCallback onBackspace;
  final ValueChanged<WorkoutKeypadAction> onAction;
  final VoidCallback onDone;
  final bool isWarmup;
  final bool actionsEnabled;

  @override
  Widget build(BuildContext context) {
    return _KeypadSurface(
      children: [
        _row([
          _KeypadButton(
            label: 'kg/lbs',
            active: unit == WeightUnit.lb,
            onTap: () => onAction(WorkoutKeypadAction.unit),
          ),
          _digit('1'),
          _digit('2'),
          _digit('3'),
          _KeypadButton(
            label: '加一组',
            enabled: actionsEnabled,
            onTap: () => onAction(WorkoutKeypadAction.addSet),
          ),
        ]),
        _row([
          _KeypadButton(
            label: '热身组',
            active: isWarmup,
            activeColor: AppColors.loadingYellow,
            enabled: actionsEnabled,
            onTap: () => onAction(WorkoutKeypadAction.warmup),
          ),
          _digit('4'),
          _digit('5'),
          _digit('6'),
          _KeypadButton(
            label: '一键改 ↑',
            enabled: actionsEnabled,
            onTap: () => onAction(WorkoutKeypadAction.copyUp),
          ),
        ]),
        _row([
          _KeypadButton(
            label: '递减组',
            enabled: actionsEnabled,
            onTap: () => onAction(WorkoutKeypadAction.dropSet),
          ),
          _digit('7'),
          _digit('8'),
          _digit('9'),
          _KeypadButton(
            label: '一键改 ↓',
            enabled: actionsEnabled,
            onTap: () => onAction(WorkoutKeypadAction.copyDown),
          ),
        ]),
        _row([
          _KeypadButton(label: '收起', onTap: onDone),
          _KeypadButton(label: '.', onTap: onDecimal),
          _digit('0'),
          _KeypadButton(label: '⌫', onTap: onBackspace),
          _KeypadButton(
            label: 'RPE',
            enabled: actionsEnabled,
            onTap: () => onAction(WorkoutKeypadAction.rpe),
          ),
        ]),
      ],
    );
  }

  Widget _digit(String value) {
    return _KeypadButton(label: value, onTap: () => onDigit(value));
  }

  Widget _row(List<Widget> children) {
    return Row(
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(width: _keyGap),
          Expanded(child: children[index]),
        ],
      ],
    );
  }
}

/// Digits-only pad used while editing plan sets.
class NumericKeypad extends StatelessWidget {
  const NumericKeypad({
    super.key,
    required this.onDigit,
    required this.onDecimal,
    required this.onBackspace,
    required this.onDone,
    this.unitLabel,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onDecimal;
  final VoidCallback onBackspace;
  final VoidCallback onDone;
  final String? unitLabel;

  @override
  Widget build(BuildContext context) {
    return _KeypadSurface(
      children: [
        if (unitLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: _keyGap),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                unitLabel!,
                style: AppType.dataSmall.copyWith(color: AppColors.steel),
              ),
            ),
          ),
        _row(['1', '2', '3']),
        _row(['4', '5', '6']),
        _row(['7', '8', '9']),
        Row(
          children: [
            Expanded(
              child: _KeypadButton(label: '.', onTap: onDecimal),
            ),
            const SizedBox(width: _keyGap),
            Expanded(
              child: _KeypadButton(label: '0', onTap: () => onDigit('0')),
            ),
            const SizedBox(width: _keyGap),
            Expanded(
              child: _KeypadButton(label: '⌫', onTap: onBackspace),
            ),
          ],
        ),
        const SizedBox(height: _keyGap),
        SizedBox(
          height: 40,
          child: TextButton(
            key: const ValueKey('numeric-keypad-done'),
            onPressed: onDone,
            child: const Text('收起'),
          ),
        ),
      ],
    );
  }

  Widget _row(List<String> digits) {
    return Padding(
      padding: const EdgeInsets.only(bottom: _keyGap),
      child: Row(
        children: [
          for (var index = 0; index < digits.length; index++) ...[
            if (index > 0) const SizedBox(width: _keyGap),
            Expanded(
              child: _KeypadButton(
                label: digits[index],
                onTap: () => onDigit(digits[index]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KeypadSurface extends StatelessWidget {
  const _KeypadSurface({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('workout-keypad'),
      color: AppColors.chalk,
      padding: EdgeInsets.fromLTRB(
        8,
        8,
        8,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    required this.label,
    this.onTap,
    this.active = false,
    this.activeColor,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool active;
  final Color? activeColor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final highlight = activeColor ?? AppColors.plateBlue;
    final background = active ? highlight : AppColors.surface;
    final foreground = active
        ? (highlight == AppColors.loadingYellow
              ? AppColors.carbon
              : Colors.white)
        : (enabled ? AppColors.carbon : AppColors.steel.withValues(alpha: 0.5));
    final isDigit = RegExp(r'^[0-9]$|^\.$').hasMatch(label);
    return SizedBox(
      height: _keyHeight,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(14),
          child: Center(
            child: Text(
              label,
              style: isDigit
                  ? AppType.dataLarge.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
                    )
                  : AppType.dataSmall.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

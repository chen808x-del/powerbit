import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/design/load_system.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/shell/app_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('load-sheet theme uses plate colors and distinct type roles', () {
    final theme = AppTheme.light;

    expect(theme.scaffoldBackgroundColor, AppColors.chalk);
    expect(theme.colorScheme.primary, AppColors.plateBlue);
    expect(theme.colorScheme.error, AppColors.collarRed);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'NotoSansSC');
    expect(AppType.data.fontFamily, 'BarlowCondensed');
    expect(
      AppType.data.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );
  });

  test('bottom navigation shares the page background color', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(
        theme.navigationBarTheme.backgroundColor,
        theme.scaffoldBackgroundColor,
      );
    }
  });

  test('selected bottom navigation label contrasts with the page', () {
    final light = AppTheme.light;
    final dark = AppTheme.dark;
    final selected = {WidgetState.selected};

    expect(
      light.navigationBarTheme.labelTextStyle!.resolve(selected)!.color,
      AppColors.plateBlue,
    );
    expect(
      dark.navigationBarTheme.labelTextStyle!.resolve(selected)!.color,
      isNot(Colors.white),
    );
    for (final theme in [light, dark]) {
      final label = theme.navigationBarTheme.labelTextStyle!.resolve(selected)!;
      expect(label.color, isNot(theme.navigationBarTheme.backgroundColor));
    }
  });

  test('bundled design fonts are present', () async {
    final noto = await rootBundle.load('assets/fonts/NotoSansSC-Variable.ttf');
    final barlow = await rootBundle.load(
      'assets/fonts/BarlowCondensed-SemiBold.ttf',
    );

    expect(noto.lengthInBytes, greaterThan(1000000));
    expect(barlow.lengthInBytes, greaterThan(10000));
  });

  testWidgets('load track renders one segment per plate position', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SizedBox(width: 300, child: LoadTrack(value: 0.5, segments: 6)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AnimatedContainer), findsNWidgets(6));
    expect(find.bySemanticsLabel('训练进度'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('primary navigation includes a selected-page load rail', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AppShell(location: '/', child: SizedBox.expand()),
        ),
      ),
    );

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-load-rail')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

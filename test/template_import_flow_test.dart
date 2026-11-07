import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/ai/clarification_models.dart';
import 'package:powerlifting_tracker/features/ai/clarification_repository.dart';
import 'package:powerlifting_tracker/features/templates/custom_template.dart';
import 'package:powerlifting_tracker/features/templates/template_list_page.dart';
import 'package:powerlifting_tracker/features/templates/template_import_page.dart';

void main() {
  testWidgets('template import offers image and file entry points', (
    tester,
  ) async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TemplateImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('从图片导入'), findsOneWidget);
    expect(find.text('从文件导入'), findsOneWidget);
    expect(find.text('让 AI 分析模板'), findsOneWidget);
  });

  testWidgets('template clarification draft resumes after reopening', (
    tester,
  ) async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final session = const ClarificationSession().addRound(
      const ClarificationRound(
        analysis: '需要确认模板周期',
        questions: [
          ClarificationQuestion(
            id: 'q1',
            prompt: '这个模板是12周吗？',
            type: ClarificationQuestionType.yesNo,
            options: ['是', '否'],
          ),
        ],
      ),
    );
    database.putRecord(
      id: ClarificationRepository.templateDraftId,
      kind: ClarificationRepository.templateDraftKind,
      payload: {
        'name': '老牛计划',
        'description': '测试',
        'content': '深蹲每周两次',
        'files': const [],
        'clarification': session.toJson(),
        'summary': null,
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TemplateImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('老牛计划'), findsOneWidget);
    expect(find.text('继续确认问题'), findsOneWidget);
  });

  testWidgets('parsed template opens a readable detail page', (tester) async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final now = DateTime.utc(2026, 11, 7);
    database.putRecord(
      id: 'old-ox',
      kind: 'custom_template',
      payload: CustomTemplate(
        id: 'old-ox',
        name: '老牛计划',
        description: '每周两推',
        content: '四个小循环，每个循环五个重量。',
        imagePaths: const [],
        aiSummary: '目标：提高卧推频率\n保持：每周训练三次',
        confirmed: true,
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TemplateListPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('老牛计划'));
    await tester.pumpAndSettle();

    expect(find.text('AI 解析内容'), findsOneWidget);
    expect(find.text('原始模板内容'), findsOneWidget);
    expect(find.textContaining('四个小循环'), findsOneWidget);
    expect(find.textContaining('提高卧推频率'), findsOneWidget);
  });
}

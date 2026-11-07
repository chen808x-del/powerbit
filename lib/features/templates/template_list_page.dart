import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import 'custom_template.dart';
import 'custom_template_repository.dart';
import 'template_detail_page.dart';

class TemplateListPage extends ConsumerWidget {
  const TemplateListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templates = ref.watch(customTemplatesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('自定义模板'),
        actions: [
          IconButton(
            onPressed: () => context.push('/profile/templates/import'),
            icon: const Icon(Icons.add),
            tooltip: '导入模板',
          ),
        ],
      ),
      body: templates.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('读取模板失败：$error')),
        data: (items) => items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.file_copy_outlined,
                        size: 52,
                        color: AppColors.plateGreen,
                      ),
                      const SizedBox(height: 16),
                      const Text('还没有自定义模板'),
                      const SizedBox(height: 8),
                      const Text(
                        '可以用图片、表格或文字描述你的训练计划。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.steel),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () =>
                            context.push('/profile/templates/import'),
                        child: const Text('导入第一个模板'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: appPagePadding(context),
                itemCount: items.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final template = items[index];
                  return SleeveSurface(
                    accent: AppColors.plateGreen,
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                      leading: const PlateDot(color: AppColors.plateGreen),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) =>
                              TemplateDetailPage(template: template),
                        ),
                      ),
                      title: Text(
                        template.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        template.description.isEmpty
                            ? '已由 AI 解析并确认'
                            : template.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.collarRed,
                        ),
                        onPressed: () async {
                          if (await _confirmDelete(context, template)) {
                            await ref
                                .read(customTemplatesProvider.notifier)
                                .delete(template.id);
                          }
                        },
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<bool> _confirmDelete(
    BuildContext context,
    CustomTemplate template,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除模板？'),
        content: Text('“${template.name}”将从计划模板列表中移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

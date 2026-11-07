import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/storage/file_picker_service.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_settings.dart';
import '../plan/plan_repository.dart';
import '../profile/profile_repository.dart';
import '../templates/custom_template_repository.dart';
import '../workout/workout_repository.dart';
import 'backup_service.dart';

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _busy = false;
  List<RecoveryPoint> _recoveryPoints = const [];

  BackupService get _service => ref.read(backupServiceProvider);

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_refreshRecoveryPoints);
  }

  Future<void> _refreshRecoveryPoints() async {
    final points = await _service.listRecoveryPoints();
    if (mounted) setState(() => _recoveryPoints = points);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('备份与恢复')),
      body: ListView(
        padding: appPagePadding(context),
        children: [
          const SleeveSurface(
            accent: AppColors.loadingYellow,
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.lock_outline, color: AppColors.loadingYellow),
                SizedBox(width: 12),
                Expanded(
                  child: Text('备份包含资料、计划、训练记录和模板附件。API Key 与设备同步凭据不会写入备份。'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _busy ? null : _exportBackup,
            icon: const Icon(Icons.download),
            label: Text(_busy ? '处理中…' : '导出完整备份'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _chooseRestore,
            icon: const Icon(Icons.upload_file),
            label: const Text('从备份文件恢复'),
          ),
          const SizedBox(height: 26),
          const Text(
            '本机恢复点',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            '自动保留最近3个恢复点，在替换计划或恢复前也会创建。',
            style: TextStyle(color: AppColors.steel),
          ),
          const SizedBox(height: 10),
          if (_recoveryPoints.isEmpty)
            const Text('暂无本机恢复点', style: TextStyle(color: AppColors.steel))
          else
            for (final point in _recoveryPoints)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(
                    Icons.restore,
                    color: AppColors.plateGreen,
                  ),
                  title: Text(
                    DateFormat('M月d日 HH:mm:ss').format(point.createdAt),
                  ),
                  subtitle: Text('${(point.size / 1024).ceil()} KB'),
                  trailing: TextButton(
                    onPressed: _busy
                        ? null
                        : () => _restoreFile(point.file, label: '本机恢复点'),
                    child: const Text('恢复'),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _exportBackup() async {
    setState(() => _busy = true);
    try {
      final bytes = await _service.createBackupBytes();
      final fileName =
          'powerbit备份_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.zip';
      final path = await ref
          .read(filePickerServiceProvider)
          .saveBackup(fileName: fileName, bytes: bytes);
      if (mounted && path != null) {
        _show('备份已导出');
      }
    } on Object catch (error) {
      if (mounted) _show('导出失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseRestore() async {
    final path = await ref.read(filePickerServiceProvider).pickBackup();
    if (path != null) {
      await _restoreFile(File(path), label: '备份文件');
    }
  }

  Future<void> _restoreFile(File file, {required String label}) async {
    if (!await file.exists()) {
      _show('找不到备份文件');
      return;
    }
    final Uint8List bytes = await file.readAsBytes();
    final summary = await _service.inspect(bytes);
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('恢复$label？'),
        content: Text(
          '备份时间：${DateFormat('yyyy年M月d日 HH:mm').format(summary.createdAt.toLocal())}\n'
          '来源：${summary.sourcePlatform}\n'
          '记录：${summary.recordCount}条\n'
          '附件：${summary.attachmentCount}个\n\n'
          '当前数据会先自动创建恢复点，然后由备份内容替换。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.restoreBytes(bytes);
      ref.invalidate(profileProvider);
      ref.invalidate(planDraftProvider);
      ref.invalidate(activePlanProvider);
      ref.invalidate(candidatePlanProvider);
      ref.invalidate(customTemplatesProvider);
      ref.invalidate(workoutLogsProvider);
      ref.invalidate(aiConfigurationProvider);
      await _refreshRecoveryPoints();
      if (mounted) _show('恢复成功');
    } on Object catch (error) {
      if (mounted) _show('恢复失败，当前数据未被替换：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

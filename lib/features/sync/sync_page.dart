import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/load_system.dart';
import '../../core/storage/local_database.dart';
import '../../core/theme/app_theme.dart';
import 'lan_sync_service.dart';
import 'record_sync_engine.dart';

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  final _endpoint = TextEditingController();
  final _code = TextEditingController();
  List<String> _addresses = const [];
  String? _generatedCode;
  bool _busy = false;
  StreamSubscription<SyncStatus>? _statusSubscription;

  LanSyncService get _service => ref.read(lanSyncServiceProvider);

  @override
  void initState() {
    super.initState();
    _statusSubscription = ref.read(lanSyncServiceProvider).statusStream.listen((
      _,
    ) {
      if (mounted) setState(() {});
    });
    Future<void>.microtask(_start);
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    _endpoint.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _service.start();
    final addresses = await _service.localAddresses();
    if (mounted) setState(() => _addresses = addresses);
  }

  @override
  Widget build(BuildContext context) {
    final conflicts = ref.watch(databaseProvider).openConflicts();
    return Scaffold(
      appBar: AppBar(title: const Text('设备同步')),
      body: ListView(
        padding: appPagePadding(context),
        children: [
          StreamBuilder<SyncStatus>(
            initialData: _service.status,
            stream: _service.statusStream,
            builder: (context, snapshot) {
              final status = snapshot.data ?? _service.status;
              final accent = switch (status.state) {
                SyncConnectionState.synced => AppColors.plateGreen,
                SyncConnectionState.syncing => AppColors.loadingYellow,
                SyncConnectionState.error => AppColors.collarRed,
                _ => AppColors.plateBlue,
              };
              return SleeveSurface(
                accent: accent,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(switch (status.state) {
                      SyncConnectionState.synced => Icons.cloud_done_outlined,
                      SyncConnectionState.syncing => Icons.sync,
                      SyncConnectionState.error => Icons.error_outline,
                      _ => Icons.devices_outlined,
                    }, color: accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status.message,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            status.lastSyncedAt == null
                                ? '手机和电脑均需打开 App'
                                : '最近同步：${DateFormat('M月d日 HH:mm').format(status.lastSyncedAt!.toLocal())}',
                            style: const TextStyle(
                              color: AppColors.steel,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          const Text(
            '1. 在另一台设备上生成配对码',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            '两台设备需连接同一个 Wi-Fi。配对只需完成一次。',
            style: TextStyle(color: AppColors.steel),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '本机访问地址',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  if (_addresses.isEmpty)
                    const Text(
                      '未发现局域网地址，请检查 Wi-Fi',
                      style: TextStyle(color: AppColors.steel),
                    )
                  else
                    for (final address in _addresses)
                      SelectableText(
                        address,
                        style: const TextStyle(fontFamily: 'BarlowCondensed'),
                      ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _generateCode,
                    child: const Text('生成本机配对码'),
                  ),
                  if (_generatedCode != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _generatedCode!,
                      style: AppType.dataHero.copyWith(
                        fontSize: 38,
                        letterSpacing: 8,
                        color: AppColors.plateBlue,
                      ),
                    ),
                    const Text('5分钟内有效'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            '2. 在本机输入另一台设备的信息',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _endpoint,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: '另一台设备地址',
              hintText: 'http://192.168.1.10:8123',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '6位配对码'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _pair,
            child: Text(_busy ? '连接中…' : '配对并同步'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _syncNow,
            icon: const Icon(Icons.sync),
            label: const Text('立即同步'),
          ),
          const SizedBox(height: 10),
          TextButton(onPressed: _removePairing, child: const Text('解除本机配对')),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              '待处理冲突（${conflicts.length}）',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final conflict in conflicts)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(
                    Icons.warning_amber,
                    color: AppColors.loadingYellow,
                  ),
                  title: Text(_kindLabel(conflict.kind)),
                  subtitle: const Text('手机和电脑都修改了同一内容'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _resolveConflict(conflict),
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _generateCode() {
    setState(() => _generatedCode = _service.generatePairingCode());
  }

  Future<void> _pair() async {
    if (_endpoint.text.trim().isEmpty || _code.text.trim().length != 6) {
      _show('请输入另一台设备地址和6位配对码');
      return;
    }
    setState(() => _busy = true);
    final success = await _service.pairWith(
      endpoint: _endpoint.text,
      code: _code.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (success) {
      setState(() {});
      _show('配对成功');
    }
  }

  Future<void> _syncNow() async {
    setState(() => _busy = true);
    await _service.syncNow();
    if (!mounted) return;
    setState(() => _busy = false);
    setState(() {});
  }

  void _removePairing() {
    _service.removePairing();
    _show('已解除本机配对');
  }

  Future<void> _resolveConflict(SyncConflict conflict) async {
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('处理同步冲突'),
        content: Text('${_kindLabel(conflict.kind)}在两台设备上都被修改。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'local'),
            child: const Text('保留本机'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'remote'),
            child: const Text('保留另一设备'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'merge'),
            child: const Text('手动合并'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    final actions = SyncConflictActions(ref.read(databaseProvider));
    if (action == 'local') {
      actions.keepLocal(conflict);
    } else if (action == 'remote') {
      actions.keepRemote(conflict);
    } else {
      await _manualMerge(conflict, actions);
    }
    if (!mounted) return;
    setState(() {});
    unawaited(_service.syncNow(silent: true));
  }

  Future<void> _manualMerge(
    SyncConflict conflict,
    SyncConflictActions actions,
  ) async {
    final controller = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(conflict.local.payload),
    );
    final merged = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('手动合并'),
        content: SizedBox(
          width: 600,
          height: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '另一设备版本：\n${const JsonEncoder.withIndent('  ').convert(conflict.remote.payload)}',
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'BarlowCondensed',
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  maxLines: null,
                  expands: true,
                  style: const TextStyle(
                    fontFamily: 'BarlowCondensed',
                    fontSize: 13,
                  ),
                  decoration: const InputDecoration(labelText: '合并后的内容 JSON'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('保存合并'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (merged == null) return;
    try {
      final payload = jsonDecode(merged) as Map<String, dynamic>;
      actions.mergeManually(conflict, kind: conflict.kind, payload: payload);
    } on Object {
      _show('合并内容不是有效的 JSON 对象');
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _kindLabel(String kind) {
    return switch (kind) {
      'profile' => '个人资料',
      'plan_draft' => '计划草稿',
      'training_plan' => '训练计划',
      'workout_log' => '训练记录',
      'custom_template' => '自定义模板',
      _ => '同步数据',
    };
  }
}

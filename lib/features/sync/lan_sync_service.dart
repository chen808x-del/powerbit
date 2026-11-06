import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../core/storage/local_database.dart';
import 'record_sync_engine.dart';

final lanSyncServiceProvider = Provider<LanSyncService>((ref) {
  final service = LanSyncService(ref.watch(databaseProvider));
  ref.onDispose(service.dispose);
  return service;
});

enum SyncConnectionState { stopped, waiting, syncing, synced, error }

class SyncStatus {
  const SyncStatus({
    required this.state,
    required this.message,
    this.lastSyncedAt,
    this.conflictCount = 0,
  });

  final SyncConnectionState state;
  final String message;
  final DateTime? lastSyncedAt;
  final int conflictCount;
}

class LanSyncService {
  LanSyncService(
    this.database, {
    this.preferredPort = 8123,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final LocalDatabase database;
  final int preferredPort;
  final http.Client _client;
  final _statusController = StreamController<SyncStatus>.broadcast();
  final RecordSyncEngine _mergeEngine = const RecordSyncEngine();

  HttpServer? _server;
  Timer? _timer;
  String? _pairingCode;
  DateTime? _pairingExpiresAt;
  SyncStatus _status = const SyncStatus(
    state: SyncConnectionState.stopped,
    message: '同步尚未启动',
  );

  Stream<SyncStatus> get statusStream => _statusController.stream;
  SyncStatus get status => _status;
  int? get port => _server?.port;
  String? get pairingCode => _pairingCode;
  DateTime? get pairingExpiresAt => _pairingExpiresAt;

  String get deviceId {
    final key = 'sync_device_id';
    final existing = database.getSetting(key);
    if (existing != null) return existing;
    final value = const Uuid().v4();
    database.setSetting(key, value);
    return value;
  }

  String get deviceName => Platform.isAndroid ? 'Android 手机' : 'Windows 电脑';

  Future<void> start() async {
    if (_server != null) return;
    try {
      _server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        preferredPort,
        shared: true,
      );
      _server!.listen(_handleRequest);
      _setStatus(SyncConnectionState.waiting, '等待同一 Wi-Fi 下的已配对设备');
      _timer = Timer.periodic(const Duration(seconds: 10), (_) {
        unawaited(syncNow(silent: true));
      });
      unawaited(syncNow(silent: true));
    } on Object catch (error) {
      _setStatus(SyncConnectionState.error, '无法启动同步服务：$error');
    }
  }

  Future<List<String>> localAddresses() async {
    if (_server == null) return const [];
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    final result = <String>[];
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        result.add('http://${address.address}:${_server!.port}');
      }
    }
    return result;
  }

  String generatePairingCode() {
    final random = Random.secure();
    _pairingCode = (100000 + random.nextInt(900000)).toString();
    _pairingExpiresAt = DateTime.now().add(const Duration(minutes: 5));
    _emitStatus();
    return _pairingCode!;
  }

  Future<bool> pairWith({
    required String endpoint,
    required String code,
  }) async {
    final base = _normalizeEndpoint(endpoint);
    try {
      final response = await _client
          .post(
            Uri.parse('$base/pair'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code.trim(),
              'deviceId': deviceId,
              'deviceName': deviceName,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        _setStatus(SyncConnectionState.error, '配对失败：${response.body}');
        return false;
      }
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      database.setSetting('sync_client_endpoint', base);
      database.setSetting('sync_client_token', body['token'] as String);
      database.setSetting('sync_peer_device_id', body['deviceId'] as String);
      database.setSetting('sync_peer_name', body['deviceName'] as String);
      _setStatus(SyncConnectionState.waiting, '配对成功，等待自动同步');
      await syncNow();
      return true;
    } on Object catch (error) {
      _setStatus(SyncConnectionState.error, '配对失败：$error');
      return false;
    }
  }

  Future<bool> syncNow({bool silent = false}) async {
    final endpoint = database.getSetting('sync_client_endpoint');
    final token = database.getSetting('sync_client_token');
    if (endpoint == null ||
        endpoint.isEmpty ||
        token == null ||
        token.isEmpty) {
      if (!silent) {
        _setStatus(SyncConnectionState.waiting, '请先与另一台设备配对');
      }
      return false;
    }
    _setStatus(SyncConnectionState.syncing, '正在同步');
    try {
      final lastSyncedAt = DateTime.tryParse(
        database.getSetting('sync_client_last_at') ?? '',
      );
      final response = await _client
          .post(
            Uri.parse('${_normalizeEndpoint(endpoint)}/sync'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'deviceId': deviceId,
              'deviceName': deviceName,
              'lastSyncedAt': lastSyncedAt?.toUtc().toIso8601String(),
              'records': database
                  .allRecordsForSync()
                  .map((record) => record.toSyncJson())
                  .toList(),
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw StateError('同步请求失败（${response.statusCode}）');
      }
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final remoteRecords = (body['records'] as List)
          .map(
            (item) => StoredRecord.fromSyncJson(item as Map<String, dynamic>),
          )
          .toList();
      _mergeEngine.merge(
        database: database,
        remoteRecords: remoteRecords,
        lastSyncedAt: lastSyncedAt,
        remoteDeviceId: database.getSetting('sync_peer_device_id') ?? 'remote',
      );
      final now = DateTime.now().toUtc();
      database.setSetting('sync_client_last_at', now.toIso8601String());
      _setStatus(
        SyncConnectionState.synced,
        '已与 ${database.getSetting('sync_peer_name') ?? '另一设备'} 同步',
        lastSyncedAt: now,
      );
      return true;
    } on Object catch (error) {
      _setStatus(SyncConnectionState.error, assetErrorMessage(error));
      return false;
    }
  }

  void removePairing() {
    for (final key in [
      'sync_client_endpoint',
      'sync_client_token',
      'sync_peer_device_id',
      'sync_peer_name',
      'sync_client_last_at',
    ]) {
      database.setSetting(key, '');
    }
    _setStatus(SyncConnectionState.waiting, '已解除本机配对');
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method == 'GET' && request.uri.path == '/ping') {
        _json(request.response, {
          'deviceId': deviceId,
          'deviceName': deviceName,
        });
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair') {
        final body = jsonDecode(
          await utf8.decoder.bind(request).join(),
        ) as Map<String, dynamic>;
        if (_pairingCode == null ||
            _pairingExpiresAt == null ||
            DateTime.now().isAfter(_pairingExpiresAt!)) {
          request.response.statusCode = HttpStatus.forbidden;
          _json(request.response, {'error': '配对码已过期，请重新生成'});
          return;
        }
        if (body['code'] != _pairingCode) {
          request.response.statusCode = HttpStatus.forbidden;
          _json(request.response, {'error': '配对码错误'});
          return;
        }
        final token = const Uuid().v4();
        final trusted = _trustedTokens();
        trusted[token] = {
          'deviceId': body['deviceId'],
          'deviceName': body['deviceName'],
          'pairedAt': DateTime.now().toUtc().toIso8601String(),
        };
        database.setSetting('sync_trusted_tokens', jsonEncode(trusted));
        _pairingCode = null;
        _pairingExpiresAt = null;
        _json(request.response, {
          'token': token,
          'deviceId': deviceId,
          'deviceName': deviceName,
        });
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/sync') {
        final auth = request.headers.value(HttpHeaders.authorizationHeader);
        final token = auth?.startsWith('Bearer ') == true
            ? auth!.substring(7)
            : '';
        final trusted = _trustedTokens()[token];
        if (trusted == null) {
          request.response.statusCode = HttpStatus.unauthorized;
          _json(request.response, {'error': '未配对设备'});
          return;
        }
        final body = jsonDecode(
          await utf8.decoder.bind(request).join(),
        ) as Map<String, dynamic>;
        final remoteRecords = (body['records'] as List)
            .map(
              (item) => StoredRecord.fromSyncJson(item as Map<String, dynamic>),
            )
            .toList();
        final remoteId = body['deviceId'] as String;
        final sinceKey = 'sync_peer_last_$remoteId';
        final since = DateTime.tryParse(database.getSetting(sinceKey) ?? '');
        final merged = _mergeEngine.merge(
          database: database,
          remoteRecords: remoteRecords,
          lastSyncedAt: since,
          remoteDeviceId: remoteId,
        );
        database.setSetting(sinceKey, DateTime.now().toUtc().toIso8601String());
        _emitStatus();
        _json(request.response, {
          'records': merged.records
              .map((record) => record.toSyncJson())
              .toList(),
        });
        return;
      }
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } on Object catch (error) {
      request.response.statusCode = HttpStatus.internalServerError;
      _json(request.response, {'error': '$error'});
    }
  }

  Map<String, dynamic> _trustedTokens() {
    final raw = database.getSetting('sync_trusted_tokens');
    if (raw == null || raw.isEmpty) return {};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return {};
    }
  }

  void _json(HttpResponse response, Map<String, dynamic> body) {
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    unawaited(response.close());
  }

  String _normalizeEndpoint(String endpoint) {
    var value = endpoint.trim();
    if (value.endsWith('/')) value = value.substring(0, value.length - 1);
    return value;
  }

  String assetErrorMessage(Object error) {
    if (error is TimeoutException) return '连接超时，请确认电脑端 App 已打开';
    if (error is SocketException) return '无法连接，请确认处于同一 Wi-Fi';
    return '同步失败：$error';
  }

  void _emitStatus() {
    _setStatus(
      _status.state,
      _status.message,
      lastSyncedAt: _status.lastSyncedAt,
    );
  }

  void _setStatus(
    SyncConnectionState state,
    String message, {
    DateTime? lastSyncedAt,
  }) {
    _status = SyncStatus(
      state: state,
      message: message,
      lastSyncedAt: lastSyncedAt ?? _status.lastSyncedAt,
      conflictCount: database.openConflicts().length,
    );
    if (!_statusController.isClosed) {
      _statusController.add(_status);
    }
  }

  Future<void> dispose() async {
    _timer?.cancel();
    await _server?.close(force: true);
    await _statusController.close();
    _client.close();
  }
}

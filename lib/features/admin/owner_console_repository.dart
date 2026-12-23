import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/owner_console_tokens.dart';
import 'remote_config_payload.dart';

/// صف من `public.client_error_logs` كما هو في القاعدة.
///
/// الأعمدة دي هي أعمدة patch_128 بالظبط: id، user_id، app_build،
/// device_model، os_version، screen_name، error_message، created_at.
/// مفيش عمود `stack_trace` ولا `app_version` — مش موجودين.
@immutable
class ClientErrorLogEntry {
  const ClientErrorLogEntry({
    required this.id,
    required this.appBuild,
    required this.deviceModel,
    required this.osVersion,
    required this.screenName,
    required this.errorMessage,
    required this.createdAt,
  });

  final String id;
  final int appBuild;
  final String deviceModel;
  final String osVersion;
  final String screenName;
  final String errorMessage;
  final DateTime? createdAt;

  factory ClientErrorLogEntry.fromRow(Map<String, dynamic> row) {
    return ClientErrorLogEntry(
      id: row['id']?.toString() ?? '',
      appBuild: _intOf(row['app_build']),
      deviceModel: _textOf(row['device_model']),
      osVersion: _textOf(row['os_version']),
      screenName: _textOf(row['screen_name']),
      errorMessage: _textOf(row['error_message']),
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? ''),
    );
  }

  static int _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _textOf(Object? value) => value?.toString().trim() ?? '';
}

/// كل حاجة الشاشة محتاجاها من السيرفر.
///
/// الشاشة مش عارفة Supabase ولا أسماء الجداول؛ التست بيستخدم نسخة مزيفة من
/// الواجهة دي، وده اللي بيخلي بوابة الصلاحية قابلة للتجربة.
abstract interface class OwnerConsoleRepository {
  /// `rpc('is_app_owner')` — المصدر الوحيد للصلاحية. مفيش إيميل ولا قايمة
  /// في الكلاينت.
  Future<bool> verifyIsOwner();

  Future<RemoteConfigSnapshot> loadRemoteConfig();

  /// بيكتب `payload` بس، ويرجّع الصف بعد الكتابة.
  ///
  /// `config_version` مش بيتبعت: trigger `bump_remote_config_version`
  /// بيزوّده لوحده مع كل تعديل. لو الكلاينت كتبه، نسختين ممكن تتصادم.
  Future<RemoteConfigSnapshot> saveRemoteConfigPayload(
    Map<String, dynamic> payload,
  );

  Future<List<ClientErrorLogEntry>> recentErrorLogs({required int limit});
}

/// التنفيذ الحقيقي على Supabase — بالـanon key ونفس جلسة المستخدم.
///
/// مفيش service_role هنا ولا في أي ملف في التطبيق: لو المستخدم مش owner،
/// سياسة RLS بترفض الكتابة، والدالة `is_app_owner()` بترفض القراءة.
class SupabaseOwnerConsoleRepository implements OwnerConsoleRepository {
  SupabaseOwnerConsoleRepository({SupabaseClient? client}) : _client = client;

  /// بيتجاب عند أول استخدام مش عند الإنشاء، عشان بناء الشاشة في تست أو
  /// قبل تهيئة Supabase ما يقعش.
  SupabaseClient? _client;
  SupabaseClient get _db => _client ??= Supabase.instance.client;

  static const String _configTable = 'app_remote_config';
  static const String _errorLogsTable = 'client_error_logs';
  static const String _configKey = 'global';
  static const String _configColumns = 'config_version, payload';
  static const String _errorLogColumns =
      'id, app_build, device_model, os_version, screen_name, '
      'error_message, created_at';

  @override
  Future<bool> verifyIsOwner() async {
    try {
      final Object? result = await _db.rpc('is_app_owner');
      // أي حاجة غير true = مرفوض. الفشل نفسه مرفوض كمان (Fail-Closed):
      // لو الدالة مش منشورة أو الشبكة قاطعة، الشاشة ما بتفتحش.
      return result == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<RemoteConfigSnapshot> loadRemoteConfig() async {
    final Map<String, dynamic>? row = await _db
        .from(_configTable)
        .select(_configColumns)
        .eq('config_key', _configKey)
        .maybeSingle();
    if (row == null) {
      throw StateError(
        'مفيش صف app_remote_config بالمفتاح global. باتش الإعدادات لازم '
        'يتشغّل الأول.',
      );
    }
    return RemoteConfigSnapshot.fromRow(row);
  }

  @override
  Future<RemoteConfigSnapshot> saveRemoteConfigPayload(
    Map<String, dynamic> payload,
  ) async {
    await _db
        .from(_configTable)
        .update(<String, dynamic>{'payload': payload})
        .eq('config_key', _configKey);
    // بنقرا الصف تاني بدل ما نفترض: النسخة الجديدة والحقول اللي السيرفر
    // عدّلها (config_version، updated_at) هي اللي بتتعرض للمالك.
    return loadRemoteConfig();
  }

  @override
  Future<List<ClientErrorLogEntry>> recentErrorLogs({required int limit}) async {
    final int capped = limit.clamp(1, OwnerConsoleTokens.errorLogsFetchLimitMax);
    final List<Map<String, dynamic>> rows = await _db
        .from(_errorLogsTable)
        .select(_errorLogColumns)
        .order('created_at', ascending: false)
        .limit(capped);
    return rows
        .map<ClientErrorLogEntry>(ClientErrorLogEntry.fromRow)
        .toList(growable: false);
  }
}

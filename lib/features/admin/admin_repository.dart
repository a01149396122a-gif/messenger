import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_models.dart';

/// كل عمليات لوحة تحكم المالك — RPC واحد لكل إجراء.
///
/// السيرفر هو الحكم: كل دالة في `patch_141` بتتحقق من `is_app_staff()`
/// أو `is_app_owner()` بنفسها، والتطبيق ما بياخدش أي صلاحية على الجداول.
/// الشاشة بتستدعي الواجهة دي بس، فالتست بيحقن نسخة مزيفة وبيتحقق إن كل
/// زرار بيوصل للسيرفر فعلًا.
abstract class AdminRepository {
  /// هل المستخدم الحالي من الإدارة؟
  ///
  /// `false` لو الدالة لسه ما اتنشرتش أو الاستعلام فشل — الصف في
  /// الإعدادات بيختفي والشاشة ما بتفتحش، وده مش خطأ.
  Future<bool> isAdmin();

  /// دور المستخدم الحالي: `owner` / `admin` / `moderator`، أو سلسلة فاضية
  /// لو مش من الإدارة (أو الدالة مش منشورة).
  Future<String> myRole();

  /// بحث بالاسم/اليوزرنيم/الإيميل. `query` فاضي = أحدث المستخدمين.
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50});

  Future<AdminUserDetail?> userDetail(String userId);

  /// حظر / تعليق / إرجاع نشط. الحظر والتعليق بيمسحوا الجلسات على السيرفر.
  Future<void> setUserState(
    String userId,
    AdminUserState state, {
    String? reason,
  });

  /// مسح جلسات المستخدم (كل الأجهزة) — بيرجّع عدد الجلسات الممسوحة.
  Future<int> clearSessions(String userId);

  Future<AdminStats> stats();

  Future<AdminRemoteConfig> loadConfig();

  /// تعديل جزئي (`قسم.مفتاح`) وترجيع الحالة الرسمية بعد الحفظ.
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch);

  /// بحث إداري في المحادثات (patch_146) — كل نداء بيتسجل على السيرفر.
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30});

  /// رسائل محادثة للمراجعة، الأحدث للأقدم. `before` = أقدم وقت في الصفحة
  /// اللي فاتت (ترقيم).
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  });

  /// سجل الوصول — للمالك بس (السيرفر بيرفض غير المالك).
  Future<List<AdminAccessEntry>> accessLog({int limit = 100});

  /// حذف ناعم لرسالة مخالفة (deleted_at + سبب) — للمالك بس (patch_149).
  Future<void> deleteMessage(String messageId, {String? reason});

  /// منع رقم من إنشاء حساب جديد — للمالك بس.
  Future<void> blockPhone(String phone, {String? reason});

  Future<void> unblockPhone(String phone);

  Future<List<BlockedPhone>> blockedPhones();
}

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository({SupabaseClient? client}) : _client = client;

  /// العميل بيتجاب عند أول نداء مش عند البناء.
  ///
  /// الشاشات بتعمل الريبو وقت فتح الشاشة، وبناءه قبل تهيئة Supabase
  /// كان بيرمي في التست وفي أي مسار مبكر — يعني مجرد فتح شاشة كان
  /// ممكن يقع من غير أي نداء شبكة.
  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<bool> isAdmin() async {
    try {
      final Object? result = await _db.rpc('is_app_staff');
      return result == true;
    } catch (_) {
      // الدالة مش منشورة أو مفيش جلسة: مش أدمن.
      return false;
    }
  }

  @override
  Future<String> myRole() async {
    try {
      final Object? result = await _db.rpc('admin_my_role');
      return result is String ? result : '';
    } catch (_) {
      // الدالة من patch_142: لو مش متطبقة، الشاشة بتشتغل بصلاحية قراءة
      // بس (الكتابة على الإعدادات بتتقفل) — أأمن من العكس.
      return '';
    }
  }

  @override
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async {
    final Object? rows = await _db.rpc(
      'admin_users_search',
      params: <String, Object?>{
        'p_query': query.trim().isEmpty ? null : query.trim(),
        'p_limit': limit,
      },
    );
    if (rows is! List) return const <AdminUser>[];
    return rows
        .map(AdminUser.fromJson)
        .whereType<AdminUser>()
        .toList(growable: false);
  }

  @override
  Future<AdminUserDetail?> userDetail(String userId) async {
    final Object? rows = await _db.rpc(
      'admin_user_detail',
      params: <String, Object?>{'p_user': userId},
    );
    if (rows is! List || rows.isEmpty) return null;
    return AdminUserDetail.fromJson(rows.first);
  }

  @override
  Future<void> setUserState(
    String userId,
    AdminUserState state, {
    String? reason,
  }) async {
    await _db.rpc('admin_set_user_state', params: <String, Object?>{
      'p_user': userId,
      'p_state': state.wire,
      'p_reason': reason == null || reason.trim().isEmpty ? null : reason.trim(),
    });
  }

  @override
  Future<int> clearSessions(String userId) async {
    final Object? result = await _db.rpc(
      'admin_clear_user_sessions',
      params: <String, Object?>{'p_user': userId},
    );
    if (result is int) return result;
    if (result is num) return result.toInt();
    return 0;
  }

  @override
  Future<AdminStats> stats() async {
    final Object? rows = await _db.rpc('admin_stats');
    if (rows is! List || rows.isEmpty) return const AdminStats();
    return AdminStats.fromJson(rows.first);
  }

  @override
  Future<AdminRemoteConfig> loadConfig() async {
    final Object? rows = await _db.rpc('admin_remote_config_get');
    if (rows is! List || rows.isEmpty) {
      return const AdminRemoteConfig(version: 0);
    }
    return AdminRemoteConfig.fromJson(rows.first);
  }

  @override
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch) async {
    await _db.rpc(
      'admin_remote_config_set',
      params: <String, Object?>{'p_patch': patch},
    );
    // الحالة الرسمية بعد الحفظ: رقم النسخة اللي التطبيق هيقارنه.
    return loadConfig();
  }

  @override
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30}) async {
    final Object? rows = await _db.rpc(
      'admin_chat_search',
      params: <String, Object?>{
        'p_query': query.trim().isEmpty ? null : query.trim(),
        'p_limit': limit,
      },
    );
    if (rows is! List) return const <AdminChatHit>[];
    return rows
        .map(AdminChatHit.fromJson)
        .whereType<AdminChatHit>()
        .toList(growable: false);
  }

  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async {
    final Object? rows = await _db.rpc(
      'admin_chat_messages',
      params: <String, Object?>{
        'p_chat_id': chatId,
        'p_before': before?.toUtc().toIso8601String(),
        'p_limit': limit,
      },
    );
    if (rows is! List) return const <AdminChatMessage>[];
    return rows
        .map(AdminChatMessage.fromJson)
        .whereType<AdminChatMessage>()
        .toList(growable: false);
  }

  @override
  Future<void> deleteMessage(String messageId, {String? reason}) async {
    await _db.rpc('admin_delete_message', params: <String, Object?>{
      'p_message_id': messageId,
      'p_reason':
          reason == null || reason.trim().isEmpty ? null : reason.trim(),
    });
  }

  @override
  Future<void> blockPhone(String phone, {String? reason}) async {
    await _db.rpc('admin_block_phone', params: <String, Object?>{
      'p_phone': phone,
      'p_reason':
          reason == null || reason.trim().isEmpty ? null : reason.trim(),
    });
  }

  @override
  Future<void> unblockPhone(String phone) async {
    await _db.rpc(
      'admin_unblock_phone',
      params: <String, Object?>{'p_phone': phone},
    );
  }

  @override
  Future<List<BlockedPhone>> blockedPhones() async {
    final Object? rows = await _db.rpc(
      'admin_blocked_phones',
      params: <String, Object?>{'p_limit': 200},
    );
    if (rows is! List) return const <BlockedPhone>[];
    return rows
        .map(BlockedPhone.fromJson)
        .whereType<BlockedPhone>()
        .toList(growable: false);
  }

  @override
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async {
    final Object? rows = await _db.rpc(
      'admin_access_log_read',
      params: <String, Object?>{'p_limit': limit},
    );
    if (rows is! List) return const <AdminAccessEntry>[];
    return rows
        .map(AdminAccessEntry.fromJson)
        .whereType<AdminAccessEntry>()
        .toList(growable: false);
  }
}

/// نماذج لوحة تحكم المالك — كل صف جاي من RPC في `patch_141`.
///
/// التطبيق ما بيقراش `profiles` ولا `auth.users` مباشرة: السيرفر بيرجّع
/// الصف الجاهز (بما فيه الإيميل وعدد الرسايل وحالة الحساب)، والنماذج دي
/// بس بتفكّ الـJSON. أي حقل ناقص بيرجع بقيمة افتراضية آمنة عشان صف واحد
/// غريب ما يوقعش الشاشة كلها.
library;

/// حالة الحساب كما بيرجّعها السيرفر: `active` / `suspended` / `banned`.
enum AdminUserState {
  active('active', 'نشط'),
  suspended('suspended', 'معلَّق'),
  banned('banned', 'محظور');

  const AdminUserState(this.wire, this.label);

  /// القيمة اللي في العمود على السيرفر.
  final String wire;

  /// الاسم اللي بيظهر في القايمة والتفاصيل.
  final String label;

  bool get isBlocked => this != AdminUserState.active;

  static AdminUserState fromWire(Object? value) {
    for (final AdminUserState state in values) {
      if (state.wire == value) return state;
    }
    return AdminUserState.active;
  }
}

/// صف مستخدم في تاب «المستخدمين».
class AdminUser {
  const AdminUser({
    required this.id,
    required this.displayName,
    required this.username,
    this.email,
    this.createdAt,
    this.lastSeenAt,
    this.messages = 0,
    this.state = AdminUserState.active,
    this.reason,
  });

  final String id;
  final String displayName;
  final String username;
  final String? email;
  final DateTime? createdAt;
  final DateTime? lastSeenAt;
  final int messages;
  final AdminUserState state;
  final String? reason;

  /// الاسم المعروض: الاسم الظاهر، ولو فاضي اليوزرنيم.
  String get name => displayName.trim().isEmpty ? username : displayName;

  String get handle => '@$username';

  /// أول حرف من الاسم — للدايرة اللي جنب الصف.
  String get initial {
    final String source = name.trim();
    return source.isEmpty ? '؟' : source.substring(0, 1);
  }

  static AdminUser? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['user_id'] ?? raw['id'];
    if (id is! String || id.isEmpty) return null;
    return AdminUser(
      id: id,
      displayName: _text(raw['display_name']),
      username: _text(raw['username']),
      email: _textOrNull(raw['email']),
      createdAt: _date(raw['created_at']),
      lastSeenAt: _date(raw['last_seen_at']),
      messages: _int(raw['messages_count']),
      state: AdminUserState.fromWire(raw['state']),
      reason: _textOrNull(raw['state_reason']),
    );
  }
}

/// تفاصيل مستخدم واحد: نفس صف [AdminUser] + عدّادات التفاصيل.
class AdminUserDetail {
  const AdminUserDetail({
    required this.user,
    this.chats = 0,
    this.reportsAgainst = 0,
    this.reportsBy = 0,
    this.devices = 0,
    this.bannedAt,
    this.suspendedAt,
  });

  final AdminUser user;
  final int chats;
  final int reportsAgainst;
  final int reportsBy;
  final int devices;
  final DateTime? bannedAt;
  final DateTime? suspendedAt;

  static AdminUserDetail? fromJson(Object? raw) {
    final AdminUser? user = AdminUser.fromJson(raw);
    if (user == null || raw is! Map) return null;
    return AdminUserDetail(
      user: user,
      chats: _int(raw['chats_count']),
      reportsAgainst: _int(raw['reports_against']),
      reportsBy: _int(raw['reports_by']),
      devices: _int(raw['devices_count']),
      bannedAt: _date(raw['banned_at']),
      suspendedAt: _date(raw['suspended_at']),
    );
  }
}

/// أرقام تاب «الإحصاءات» — قراءة بس.
class AdminStats {
  const AdminStats({
    this.users = 0,
    this.chats = 0,
    this.messages = 0,
    this.pendingReports = 0,
    this.banned = 0,
    this.suspended = 0,
  });

  final int users;
  final int chats;
  final int messages;
  final int pendingReports;
  final int banned;
  final int suspended;

  static AdminStats fromJson(Object? raw) {
    if (raw is! Map) return const AdminStats();
    return AdminStats(
      users: _int(raw['users_count']),
      chats: _int(raw['chats_count']),
      messages: _int(raw['messages_count']),
      pendingReports: _int(raw['pending_reports']),
      banned: _int(raw['banned_count']),
      suspended: _int(raw['suspended_count']),
    );
  }
}

/// صف `app_remote_config` العام: رقم النسخة + الحمولة كاملة.
class AdminRemoteConfig {
  const AdminRemoteConfig({
    required this.version,
    this.updatedAt,
    this.payload = const <String, Object?>{},
  });

  final int version;
  final DateTime? updatedAt;
  final Map<String, Object?> payload;

  /// قسم من الحمولة كـmap — بيرجع فاضي لو القسم مش موجود أو مش كائن.
  Map<String, Object?> section(String name) {
    final Object? value = payload[name];
    if (value is! Map) return const <String, Object?>{};
    return value.map((Object? key, Object? value) =>
        MapEntry<String, Object?>('$key', value));
  }

  static AdminRemoteConfig fromJson(Object? raw) {
    if (raw is! Map) {
      return const AdminRemoteConfig(version: 0);
    }
    final Object? payload = raw['payload'];
    return AdminRemoteConfig(
      version: _int(raw['config_version']),
      updatedAt: _date(raw['updated_at']),
      payload: payload is Map
          ? payload.map((Object? key, Object? value) =>
              MapEntry<String, Object?>('$key', value))
          : const <String, Object?>{},
    );
  }
}

String _text(Object? value) => value is String ? value : '';

String? _textOrNull(Object? value) {
  if (value is! String) return null;
  final String trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

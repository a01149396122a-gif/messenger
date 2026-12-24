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

/// نتيجة بحث إداري في المحادثات (`admin_chat_search`، patch_146).
class AdminChatHit {
  const AdminChatHit({
    required this.chatId,
    required this.kind,
    required this.title,
    this.members = 0,
    this.lastActivity,
    this.reason = '',
  });

  final String chatId;

  /// `direct` أو `group`.
  final String kind;
  final String title;
  final int members;
  final DateTime? lastActivity;

  /// ليه ظهرت في النتيجة: اسم المحادثة / اسم عضو / رقم عضو.
  final String reason;

  bool get isGroup => kind == 'group';

  static AdminChatHit? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['chat_id'];
    if (id is! String || id.isEmpty) return null;
    return AdminChatHit(
      chatId: id,
      kind: raw['kind'] is String ? raw['kind'] as String : 'direct',
      title: _text(raw['title']),
      members: _int(raw['members_count']),
      lastActivity: _date(raw['last_activity']),
      reason: _text(raw['reason']),
    );
  }
}

/// رسالة في عارض المراجعة (`admin_chat_messages`) — قراءة فقط.
class AdminChatMessage {
  const AdminChatMessage({
    required this.id,
    required this.createdAt,
    this.senderId,
    this.senderName = 'مستخدم',
    this.senderUsername = '',
    this.body = '',
    this.type = 'text',
    this.mediaPath,
    this.mediaBucket,
    this.mediaMime,
    this.thumbPath,
    this.durationMs,
    this.deletedAt,
  });

  final String id;
  final DateTime createdAt;
  final String? senderId;
  final String senderName;
  final String senderUsername;
  final String body;
  final String type;
  final String? mediaPath;
  final String? mediaBucket;
  final String? mediaMime;
  final String? thumbPath;
  final int? durationMs;
  final DateTime? deletedAt;

  bool get isSticker => type == 'sticker';
  bool get isVoice => type == 'voice';
  bool get isImage => type == 'image';
  bool get isVideo =>
      type == 'video' ||
      (type == 'file' && (mediaMime ?? '').startsWith('video/'));
  bool get isFile => type == 'file' && !isVideo;
  bool get hasMedia => mediaPath != null && mediaPath!.isNotEmpty;
  bool get isDeleted => deletedAt != null;

  /// نوع الميديا بالعربي — بيتعرض كشارة جنب المسار في وضع المراجعة.
  String get mediaLabel {
    if (isSticker) return 'ملصق';
    if (isVoice) return 'رسالة صوتية';
    if (isImage) return 'صورة';
    if (isVideo) return 'فيديو';
    if (isFile) return 'ملف';
    return '';
  }

  static AdminChatMessage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['message_id'];
    if (id is! String || id.isEmpty) return null;
    final DateTime? at = _date(raw['created_at']);
    if (at == null) return null;
    return AdminChatMessage(
      id: id,
      createdAt: at,
      senderId: raw['sender_id'] is String ? raw['sender_id'] as String : null,
      senderName: _text(raw['sender_name']).isEmpty
          ? 'مستخدم'
          : _text(raw['sender_name']),
      senderUsername: _text(raw['sender_username']),
      body: _text(raw['body']),
      type: raw['message_type'] is String
          ? raw['message_type'] as String
          : 'text',
      mediaPath: _textOrNull(raw['media_path']),
      mediaBucket: _textOrNull(raw['media_bucket']),
      mediaMime: _textOrNull(raw['media_mime']),
      thumbPath: _textOrNull(raw['thumb_path']),
      durationMs: raw['duration_ms'] == null ? null : _int(raw['duration_ms']),
      deletedAt: _date(raw['deleted_at']),
    );
  }
}

/// سطر في سجل الوصول (`admin_access_log_read`).
class AdminAccessEntry {
  const AdminAccessEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.staffName = '—',
    this.targetType = '',
    this.targetLabel = '',
    this.note = '',
  });

  final int id;
  final String action;
  final DateTime createdAt;
  final String staffName;
  final String targetType;
  final String targetLabel;
  final String note;

  String get actionLabel => switch (action) {
        'chat_search' => 'بحث في المحادثات',
        'chat_open' => 'فتح محادثة',
        _ => action,
      };

  static AdminAccessEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final DateTime? at = _date(raw['created_at']);
    if (at == null) return null;
    return AdminAccessEntry(
      id: _int(raw['id']),
      action: _text(raw['action']),
      createdAt: at,
      staffName: _text(raw['staff_name']).isEmpty
          ? '—'
          : _text(raw['staff_name']),
      targetType: _text(raw['target_type']),
      targetLabel: _text(raw['target_label']),
      note: _text(raw['note']),
    );
  }
}

/// رقم ممنوع من إنشاء حساب (`admin_blocked_phones`، patch_149).
class BlockedPhone {
  const BlockedPhone({required this.phone, this.reason, this.createdAt});

  final String phone;
  final String? reason;
  final DateTime? createdAt;

  static BlockedPhone? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String phone = _text(raw['phone_e164']);
    if (phone.isEmpty) return null;
    return BlockedPhone(
      phone: phone,
      reason: _textOrNull(raw['reason']),
      createdAt: _date(raw['created_at']),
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

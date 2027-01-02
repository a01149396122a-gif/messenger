import '../../design/numerals.dart';

/// أدوار العضو في المحادثة.
enum ChatRole { owner, admin, member, reader }

ChatRole roleFromString(String? value) {
  switch (value) {
    case 'owner':
      return ChatRole.owner;
    case 'admin':
      return ChatRole.admin;
    case 'reader':
      return ChatRole.reader;
    default:
      return ChatRole.member;
  }
}

/// الاسم اللي بيتخزن في الكاش (نفس القيم اللي جاية من السيرفر).
String roleToString(ChatRole role) => role.name;

String roleToArabic(ChatRole role) {
  switch (role) {
    case ChatRole.owner:
      return 'مالك';
    case ChatRole.admin:
      // «مشرف» هو المصطلح الموحّد (manage_members_screen:263،
      // admin_remote_config_tab:293). «أدمن» كانت بتظهر للمستخدم هنا بس.
      return 'مشرف';
    case ChatRole.member:
      return 'عضو';
    case ChatRole.reader:
      return 'قارئ';
  }
}

/// مين يقدر يبعت رسايل في المجموعة (`chats.send_permission`).
///
/// القيمتين دول بس اللي السيرفر بيقبلهم (patch_137)؛ أي نص تاني مش
/// متوقع، وبنعامله كـ`all` عند القراءة عشان ما نقفلش الكتابة بالغلط.
abstract final class ChatSendPermission {
  static const String all = 'all';
  static const String admins = 'admins';

  /// النص العربي للإعداد زي ما واتساب بيعرضه.
  static String label(String? value) =>
      value == admins ? 'المشرفين فقط' : 'كل المشاركين';
}

/// عدد أعضاء الجروب بالعربي: «عضو واحد» / «عضوان» / «٣ أعضاء» / «١١ عضو».
///
/// بتفوّض لـ`Ar.membersLabel` بدل ما تكرّر الصيغة: النسخة القديمة كانت
/// بتطلع أرقام لاتينية («5 أعضاء») وبصيغة غلط فوق العشرة («11 أعضاء»
/// بدل «١١ عضو»)، والفرق كان بيبان في نفس الشاشة — هيدر الجروب بيستخدم
/// النسخة دي وشاشة معلوماته بتستخدم `Ar.membersLabel`.
String groupMembersLabel(int count) => Ar.membersLabel(count);

enum ChatType { direct, group }

class ChatMemberInfo {
  const ChatMemberInfo({
    required this.userId,
    required this.role,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.lastReadSeq = 0,
    this.lastDeliveredSeq = 0,
    this.isBusiness = false,
    this.businessName,
    this.businessPhone,
    this.isVerified = false,
  });

  final String userId;
  final ChatRole role;
  final String username;
  final String displayName;

  /// مسار صورة البروفايل (`avatar/<uid>/<file>`) أو null.
  final String? avatarUrl;

  /// آخر رسالة العضو ده قرأها — منها بنعرف علامة "تمت القراءة".
  final int lastReadSeq;

  /// آخر seq **وصل** لجهاز العضو. بييجي من `chat_list` بعد patch_205؛ قبل
  /// كده القيمة ٠ والعميل بيعرض ✓ عادي. بيتحدّث على السيرفر من إيصال
  /// التسليم (patch_063b / patch_085).
  final int lastDeliveredSeq;

  /// حساب تجاري (patch_174: `profiles.is_business`).
  ///
  /// الحساب التجاري مالوش مكالمات ولا وسائط في واتساب، وبيتعرض له كارت
  /// بيانات في أول المحادثة بدل درج جهة الاتصال (ك-٤ في مرجع التصميم).
  final bool isBusiness;

  /// الاسم التجاري المعلن (فاضي = اسم العرض العادي).
  final String? businessName;

  /// الرقم العام للحساب بصيغة E.164 — بيتعرض في الكارت، ومنه بيتضاف
  /// لجهات الاتصال. null = الحساب مش ناشر رقم.
  final String? businessPhone;

  /// شارة التوثيق (إدارية — تريجر على السيرفر بيمنع العميل من تغييرها).
  ///
  /// المفتاح في قايمة الأعضاء اسمه `business_verified` مش `is_verified`:
  /// الـview بيتجنّب الاسم ده عشان ما يتلخبطش مع دالة `is_verified()`
  /// بتاعة تأكيد الإيميل. العمود في الجدول نفسه اسمه `is_verified` زي ما هو.
  final bool isVerified;

  /// الاسم اللي بيتعرض في الكارت: الاسم التجاري، وإلا اسم العرض، وإلا
  /// اليوزرنيم.
  String get businessDisplayName {
    final String business = (businessName ?? '').trim();
    if (business.isNotEmpty) return business;
    final String display = displayName.trim();
    if (display.isNotEmpty) return display;
    return username;
  }

  static String? _nonEmpty(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return value;
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'user_id': userId,
        'role': roleToString(role),
        'username': username,
        'display_name': displayName,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
        'last_read_seq': lastReadSeq,
        'last_delivered_seq': lastDeliveredSeq,
        if (isBusiness) 'is_business': true,
        if (businessName != null) 'business_name': businessName,
        if (businessPhone != null) 'business_phone': businessPhone,
        if (isVerified) 'business_verified': true,
      };

  factory ChatMemberInfo.fromMap(Map<String, dynamic> map) => ChatMemberInfo(
        userId: map['user_id'] as String,
        role: roleFromString(map['role'] as String?),
        username: (map['username'] as String?) ?? '',
        displayName: (map['display_name'] as String?) ?? '',
        avatarUrl: _nonEmpty(map['avatar_url']),
        lastReadSeq: (map['last_read_seq'] as num?)?.toInt() ?? 0,
        lastDeliveredSeq:
            (map['last_delivered_seq'] as num?)?.toInt() ?? 0,
        isBusiness: map['is_business'] == true,
        businessName: _nonEmpty(map['business_name']),
        businessPhone: _nonEmpty(map['business_phone']),
        isVerified: map['business_verified'] == true,
      );
}

/// صف من الـ view chat_list.
/// الاسم اللي بيظهر مكان أي حساب اتحذف.
const String deletedAccountLabel = 'حساب محذوف';

class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.type,
    required this.title,
    required this.members,
    required this.myRole,
    required this.seq,
    this.lastMessageText = '',
    this.lastMessageType,
    this.lastMessageAt,
    this.lastSenderId,
    this.myLastReadSeq = 0,
    this.unreadCount = 0,
    this.photoUrl,
    this.disappearingSeconds = 0,
    this.sendPermission,
    this.addPermission,
    this.isSaved = false,
    this.groupMinReadSeq,
  });

  final String id;
  final ChatType type;
  final String title;
  final List<ChatMemberInfo> members;
  final ChatRole myRole;
  final int seq;
  final String lastMessageText;

  /// نوع آخر رسالة (`image` / `file` / `voice` / `sticker` / `text`).
  /// منه بنعرف نكتب «صورة» في المعاينة لما المرفق ملوش تعليق؛ القايمة
  /// بتقراه من `last_message_type` في الـview، وnull معناها نسخة سيرفر
  /// قديمة فبنتعامل معاها كـ`text`.
  final String? lastMessageType;
  final DateTime? lastMessageAt;
  final String? lastSenderId;

  /// أقل `last_read_seq` بين الأعضاء **التانيين** — بيحسبها الـview نفسه.
  ///
  /// ليه مش من `members[].last_read_seq`: الـview بيرجّعها `null` في
  /// الجروبات بالعمد (عشان ما يتسرّبش مين قرأ إيه)، فحسابها في العميل كان
  /// بيرجّع صفر دايمًا → الجروب ما يقدرش يوصل لـ✓✓ أزرق أبدًا. الحقل ده
  /// موجود في `chat_list` من patch_003 ومحسوب على السيرفر: `min` لقراءات
  /// اللي مش أنا، وده بالظبط معنى «كل الأعضاء قرأوا». في الفردية نفس الحقل
  /// = قراءة الطرف التاني.
  ///
  /// `null` = نسخة سيرفر قديمة/صف مبني محليًا، فبنرجع نحسبها من الأعضاء.
  final int? groupMinReadSeq;

  /// آخر رسالة أنا قرأتها في المحادثة دي.
  final int myLastReadSeq;

  /// علامة آخر رسالة بالنسبة للمستخدم [meId].
  ///
  /// البيانات كلها موجودة في `chat_list` من غير أي عمود جديد:
  /// `last_sender_id` (هل آخر رسالة منّي؟)، `seq` (آخر seq في المحادثة)،
  /// و`group_min_read_seq` (أقل قراءة عند الأعضاء التانيين). في الجروب
  /// الرسالة بتتقري لما **الكل** يقراها — وده بالظبط معنى `min`.
  ///
  /// [pending]: الرسالة المعروضة لسه في طابور الإرسال (مش وصلت السيرفر)
  /// → ساعة ⏱ زي واتساب. [previewSenderId]: مرسل الرسالة **المعروضة**؛
  /// الرسالة المستنية مش في صف السيرفر بعد، فبنجيب مرسلها من الكاش المحلي.
  ///
  /// `last_delivered_seq` مش في الـview، فحالة «اتوصلت» الرمادية بتيجي من
  /// `fillDeliveredSeqs` (قراءة واحدة من `chat_members` بعد أول فريم).
  ChatLastMessageTick lastMessageTickFor(
    String meId, {
    bool pending = false,
    String? previewSenderId,
  }) {
    final String? sender = previewSenderId ?? lastSenderId;
    if (sender == null || sender.isEmpty || sender != meId) {
      return ChatLastMessageTick.none;
    }
    if (pending) return ChatLastMessageTick.pending;
    if (seq <= 0) return ChatLastMessageTick.none;
    // أقل قراءة عند اللي مش أنا: من الـview، وبندوّر على الأعضاء كاحتياطي
    // لو الصف مبني محليًا (أو نسخة سيرفر قديمة من غير العمود).
    int? othersMin = groupMinReadSeq;
    if (othersMin == null) {
      for (final ChatMemberInfo member in members) {
        if (member.userId == meId) continue;
        final int read = member.lastReadSeq;
        othersMin = othersMin == null || read < othersMin ? read : othersMin;
      }
    }
    if (othersMin != null && othersMin >= seq) {
      return ChatLastMessageTick.read;
    }
    // ✓✓ رمادي: وصل لجهاز الطرف التاني ومحدش قراها لسه. `lastDeliveredSeq`
    // بيبقى ٠ قبل patch_205، فالحالة دي مش هتظهر غير بعد تطبيقه.
    int? othersDeliveredMin;
    for (final ChatMemberInfo member in members) {
      if (member.userId == meId) continue;
      final int delivered = member.lastDeliveredSeq;
      othersDeliveredMin = othersDeliveredMin == null || delivered < othersDeliveredMin
          ? delivered
          : othersDeliveredMin;
    }
    if (othersDeliveredMin != null && othersDeliveredMin >= seq) {
      return ChatLastMessageTick.delivered;
    }
    return ChatLastMessageTick.sent;
  }

  /// عدد غير المقروء — جاي محسوب من السيرفر (seq المحادثة ناقص آخر قراءة).
  final int unreadCount;

  /// مسار صورة المجموعة جوه الباكت (مش لينك) — بيتحوّل للينك موقّع عند العرض.
  final String? photoUrl;

  /// إعداد الرسائل المختفية في المحادثة: 0 / 86400 / 604800 / 7776000.
  final int disappearingSeconds;

  /// مين يقدر يبعت في المجموعة: `all` (كل المشاركين) أو `admins`
  /// (المشرفين بس). جاي من `chats.send_permission` عن طريق عمود في
  /// `chat_list` (patch_137).
  ///
  /// **null معناها إن العمود لسه مش على السيرفر** (الترحيل ما اتطبّقش)،
  /// مش «كل المشاركين»: عشان كده صف «من يقدر يبعت» بيختفي خالص بدل ما
  /// يعرض إعداد مش موجود أصلًا.
  final String? sendPermission;

  /// مين يقدر يضيف أعضاء للمجموعة: `all` أو `admins` (patch_143).
  /// `null` = العمود مش على السيرفر، فالصف بيختفي.
  final String? addPermission;

  /// المحادثة دي «الرسائل المحفوظة»؟ جاي من `chats.is_saved` (patch_188).
  ///
  /// قبل كده كان التفريق بمقارنة العنوان (`SavedChat.isSaved`)، والعنوان
  /// مش إشارة موثوقة: أي حد يقدر يسمي جروب «الرسائل المحفوظة».
  /// `false` معناها إما مش محفوظات أو النسخة على السيرفر لسه من غير العمود.
  final bool isSaved;

  /// الإعداد ده متاح على السيرفر؟
  bool get hasAddPermission => addPermission != null;

  /// كل المشاركين يقدروا يضيفوا؟
  bool get anyoneCanAdd => addPermission == ChatSendPermission.all;

  /// الإعداد ده متاح على السيرفر؟
  bool get hasSendPermission => sendPermission != null;

  /// المشرفين بس اللي بيبعتوا في المجموعة دي؟
  bool get adminsOnlyMessages =>
      isGroup && sendPermission == ChatSendPermission.admins;

  /// أنا مشرف في المجموعة دي؟
  bool get iAmGroupAdmin => isAdmin;

  /// أقدر أبعت رسالة في المحادثة دي دلوقتي؟ (قارئ = لأ، ومجموعة
  /// «المشرفين بس» وأنا مش مشرف = لأ)
  bool get canSendHere =>
      canWrite && !(adminsOnlyMessages && !isAdmin);

  /// الرسائل بتختفي في المحادثة دي؟
  bool get disappearing => disappearingSeconds > 0;

  bool get isGroup => type == ChatType.group;

  /// نسخة معدّلة من الصف من غير رجوع للسيرفر: القايمة بتحدّث
  /// «مقروء» أو «مكتوم» في مكانها بدل ما تعيد تحميل كل حاجة.
  ChatSummary copyWith({
    List<ChatMemberInfo>? members,
    String? title,
    int? seq,
    String? lastMessageText,
    String? lastMessageType,
    DateTime? lastMessageAt,
    int? myLastReadSeq,
    int? unreadCount,
    String? photoUrl,
    int? disappearingSeconds,
    String? sendPermission,
    String? addPermission,
    int? groupMinReadSeq,
  }) => ChatSummary(
        id: id,
        type: type,
        title: title ?? this.title,
        members: members ?? this.members,
        myRole: myRole,
        seq: seq ?? this.seq,
        lastMessageText: lastMessageText ?? this.lastMessageText,
        lastMessageType: lastMessageType ?? this.lastMessageType,
        lastMessageAt: lastMessageAt ?? this.lastMessageAt,
        lastSenderId: lastSenderId,
        myLastReadSeq: myLastReadSeq ?? this.myLastReadSeq,
        unreadCount: unreadCount ?? this.unreadCount,
        photoUrl: photoUrl ?? this.photoUrl,
        disappearingSeconds: disappearingSeconds ?? this.disappearingSeconds,
        sendPermission: sendPermission ?? this.sendPermission,
        addPermission: addPermission ?? this.addPermission,
        isSaved: isSaved,
        groupMinReadSeq: groupMinReadSeq ?? this.groupMinReadSeq,
      );

  /// يدمج تقدّم الإيصالات (قراءة/تسليم) من نسخة أقدم للصف نفسه.
  ///
  /// ليه: صف القايمة بيتقرا من السيرفر تاني مع كل إشارة، والـview مش
  /// بيضمن `last_delivered_seq` (محتاج patch_205). من غير الدمج، ✓✓
  /// الرمادية اللي `fillDeliveredSeqs` جابها بتتمسح مع أول تحديث للصف،
  /// والعلامة ترجع ✓ عادية. السقوف دي بتزيد بس، فبناخد الأكبر — إلا لو
  /// `seq` المحادثة رجع لورا (تنضيف رسايل بيرجّعه، وpatch_210 بيظبط
  /// السقوف معاه) فساعتها الصف الجديد هو الصح.
  ChatSummary withReceiptProgressFrom(ChatSummary previous) {
    if (previous.seq > seq) return this;
    final Map<String, ChatMemberInfo> before = <String, ChatMemberInfo>{
      for (final ChatMemberInfo m in previous.members) m.userId: m,
    };
    bool changed = false;
    final List<ChatMemberInfo> merged = <ChatMemberInfo>[];
    for (final ChatMemberInfo m in members) {
      final ChatMemberInfo? old = before[m.userId];
      if (old == null ||
          (old.lastDeliveredSeq <= m.lastDeliveredSeq &&
              old.lastReadSeq <= m.lastReadSeq)) {
        merged.add(m);
        continue;
      }
      changed = true;
      merged.add(ChatMemberInfo.fromMap(<String, dynamic>{
        ...m.toMap(),
        'last_read_seq':
            m.lastReadSeq > old.lastReadSeq ? m.lastReadSeq : old.lastReadSeq,
        'last_delivered_seq': m.lastDeliveredSeq > old.lastDeliveredSeq
            ? m.lastDeliveredSeq
            : old.lastDeliveredSeq,
      }));
    }
    return changed ? copyWith(members: merged) : this;
  }

  bool get canWrite => myRole != ChatRole.reader;
  bool get isAdmin => myRole == ChatRole.owner || myRole == ChatRole.admin;

  List<String> get memberIds => members.map((m) => m.userId).toList();

  ChatMemberInfo? memberById(String uid) {
    for (final m in members) {
      if (m.userId == uid) return m;
    }
    return null;
  }

  /// صاحب المحادثة في الفردية (الطرف التاني)، أو null لو مش موجود.
  String? otherUid(String myUid) {
    if (type == ChatType.group) return null;
    for (final m in members) {
      if (m.userId != myUid) return m.userId;
    }
    return null;
  }

  /// صورة العضو (مسار تخزين) أو null.
  String? avatarOf(String uid) => memberById(uid)?.avatarUrl;

  /// صورة الطرف التاني في محادثة فردية.
  String? otherAvatar(String myUid) {
    final uid = otherUid(myUid);
    if (uid == null) return null;
    return avatarOf(uid);
  }

  /// اسم العضو، ولو مش موجود نرجّع uid.
  /// اسم عضو. الحساب المحذوف مالوش بروفايل أصلاً (sender_id بقى null)،
  /// فبدل ما نعرض uuid أو نقع، بنقول "حساب محذوف".
  String nameOf(String uid) {
    if (uid.isEmpty) return deletedAccountLabel;
    final m = memberById(uid);
    if (m == null) return deletedAccountLabel;
    final name = m.displayName.isNotEmpty ? m.displayName : m.username;
    return name.isEmpty ? deletedAccountLabel : name;
  }

  /// عنوان المحادثة من وجهة نظر المستخدم الحالي.
  String titleFor(String myUid) {
    if (type == ChatType.group) {
      return title.isEmpty ? 'مجموعة' : title;
    }
    for (final m in members) {
      if (m.userId != myUid) {
        final name = m.displayName.isNotEmpty ? m.displayName : m.username;
        return name.isEmpty ? deletedAccountLabel : name;
      }
    }
    // محادثة فردية من غير الطرف التاني = حسابه اتحذف
    return title.isEmpty ? deletedAccountLabel : title;
  }

  /// بنستخدمها لكاش القايمة على الجهاز (فتح التطبيق من غير نت).
  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'type': type == ChatType.group ? 'group' : 'direct',
        'title': title,
        'members': members.map((m) => m.toMap()).toList(),
        'my_role': roleToString(myRole),
        'seq': seq,
        'last_message_text': lastMessageText,
        if (lastMessageType != null) 'last_message_type': lastMessageType,
        if (lastMessageAt != null)
          'last_message_at': lastMessageAt!.toUtc().toIso8601String(),
        if (lastSenderId != null) 'last_sender_id': lastSenderId,
        'my_last_read_seq': myLastReadSeq,
        'disappearing_seconds': disappearingSeconds,
        'unread_count': unreadCount,
        if (photoUrl != null) 'photo_url': photoUrl,
        if (sendPermission != null) 'send_permission': sendPermission,
        if (addPermission != null) 'add_permission': addPermission,
        if (groupMinReadSeq != null) 'group_min_read_seq': groupMinReadSeq,
      };

  factory ChatSummary.fromMap(Map<String, dynamic> map) {
    final rawMembers = map['members'];
    final members = <ChatMemberInfo>[];
    if (rawMembers is List) {
      for (final item in rawMembers) {
        if (item is Map) {
          members.add(ChatMemberInfo.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }
    final lastAt = map['last_message_at'];
    return ChatSummary(
      id: map['id'] as String,
      type: (map['type'] as String?) == 'group' ? ChatType.group : ChatType.direct,
      title: (map['title'] as String?) ?? '',
      members: members,
      myRole: roleFromString(map['my_role'] as String?),
      seq: (map['seq'] as num?)?.toInt() ?? 0,
      lastMessageText: (map['last_message_text'] as String?) ?? '',
      lastMessageType: map['last_message_type'] as String?,
      lastMessageAt: lastAt is String ? DateTime.tryParse(lastAt)?.toLocal() : null,
      myLastReadSeq: (map['my_last_read_seq'] as num?)?.toInt() ?? 0,
      unreadCount: (map['unread_count'] as num?)?.toInt() ?? 0,
      photoUrl: map['photo_url'] as String?,
      lastSenderId: map['last_sender_id'] as String?,
      disappearingSeconds: (map['disappearing_seconds'] as num?)?.toInt() ?? 0,
      sendPermission: map['send_permission'] as String?,
      addPermission: map['add_permission'] as String?,
      isSaved: map['is_saved'] == true,
      groupMinReadSeq: (map['group_min_read_seq'] as num?)?.toInt(),
    );
  }
}


/// حالة الكتم والتثبيت والأرشفة لمحادثة، من my_chat_flags().
class ChatFlags {
  const ChatFlags({
    this.mutedUntil,
    this.pinnedAt,
    this.wallpaper,
    this.archivedAt,
  });

  final DateTime? mutedUntil;
  final DateTime? pinnedAt;

  /// خلفية المحادثة زي ما جاية من السيرفر (null = الافتراضي).
  final Map<String, dynamic>? wallpaper;

  /// وقت الأرشفة (null = مش مؤرشفة). الأرشفة شخصية: بتخصني أنا بس.
  final DateTime? archivedAt;

  bool get muted {
    final until = mutedUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  bool get pinned => pinnedAt != null;

  bool get archived => archivedAt != null;

  factory ChatFlags.fromMap(Map<String, dynamic> map) => ChatFlags(
        mutedUntil: map['muted_until'] is String
            ? DateTime.tryParse(map['muted_until'] as String)?.toLocal()
            : null,
        pinnedAt: map['pinned_at'] is String
            ? DateTime.tryParse(map['pinned_at'] as String)?.toLocal()
            : null,
        wallpaper: map['wallpaper'] is Map
            ? Map<String, dynamic>.from(map['wallpaper'] as Map)
            : null,
        archivedAt: map['archived_at'] is String
            ? DateTime.tryParse(map['archived_at'] as String)?.toLocal()
            : null,
      );
}

/// علامة آخر رسالة في صف القايمة — زي واتساب.
///
/// [none]: آخر رسالة مش منّي (أو مفيش رسالة) → مفيش علامة خالص.
/// [sent]: اتبعتت للسيرفر.
/// [delivered]: وصلت جهاز الطرف التاني (الجروب: الكل) ومحدش قراها.
/// [read]: الطرف التاني قراها (في الجروب: كل الأعضاء التانيين).
/// [pending]: لسه في طابور الإرسال (ساعة ⏱) — أول حالة في واتساب.
enum ChatLastMessageTick { none, sent, delivered, read, pending }

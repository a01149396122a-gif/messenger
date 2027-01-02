import 'dart:convert';
import '../../design/numerals.dart';

/// حالة واحدة (ستوري ٢٤ ساعة).
///
/// النوعين اللي التطبيق بينشرهم:
///   * `text`  — نص على خلفية لونية ([text] + [backgroundColor]).
///   * `image` — صورة في باكت الميديا ([mediaPath]) مع تعليق اختياري ([caption]).
///
/// الحالة بتتقري من صف `public.statuses`، والانتهاء محسوب في الداتابيز
/// ([expiresAt]) — العميل بيفلتر بيه كمان عشان الشريط ما يعرضش حاجة ميتة
/// حتى قبل ما التنظيف يمسحها.
class StatusItem {
  const StatusItem({
    required this.id,
    required this.userId,
    required this.kind,
    required this.createdAt,
    required this.expiresAt,
    this.text,
    this.caption,
    this.backgroundColor,
    this.mediaPath,
    this.mediaWidth,
    this.mediaHeight,
    this.durationMs,
  });

  final String id;
  final String userId;

  /// `text` أو `image` أو `video`.
  final String kind;

  final String? text;
  final String? caption;

  /// لون خلفية الحالة النصية كـ ARGB (0xAARRGGBB).
  final int? backgroundColor;

  /// مسار الصورة جوه باكت chat-media (`status/<uid>/<file>`).
  final String? mediaPath;

  final int? mediaWidth;
  final int? mediaHeight;

  /// مدة الفيديو بالملي ثانية (0..90000، مطابق لقيد الداتابيز في patch_185).
  final int? durationMs;

  final DateTime createdAt;
  final DateTime expiresAt;

  bool get isText => kind == 'text';
  bool get isImage => kind == 'image';
  bool get isVideo => kind == 'video';

  /// النص المعروض: نص الحالة، أو تعليق الصورة.
  String get displayText {
    final value = isText ? text : caption;
    return (value ?? '').trim();
  }

  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);

  /// الوقت المتبقي قبل الانتهاء (مش سالب).
  Duration remainingAt(DateTime now) {
    final left = expiresAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  factory StatusItem.fromMap(Map<String, dynamic> map) {
    return StatusItem(
      id: (map['id'] ?? '') as String,
      userId: (map['user_id'] ?? '') as String,
      kind: (map['kind'] as String?) ?? 'text',
      text: map['text_content'] as String?,
      caption: map['caption'] as String?,
      backgroundColor: (map['background_color'] as num?)?.toInt(),
      mediaPath: map['media_path'] as String?,
      mediaWidth: (map['media_width'] as num?)?.toInt(),
      durationMs: (map['duration_ms'] as num?)?.toInt(),
      mediaHeight: (map['media_height'] as num?)?.toInt(),
      createdAt: _time(map['created_at']) ?? DateTime.now(),
      expiresAt: _time(map['expires_at']) ??
          (DateTime.now().add(const Duration(
              hours: 24))), // design-lint: ok (مؤقت أو مهلة، مش حركة)
    );
  }

  static DateTime? _time(Object? value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }
}

/// الإمبوجي المسموح للتفاعل مع الحالة — ستة زي واتساب.
const List<String> statusReactionEmojis = <String>[
  '❤️',
  '😂',
  '😮',
  '😢',
  '🙏',
  '👍',
];

/// تفاعلات حالة واحدة: إمبوجي → عدد، وإمبوجي بتاعي، ومين حط كل واحد.
///
/// صاحب الحالة هو اللي بيشوف الملخص ده (السياسة في الداتابيز بتسمح له
/// بس)، فالشاشة بتعرض جنب كل إمبوجي عدد اللي حطوه وأسماءهم.
class StatusReactions {
  const StatusReactions({
    this.counts = const <String, int>{},
    this.mine,
    this.reactors = const <String, List<String>>{},
  });

  static const StatusReactions empty = StatusReactions();

  /// إمبوجي → عدد.
  final Map<String, int> counts;

  /// الإمبوجي اللي أنا حاطه على الحالة دي (واحد بس).
  final String? mine;

  /// إمبوجي → ids اللي حاطينه.
  final Map<String, List<String>> reactors;

  bool get isEmpty => counts.isEmpty;

  int get total => counts.values.fold<int>(0, (sum, value) => sum + value);

  List<String> reactorsFor(String emoji) => reactors[emoji] ?? const <String>[];

  /// نفس الملخص بعد ما أنا بدّلت تفاعلي — بيتحسب محليًا عشان الشاشة
  /// تتحدّث في نفس اللحظة بدل ما تستنى إعادة القراءة.
  StatusReactions withMine(String? emoji, String myId) {
    final nextCounts = Map<String, int>.from(counts);
    final nextReactors = <String, List<String>>{
      for (final entry in reactors.entries)
        entry.key: List<String>.from(entry.value),
    };
    final previous = mine;
    if (previous != null) {
      final list = nextReactors[previous] ?? <String>[];
      list.remove(myId);
      if (list.isEmpty) nextReactors.remove(previous);
      final count = (nextCounts[previous] ?? 1) - 1;
      if (count <= 0) {
        nextCounts.remove(previous);
      } else {
        nextCounts[previous] = count;
      }
    }
    if (emoji != null) {
      nextCounts[emoji] = (nextCounts[emoji] ?? 0) + 1;
      nextReactors.putIfAbsent(emoji, () => <String>[]).add(myId);
    }
    return StatusReactions(
      counts: nextCounts,
      mine: emoji,
      reactors: nextReactors,
    );
  }
}

/// صاحب الحالة: الاسم والصورة اللي بيتعرضوا في الشريط والعارض.
class StatusAuthor {
  const StatusAuthor({
    required this.id,
    required this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String displayName;
  final String? avatarUrl;

  /// أول حرف للصورة الافتراضية.
  String get initial {
    final name = displayName.trim();
    return name.isEmpty ? '?' : name.substring(0, 1);
  }

  factory StatusAuthor.fromMap(Map<String, dynamic> map) => StatusAuthor(
        id: (map['id'] ?? '') as String,
        displayName: (map['display_name'] as String?) ?? '',
        avatarUrl: map['avatar_url'] as String?,
      );
}

/// كل حالات شخص واحد بالترتيب الزمني (الأقدم الأول)، ومعاها حالة القراءة.
class StatusGroup {
  const StatusGroup({
    required this.author,
    required this.items,
    required this.seenIds,
  });

  final StatusAuthor author;

  /// حالات غير منتهية، الأقدم الأول — العارض بيمشي عليها بالترتيب ده.
  final List<StatusItem> items;

  /// ids الحالات اللي أنا شفتها من المجموعة دي.
  final Set<String> seenIds;

  int get unseenCount =>
      items.where((item) => !seenIds.contains(item.id)).length;

  bool get hasUnseen => unseenCount > 0;

  DateTime get latestAt => items.isEmpty
      ? DateTime.fromMillisecondsSinceEpoch(0)
      : items.last.createdAt;

  StatusItem? get firstUnseen {
    for (final item in items) {
      if (!seenIds.contains(item.id)) return item;
    }
    return items.isEmpty ? null : items.first;
  }

  StatusGroup copyWith({Set<String>? seenIds}) => StatusGroup(
        author: author,
        items: items,
        seenIds: seenIds ?? this.seenIds,
      );
}

/// واحد شاف الحالة (بيتعرض لصاحب الحالة بس).
class StatusViewer {
  const StatusViewer({
    required this.userId,
    required this.displayName,
    required this.viewedAt,
  });

  final String userId;
  final String displayName;
  final DateTime viewedAt;
}

/// تجميع الحالات في مجموعات شخص واحد لكل مجموعة.
///
/// دالة نقية (بدون شبكة ولا ودجت) عشان الاختبارات تغطي الترتيب والفلترة
/// من غير ما تشغّل التطبيق: المنتهي بيتشال، حالاتي بترجع في مجموعة لوحدها
/// ([mine])، والباقي مرتبين: اللي فيه غير مقروء الأول، وبعدين الأحدث.
({
  StatusGroup? mine,
  List<StatusGroup> others,
}) buildStatusGroups({
  required List<StatusItem> items,
  required Map<String, StatusAuthor> authors,
  required Set<String> mySeenIds,
  required String meId,
  required DateTime now,
}) {
  // ساعة الجهاز مش مصدر الحقيقة: RLS على `statuses` بتفلتر المنتهي بساعة
  // السيرفر لكل الناس **إلا صاحب الحالة** (بيشوف حالته مهما كان). يعني أي
  // صف رجع لينا سليم من ناحية السيرفر، والفلتر المحلي ده للتفريق بين حالة
  // صاحبها لسه شغالة وحالة خلصت. لو ساعة الجهاز متقدّمة (جهاز QA مضبوط على
  // تاريخ غلط، أو مستخدم غيّر الساعة)، الفلتر بيرمي **حالاته هو** — وده اللي
  // كان بيخلي «حالتي» من غير حلقة ومفيش مقاطع، وضغطها يفتح النشر.
  //
  // أحدث `created_at` في القايمة جاي من السيرفر وعمره ما يكون في المستقبل
  // بالنسبة له، فبنستخدمه كسقف: لو ساعة الجهاز عدّت السقف بفارق كبير،
  // بنقارن بسقف السيرفر بدلها.
  final effectiveNow = serverAnchoredNow(items, now);

  final byAuthor = <String, List<StatusItem>>{};
  for (final item in items) {
    if (item.isExpiredAt(effectiveNow)) continue;
    byAuthor.putIfAbsent(item.userId, () => <StatusItem>[]).add(item);
  }

  StatusGroup? mine;
  final others = <StatusGroup>[];

  for (final entry in byAuthor.entries) {
    final list = entry.value
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final author = authors[entry.key] ??
        StatusAuthor(id: entry.key, displayName: entry.key);
    final group = StatusGroup(
      author: author,
      items: list,
      seenIds: entry.key == meId ? <String>{} : mySeenIds,
    );
    if (entry.key == meId) {
      mine = group;
    } else {
      others.add(group);
    }
  }

  others.sort((a, b) {
    if (a.hasUnseen != b.hasUnseen) return a.hasUnseen ? -1 : 1;
    return b.latestAt.compareTo(a.latestAt);
  });

  return (mine: mine, others: others);
}

/// الوقت اللي نفلتر بيه الحالات: ساعة الجهاز، بس متقفلة عند أحدث
/// `created_at` اللي جاي من السيرفر لو الجهاز سابق بأكتر من [skewTolerance].
///
/// الفكرة: `created_at` مستحيل يكون في المستقبل بالنسبة لساعة السيرفر، فأعلى
/// قيمة في القايمة هي حد أدنى موثوق لـ«دلوقتي» عند السيرفر. جهاز ساعته
/// مقدّمة أيام كان بيرمي حالات سارية (ومعاها حالات صاحب الحالة نفسه).
DateTime serverAnchoredNow(List<StatusItem> items, DateTime deviceNow) {
  DateTime? newest;
  for (final item in items) {
    if (newest == null || item.createdAt.isAfter(newest)) {
      newest = item.createdAt;
    }
  }
  if (newest == null) return deviceNow;
  final DateTime anchor = newest.toLocal();
  // القفل كان بيتفعّل بمجرد ما الجهاز يسبق أحدث صف بـ٥ دقايق — وده بيحصل
  // دايمًا (الصف بيتعمل في الماضي)، فالنتيجة إن «دلوقتي» كانت بتبقى **لحظة
  // إنشاء أحدث صف** في كل الحالات تقريبًا. معناها إن حالة عمرها ٣٠ ساعة
  // (خلصت من ٦ ساعات) بتتقارن بوقت إنشائها وتطلع «لسه شغالة» — والشريط
  // بيعرض حالة منتهية.
  //
  // الفرق بين «جهاز ساعته مقدّمة» و«الحالة خلصت فعلًا» هو المدى: الحالة
  // بتعيش [maxStatusAge]، فلو ساعة الجهاز عدّت انتهاء أحدث حالة بمدة أكبر
  // من عمر الحالة نفسه، يبقى الجهاز سابق أكيد (مستحيل تكون فيه حالة سارية
  // في الوقت ده) وبنقفل عند لحظة الإنشاء. غير كده ساعة الجهاز هي الصح.
  final DateTime ceiling = anchor.add(maxStatusAge).add(maxStatusAge);
  if (deviceNow.isAfter(ceiling)) return anchor;
  return deviceNow;
}

/// عمر الحالة: ٢٤ ساعة من إنشائها (نفس الافتراضي في [StatusItem.fromMap]).
const Duration maxStatusAge =
    Duration(hours: 24); // design-lint: ok (عمر حالة، مش حركة)

/// أكبر فارق مقبول بين ساعة الجهاز وأحدث صف جاي من السيرفر قبل ما نعتبر
/// ساعة الجهاز متقدّمة.
const Duration skewTolerance =
    Duration(minutes: 5); // design-lint: ok (حدّ انحراف ساعة، مش حركة)

/// «قبل ٣ ساعات» — وصف مختصر لعمر الحالة.
String statusAgeLabel(DateTime createdAt, DateTime now) {
  final diff = now.difference(createdAt);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'قبل ${Ar.number(diff.inMinutes)} د';
  if (diff.inHours < 24) return 'قبل ${Ar.number(diff.inHours)} س';
  return 'قبل ${Ar.number(diff.inDays)} يوم';
}

/// ألوان صور الحالات اللي مالهاش صورة: ثابتة لكل اسم، مش عشوائية.
///
/// نفس الاسم بيدي نفس اللون في كل جهاز وكل مرة، عشان الناس تتعرف من اللون.
const List<int> statusAvatarPalette = <int>[
  0xFF2E5AAC, // أزرق
  0xFF1F7A5C, // أخضر مزرق
  0xFF6B3FA0, // بنفسجي
  0xFF9C3B5A, // عنابي
  0xFFB4651E, // برتقالي غامق
  0xFF2C6E8F, // أزرق بحري
  0xFF4A6B2A, // زيتي
  0xFF3F4C6B, // رمادي مزرق
];

/// لون صورة [seed] (الاسم أو الـ id) كقيمة ARGB.
int statusAvatarColorValue(String seed) {
  final key = seed.trim().isEmpty ? '?' : seed.trim();
  // FNV-1a على بايتات الاسم كامل (مش أول حرف)، وبعدها خطوة خلط (murmur finalizer)
  // عشان أسماء قريبة ما تطلعش على نفس اللون.
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(key)) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  hash ^= hash >> 16;
  hash = (hash * 0x85ebca6b) & 0x7fffffff;
  hash ^= hash >> 13;
  return statusAvatarPalette[hash % statusAvatarPalette.length];
}

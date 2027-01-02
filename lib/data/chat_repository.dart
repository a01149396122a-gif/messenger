import 'dart:math';

import '../domain/models/app_user.dart';
import '../domain/models/avatar_update.dart';
import 'contact_match_service.dart';
import '../domain/models/business_profile.dart';
import '../domain/models/chat_summary.dart';
import 'message_delivery.dart';
import '../domain/models/message.dart';
import '../domain/models/linked_device.dart';
import '../domain/models/poll.dart';
import '../domain/models/privacy_settings.dart';
import '../domain/models/profile_card.dart';

/// ملخص ردود الفعل على رسالة واحدة.
class ReactionSummary {
  const ReactionSummary({
    this.counts = const <String, int>{},
    this.mine,
    this.reactors = const <String, List<String>>{},
  });

  /// إمبوجي → عدد.
  final Map<String, int> counts;

  /// الإمبوجي اللي أنا حاطه (واحد بس).
  final String? mine;

  /// إمبوجي → ids اللي حاطينه.
  ///
  /// بتيجي مع نفس استعلام العدّاد، عشان سؤال "مين عمل التفاعل ده"
  /// ما يحتاجش طلب تاني للداتابيز.
  final Map<String, List<String>> reactors;

  bool get isEmpty => counts.isEmpty;

  /// اللي حاطين الإمبوجي ده بالترتيب اللي رجع من السيرفر.
  List<String> reactorsFor(String emoji) =>
      reactors[emoji] ?? const <String>[];
}

/// نوع العنصر في معرض وسائط المحادثة.
///
/// الخمسة دول نفس تبويبات المعرض: صور، فيديو، ملفات، روابط، صوت.
enum GalleryKind { image, video, file, link, voice, sticker }

/// صفحة واحدة من عناصر المعرض.
///
/// [total] عدد العناصر الكلي على السيرفر (مش المحمّل)، عشان العدّاد في
/// التبويب يبان صح من أول لحظة؛ [hasMore] معناها فيه صفحة تانية بعد دي.
class GalleryPage {
  const GalleryPage({
    this.items = const <ChatMessage>[],
    this.total = 0,
  });

  final List<ChatMessage> items;
  final int total;

  bool get hasMore => items.length < total;
}

/// نتيجة بحث في كل المحادثات (من الدالة الحية search_messages).
class MessageSearchHit {
  const MessageSearchHit({
    required this.messageId,
    required this.chatId,
    required this.chatTitle,
    required this.senderId,
    required this.senderName,
    required this.snippet,
    required this.createdAt,
  });

  final String messageId;
  final String chatId;
  final String chatTitle;

  /// فاضي لو الحساب اتحذف.
  final String senderId;
  final String senderName;
  final String snippet;
  final DateTime createdAt;

  factory MessageSearchHit.fromMap(Map<String, dynamic> map) => MessageSearchHit(
        messageId: (map['message_id'] ?? '') as String,
        chatId: (map['chat_id'] ?? '') as String,
        chatTitle: (map['chat_title'] as String?) ?? '',
        senderId: (map['sender_id'] as String?) ?? '',
        senderName: (map['sender_name'] as String?) ?? '',
        snippet: (map['snippet'] as String?) ?? '',
        createdAt:
            DateTime.tryParse((map['created_at'] as String?) ?? '')?.toLocal() ??
                DateTime.now(),
      );
}

/// معاينة رسالة واحدة للإشعار: من غير ما نجيب المحادثة كلها.
class MessagePreview {
  const MessagePreview({
    required this.chatId,
    required this.senderName,
    required this.preview,
  });

  final String chatId;
  final String senderName;
  final String preview;
}

/// بيترمي على الشاشة لما المستخدم يتشال من محادثة وهو فاتحها.
class ChatAccessRevoked implements Exception {
  const ChatAccessRevoked();
}

/// حضور لحظي («متصل الآن») لمحادثة واحدة.
///
/// الواجهة دي بتخلي الشاشة تشتغل بالحضور من غير ما تعرف Supabase:
/// [SupabaseChatRepository] بيرجّع القناة الحقيقية، والريبو الوهمي في
/// الاختبارات بيرجّع نسخة بتتحكم فيها من الاختبار.
abstract class ChatPresence {
  /// الأرقام اللي متصلة دلوقتي في المحادثة دي. كل حدث بيبعت المجموعة
  /// كاملة، مش فرق.
  Stream<Set<String>> get online;

  /// نسخة قراءة من الحالة الحالية — للرسم الأول قبل أي حدث.
  Set<String> get onlineUserIds;

  /// هل المستخدم ده متصل دلوقتي؟
  bool isOnline(String uid);

  /// بتفتح القناة وتعلن الحضور. آمنة تتنادى أكتر من مرة.
  Future<void> open();

  /// إعلان حضورنا في المحادثة دي. بيتقفل لما الطرف التاني مايشوفش حضورنا
  /// (حظر في أي اتجاه) — مش منطقي نبعت وجودنا لحد مايشوفهوش.
  /// التنفيذ الافتراضي مفيش: بديل الاختبارات ما بيعملش حاجة.
  void setAnnounce(bool announce) {}

  /// بتشيل الحضور وتقفل القناة. لازم تتنادى في dispose.
  Future<void> close();
}

/// كل الوصول للبيانات بيعدّي من هنا.
/// الشاشات مبتعرفش Supabase خالص — عشان تقدر تبدّل الطبقة دي لو حبيت.
abstract class ChatRepository {
  // ---------- بروفايل ----------
  Future<AppUser?> getProfile(String uid);
  Future<AppUser?> findByUsername(String username);
  Future<bool> isUsernameFree(String username);
  /// تثبيت اسم المستخدم لأول مرة (الصف نفسه بيتعمل تلقائي عند التسجيل).
  Future<void> claimUsername({required String username, required String displayName});

  /// آخر مرة اتغيّر فيها اسم المستخدم (`null` = ما اتغيرش من أول مرة).
  /// الواجهة بتستخدمها تعرض للمستخدم فاضل قد إيه قبل ما يحاول.
  Future<DateTime?> usernameChangedAt();

  /// تغيير اسم المستخدم. السيرفر هو اللي بيفرض الصيغة والتفرّد وقاعدة
  /// «مرة كل أسبوعين» ويرمي رسالة عربية واضحة لو مش مسموح.
  Future<void> changeUsername(String username);

  /// بيستخدم كود دعوة للحساب الحالي. بيرجع true لو الحساب بقى مسموح.
  Future<bool> redeemInvite(String code);

  /// بيحط بصمة رقم الموبايل بتاعي (SHA-256 لصيغة E.164).
  Future<void> setMyPhoneHash(String hash);

  /// بيشيل بصمة رقمي.
  Future<void> clearMyPhoneHash();

  /// هل رقمي مربوط؟ البصمة نفسها مش بتوصل للعميل خلاص (patch_019)،
  /// فالواجهة بتسأل السيرفر على الحالة بس.
  Future<bool> myPhoneLinked();

  /// بيطابق بصمات دفتر التليفونات ويرجّع اللي عندهم حساب.
  Future<List<ContactMatch>> matchContacts(List<String> hashes);

  /// بيعمل كود دعوة جديد ويرجّع الكود.
  Future<String> createInvite({int maxUses = 1, int expiresInDays = 14});
  Future<void> updateDisplayName(String uid, String displayName);

  /// مسار صورة البروفايل من `profiles_public` (أو null لو مفيش صورة).
  ///
  /// المسار هو مسار التخزين (`avatar/<uid>/<file>`)، مش لينك: اللينك
  /// بيتجاب من [MediaCache] وقت العرض وبيموت بعد ١٥ دقيقة.
  Future<String?> publicAvatarPath(String uid);

  /// بيحفظ صورة بروفايلي (أو بيشيلها بـ null). بيرجع بعد ما الصف يتحدّث.
  Future<void> updateAvatarPath(String? path);

  /// تغييرات صور البروفايلات وصور الجروبات (realtime).
  ///
  /// بيتنادى مرة واحدة عند بدء التطبيق؛ اللي بيستهلكه [AvatarStore].
  Stream<AvatarUpdate> watchAvatarUpdates();
  Future<void> saveDeviceToken({
    required String userId,
    required String token,
    bool supportsInlineReply = false,
    String? deviceId,
    String? deviceName,
    /// وضع التنبيه المختار على الجهاز (patch_215): loud/silent/faded/off.
    /// `null` = مايتغيّرش المحفوظ (عميل قديم).
    String? alertMode,
  });

  /// بيمسح توكن الجهاز — بنادي عليها وقت تسجيل الخروج.
  Future<void> unregisterDeviceToken({required String token});

  /// أجهزة المستخدم الحالي (من `list_my_devices`).
  ///
  /// الريبو بيرجّع قايمة فاضية لو الدالة لسه ما اتنشرتش — الشاشة بتقول
  /// «مفيش أجهزة» بدل ما تقع، مش بتقول معلومة غلط.
  Future<List<LinkedDevice>> listDevices();

  /// مسح صف جهاز = وقف إشعاراته. **مش** إبطال جلسته (شوف
  /// `supabase/LINKED_DEVICES_V2.md`).
  Future<void> revokeDevice(String deviceId);

  /// بيعلّم إن المستخدم قاعد قدام الشاشة دلوقتي (الإشعارات بتستخدمها).
  Future<void> touchLastSeen();

  /// آخر ظهور لمستخدم تاني في محادثة انت عضو فيها — منه بنقول
  /// "متصل الآن" أو "آخر ظهور ...". بييجي من chat_presence (دقة دقيقة).
  /// null = مفيش معلومة.
  Future<DateTime?> lastSeenOf(String chatId, String uid);

  /// حضور لحظي لمحادثة واحدة: [open] لما تفتح، اسمع [ChatPresence.online]،
  /// و[ChatPresence.close] في dispose.
  ///
  /// ده الحضور اللحظي (ثواني)؛ [lastSeenOf] فضل بديل لما القناة ماتت أو
  /// ما اتصلتش.
  ChatPresence watchPresence(String chatId);

  // ---------- الخصوصية والإعدادات ----------
  /// إعدادات الخصوصية بتاعتي (صف `privacy_settings`).
  /// [forceRefresh] بيتخطى لقطة الإقلاع (`boot_extras`) ويقرا من السيرفر.
  /// زرار «جرّب تاني» بيستخدمه: المحاولة التانية لازم تقرا تاني، مش ترجع
  /// لنفس اللقطة اللي فشلت.
  Future<PrivacySettings> loadPrivacySettings({bool forceRefresh = false});

  /// حفظ إعدادات الخصوصية. الفرض الحقيقي على السيرفر (RLS + can_see)،
  /// فالحفظ هنا مش بيغيّر حاجة في الواجهة بس.
  Future<void> savePrivacySettings(PrivacySettings settings, {Set<String>? only});

  /// النبذة (139 حرف كحد أقصى). null أو فاضي = مسحها.
  Future<void> setMyAbout(String? about);

  /// بطاقة بروفايل مستخدم تاني: آخر ظهوره/صورته/نبذته متقفولين حسب إعداده.
  /// null = الحساب مش موجود أو مش مسموح لك تشوفه.
  Future<ProfileCard?> profileCard(String uid);

  Future<List<AppUser>> loadPrivacyContacts();
  Future<void> addPrivacyContact(String username);
  Future<void> removePrivacyContact(String uid);

  // ---------- المحادثات ----------
  /// صفحة من قايمة المحادثات. [offset] بيتقدّم مع التمرير، عشان مفيش
  /// سقف ثابت على عدد المحادثات اللي المستخدم يقدر يشوفها.
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50});

  /// يكمّل حالة «اتوصلت» (`last_delivered_seq`) لصفوف القايمة.
  ///
  /// علامة ✓✓ الرمادية (اتوصلت ومحدش قراها) محتاجة القيمة دي، وهي مش في
  /// `chat_list`. التنفيذ الحقيقي بيقراها من `chat_members` **بعد أول
  /// فريم** — مش على مسار الإقلاع، عشان ما نضيفش رحلة شبكة قبل الرسم.
  /// الافتراضي: مفيش تغيير (التستات والـfakes).
  Future<List<ChatSummary>> fillDeliveredSeqs(List<ChatSummary> chats) async =>
      chats;

  /// محادثة واحدة بالـ id — بغض النظر عن موقعها في القايمة.
  /// بتستخدمها الإشعار: محادثة قديمة أوي مش شرط تكون في أول صفحة.
  /// null = مش عضو فيها أو اتشالت.
  Future<ChatSummary?> loadChat(String chatId);

  /// حقول صف المحادثة اللي بتتغيّر من برّه: مين يقدر يبعت، ومدة اختفاء
  /// الرسايل.
  ///
  /// قراءة ضيقة عن قصد: التكلفة الثابتة للنداء ~٣٠٠–٤٢٠ مللي (TTFB) مش
  /// مرتبطة بحجم الرد، بس صف `chat_list` الكامل (بكل أعمدة العرض) أخد
  /// ٦٥٧ مللي في القياس. الشات المفتوح محتاج الحقلين دول بس.
  Future<ChatMeta?> loadChatMeta(String chatId);

  /// كل اللي شاشة القايمة بتحتاجه عند الإقلاع في نداء واحد (patch_169).
  ///
  /// كل نداء PostgREST بيكلف ~٣٠٠–٤٠٠ مللي ثابتة، والاستعلام نفسه أقل من
  /// ١٠ مللي — فالعدد هو التكلفة. `null` = الدالة مش مطبقة على القاعدة
  /// بعد، واللي بينادي بيرجع للمسار القديم بنداءاته.
  Future<BootSnapshot?> bootSnapshot();

  /// يبعت `boot_snapshot` بدري قبل ما شاشة القايمة تتركب، عشان النداء ما
  /// يستناش التركيب (اللي بيستنى قراءة البروفايل من الكاش). التنفيذ
  /// الافتراضي مفيش: أي مستودع تاني بيفضل زي ما هو.
  void primeBootSnapshot(String uid) {}
  Future<String> createDirectChat(String otherUid);
  Future<String> createGroupChat(String title, List<String> memberUids);

  /// محادثة «الرسائل المحفوظة» (مع النفس). صريحة عن قصد: قبل كده كان
  /// `createGroupChat` بيستنتجها من (عنوان == عنوان المحفوظات + مفيش أعضاء
  /// تانيين) — استنتاج خفي بيخلّي جروب فاضي يبقى محفوظات من غير ما حد يقصد.
  Future<String> createSavedChat();
  Future<void> renameChat({required String chatId, required String title});

  /// وصف المجموعة (null = مفيش وصف).
  Future<String?> chatDescription(String chatId);

  /// كتابة الوصف — الأدمن/المالك بس (السيرفر بيرفض غيرهم).
  Future<void> setChatDescription({
    required String chatId,
    required String description,
  });

  /// هل ميزة الوصف موجودة على السيرفر؟ (`patch_106`)
  ///
  /// `true` = العمود والدالة موجودين، `false` = مش موجودين (الباتش ما
  /// اتطبّقش)، `null` = مش عارفين (شبكة أو رد مش واضح).
  ///
  /// الافتراضي `null` مش `false`: أي Fake في التستات بيفضل شغال من غير
  /// ما يعرّفها، والشاشة بتعرض اللينك لما تكون «مش عارفين» — إخفاء ميزة
  /// شغالة أسوأ من عرض زرار هيفشل مرة.
  Future<bool?> chatDescriptionSupported() async => null;


  // ---------- الرسائل ----------
  /// آخر [limit] رسالة، وبعدها التحديثات الحية للمحادثة دي بس.
  /// [afterSeq] = آخر seq معروف عند الشاشة (من الكاش). لو أكبر من صفر،
  /// بنجيب اللي بعده بدل "آخر 30" — عشان ما تبقاش فيه فجوة.
  /// إشارات «بيكتب» الجاية على قناة المحادثة (نفس اشتراك الرسايل).
  Stream<Map<String, dynamic>> typingSignals(String chatId);

  /// إشارات القراءة الجاية على قناة المحادثة: {user_id, chat_id, last_read_seq}.
  Stream<Map<String, dynamic>> readReceiptSignals(String chatId);

  /// إشارات التسليم الجاية على قناة المحادثة:
  /// {user_id, chat_id, last_delivered_seq} — «جهاز العضو ده استلم لحد الرقم ده».
  Stream<Map<String, dynamic>> deliveryReceiptSignals(String chatId);

  /// بيبعت «بيكتب» على قناة المحادثة. مفيش صفوف في الداتابيز — الحدث
  /// مؤقت وخلاص. بيسكت بهدوء لو القناة مش مفتوحة أو مفيش صلاحية.
  Future<void> sendTypingSignal(String chatId);

  /// هل السوكيت متصل فعلًا؟ (مؤشر العميل، مش دليل على إن القناة شغالة)
  bool get isRealtimeConnected;

  /// بيتأكد إن قناة المحادثة subscribed، ولو مش، بيعيد الاشتراك من الأول
  /// (قناة جديدة بنفس المستمعين). بيرجع true لو القناة بقت شغالة.
  ///
  /// مش بينادي الشبكة لو القناة سليمة. بيستخدمها فحص الصحة كل 5 دقايق.
  Future<bool> ensureChatChannelSubscribed(String chatId);

  /// هل قناة المحادثة subscribed دلوقتي؟
  ///
  /// الشاشة بتستخدمها عشان تعرف تعمل poll للتعافي ولا لأ: السوكيت الشغال
  /// هو المصدر الأساسي، والسؤال الدوري بيتقفل لما يبقى شغال.
  bool isChatChannelSubscribed(String chatId);

  Stream<List<ChatMessage>> watchMessages(
    String chatId, {
    int limit = 30,
    int afterSeq = 0,
    int afterRevision = 0,
  });
  /// الرسايل الأحدث من seq معيّن — للتعافي بعد انقطاع الشبكة وسدّ أي فجوة.
  /// هل أنا لسه عضو في المحادثة؟ بيتسأل عند كل رجوع للتطبيق، لأن حدث
  /// الطرد ممكن يضيع لو الجهاز كان مقفول.
  Future<bool> isMember(String chatId);

  /// بيعيد قراءة آخر رسايل المحادثة عشان نلحق أي تعديل أو حذف حصل وإحنا بعيد.
  Future<List<ChatMessage>> refreshRecent({required String chatId, int count = 50});

  /// بيانات الحساب التجاري لحساب معيّن (patch_172)، أو null لو مش حساب
  /// تجاري. الكارت في أول المحادثة بيقرا منها.
  Future<BusinessProfile?> businessProfile(String uid);

  /// حفظ بيانات حسابي التجاري. `is_verified` مش بيتكتب من هنا — السيرفر
  /// بيرفض تغييره من العميل.
  Future<void> saveBusinessProfile(BusinessProfile profile);

  /// رسايل النظام في المحادثة (أحدث [limit] رسالة).
  ///
  /// شاشة «عرض تغييرات الأعضاء» هي اللي بتقرا منها: رسايل النظام هي مصدر
  /// الحقيقة الوحيد لتغييرات العضوية (patch_107)، فمفيش جدول أحداث تاني
  /// ممكن يتفرّق عنها.
  Future<List<ChatMessage>> systemMessages({
    required String chatId,
    int limit = 200,
  });

  Future<List<ChatMessage>> loadNewer({
    required String chatId,
    required int afterSeq,
    int limit = 50,
  });
  /// نافذة حوالين رسالة معيّنة: اللي قبلها واللي بعدها.
  ///
  /// بيستخدمها البحث وفتح إشعار قديم والرد على رسالة قديمة — من غيرها
  /// الطريقة الوحيدة كانت "اسحب لفوق لحد ما تلاقيها".
  ///
  /// [messageId] بديل عن [seq] لما يكون معانا الـ id بس (رد على رسالة
  /// مش محمّلة).
  Future<List<ChatMessage>> loadAround({
    required String chatId,
    int? seq,
    String? messageId,
    int before = 25,
    int after = 15,
  });

  Future<List<ChatMessage>> loadOlder({
    required String chatId,
    required int beforeSeq,
    int limit = 30,
  });
  /// [clientMsgId] بيتولّد عند العميل مرة واحدة، وبيتبعت مع كل محاولة.
  /// لو المحاولة الأولى فشلت والنت رجع، إعادة الإرسال بنفس الـ id مش
  /// بتخزّن رسالة تانية.
  /// بيقرا رسالة واحدة بالـid من الداتابيز.
  ///
  /// ليه؟ الرسالة ممكن توصل للواجهة ناقصة (نسخة كاش قديمة أو بث ناقص)،
  /// وساعتها المرفق بيبان «مش قادر» رغم إن الصف سليم. الفقاعة بتستخدم ده
  /// عشان تجيب المسار الحقيقي بدل «جرّب تاني» على حاجة شغالة.
  Future<ChatMessage?> fetchMessage({
    required String chatId,
    required String messageId,
  });

  /// بيدوّر على الرسالة بـ client_msg_id.
  ///
  /// ده السؤال اللي بيحسم مصير فقاعة «بتتبعت»: لو الصف موجود على السيرفر
  /// يبقى الرسالة اتبعتت فعلًا (العلامة لازم تبقى ✓)، ولو مش موجود والطابور
  /// ما بقاش فيه حاجة ليها يبقى ما اتبعتتش خلاص (لازم تبان فاشلة بزر
  /// «حاول تاني»، مش ساعة للأبد).
  ///
  /// بترمي لو السؤال نفسه فشل (شبكة/صلاحيات): «مش عارف» مش «مش موجود».
  Future<ChatMessage?> fetchByClientMsgId({
    required String chatId,
    required String clientMsgId,
  });

  Future<ChatMessage?> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    String? clientMsgId,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  });
  Future<void> editMessage({
    required String chatId,
    required String messageId,
    required String text,
  });
  Future<void> deleteMessage({required String chatId, required String messageId});

  /// ساعة السيرفر المقدّرة على الجهاز ده.
  ///
  /// القرارات اللي السيرفر بيفرضها (نافذة «حذف للجميع» مثلًا) بتتحسب على
  /// ساعة السيرفر. أي مقارنة بساعة الجهاز بتغلط لو الساعة متظبطة غلط،
  /// فالواجهة بتسأل الريبو عن الوقت ده بدل `DateTime.now()`.
  DateTime get now;

  /// بيزامن فرق ساعة السيرفر عن ساعة الجهاز. بيتنادى عند فتح الشات.
  Future<void> syncServerClock();

  /// كل المحظورين ببياناتهم من دالة واحدة على السيرفر.
  Future<List<AppUser>> blockedUsers();

  // ---------- الأعضاء ----------
  Future<void> addMember({required String chatId, required String uid});
  /// آخر رسالة اتقرأت في المحادثة. بيرجع الرقم الجديد.
  Future<int> markRead({required String chatId, required int seq});

  /// زي [markRead] بس بترجّع كمان سقف المحادثة (`chats.seq`) من نفس النداء.
  ///
  /// بيرجّع `null` لما المسار مش مدعوم (الدالة مش على القاعدة، أو تنفيذ
  /// مش Supabase زي الـfakes في التستات) — وساعتها اللي بينادي بيرجع
  /// لـ[markRead] + قراءة الصف زي الأول بالحرف.
  Future<({int applied, int seq})?> markReadWithCeiling({
    required String chatId,
    required int seq,
  }) =>
      Future<({int applied, int seq})?>.value(null);

  /// بيعلّم المحادثة كلها مقروءة من غير ما العميل يبعت رقم (patch_155).
  ///
  /// بيرجّع آخر رقم اتسجل، أو `-1` لو الدالة مش موجودة على القاعدة (نسخة
  /// أقدم من الترحيل) — ساعتها اللي بينادي بيرجع لـ[markRead].
  Future<int> markChatRead(String chatId);

  /// أعلى رقم قرأه الطرف التاني (أو أقل رقم في الجروب).
  /// منه بنرسم علامة القراءة: رسالتي رقمها <= الرقم ده يعني اتقرت.
  Future<int> fetchReadCeiling(String chatId);

  /// `cleared_seq` بتاعي في المحادثة دي («مسح المحادثة عندي»).
  ///
  /// السيرفر بيفلتر الرسايل اللي تحته، والكاش المحلي لازم يفلترها كمان:
  /// المسح من جهاز تاني أو بعد إعادة فتح التطبيق كان بيرجّع الرسايل
  /// القديمة من القرص.
  Future<int> fetchClearedSeq(String chatId);

  /// أعلى رقم رسالة موجود على السيرفر (`chats.seq`).
  ///
  /// الكاش المحلي ممكن يكون أكبر منه (رسايل اتمسحت على السيرفر) أو أصغر،
  /// والفلتر على القراءة محتاج الرقم ده عشان يرمي اللي مش موجود.
  Future<int> fetchChatSeq(String chatId);

  /// بلاغ من جهازي إن الرسايل لحد [seq] وصلت. بيرجع الرقم الجديد.
  Future<int> markDelivered({required String chatId, required int seq});

  /// السقفين اللي العلامات بتتحسب منهم: التسليم والقراءة.
  /// فردي: الطرف التاني. جروب: أضعف عضو (أقل رقم عند الكل).
  Future<ReceiptCeilings> fetchCeilings(String chatId);
  /// كتم المحادثة لحد تاريخ معين، أو null لإلغاء الكتم.
  Future<void> setChatMute(String chatId, DateTime? until);

  /// تثبيت المحادثة في أول القائمة أو شيلها.
  Future<void> setChatPin(String chatId, bool pinned);

  /// أرشفة المحادثة أو رجوعها. شخصية: بتخفيها من قايمتي أنا بس.
  Future<void> setChatArchived(String chatId, bool archived);

  /// تغيير مدة اختفاء الرسائل في المحادثة (0 / 86400 / 604800 / 7776000 ثانية).
  ///
  /// بيتطبق على الرسائل الجديدة بس: السيرفر بيثبت `expires_at` وقت الإرسال.
  Future<void> setChatDisappearing(String chatId, int seconds);

  /// هل حذف المجموعة متاح على السيرفر؟ (patch_145)
  ///
  /// false = الدالة مش موجودة أو أنا مش مالك. بند «حذف المجموعة»
  /// مابيتعرضش في الحالتين.
  Future<bool> chatCanDelete(String chatId);

  /// حذف المجموعة للجميع (المالك بس). نهائي: المحادثة بتختفي من قوايم كل
  /// الأعضاء والعضوية بتتشال.
  Future<void> deleteChat(String chatId);

  /// حذف المحادثة **عندي أنا بس**: الرسايل تتمسح من عندي والقايمة تخفيها
  /// (`chat_members.hidden_at`، patch_208). الطرف التاني ما بيتأثرش،
  /// والمحادثة ترجع لوحدها أول رسالة جديدة منه — بقايمة فاضية.
  Future<void> deleteChatForMe(String chatId);

  /// هل تسليم الملكية متاح على السيرفر؟ (patch_144)
  ///
  /// false = الدالة مش موجودة (الترحيل ما اتطبّقش) أو أنا مش مالك، وفي
  /// الحالتين بند «تسليم ملكية المجموعة» مابيتعرضش.
  Future<bool> chatCanTransferOwnership(String chatId);

  /// تسليم ملكية المجموعة لعضو تاني (المالك بس). الهدف بيبقى owner
  /// وأنا بنزل admin.
  Future<void> transferChatOwnership({
    required String chatId,
    required String uid,
  });

  /// مين يقدر يضيف أعضاء في المجموعة: `all` أو `admins` — patch_143.
  /// المشرف/المالك بس اللي يقدر يغيّرها.
  Future<void> setChatAddPermission(String chatId, String mode);

  /// حالة رابط دعوة المجموعة (patch_142).
  ///
  /// [available] = الدوال موجودة على السيرفر. لو الترحيل ما اتطبّقش،
  /// `available` بتبقى false و[code] null، والكلاينت مابيعرضش بند
  /// «رابط الدعوة» خالص.
  Future<ChatInviteState> chatInviteState(String chatId);

  /// بيعمل كود دعوة للمجموعة أو بيرجّع الحيّ الموجود (مشرف/مالك بس).
  Future<String> createChatInvite(String chatId);

  /// بيلغي كل أكواد الدعوة الحيّة للمجموعة (مشرف/مالك بس).
  Future<void> revokeChatInvite(String chatId);

  /// انضمام بكود دعوة. بيرجّع معرّف المحادثة اللي انضم لها.
  Future<String> joinChatByInvite(String code);

  /// مين يقدر يبعت رسايل في المجموعة: `all` (كل المشاركين) أو `admins`
  /// (المشرفين بس) — patch_137. المشرف/المالك بس اللي يقدر يغيّرها.
  Future<void> setChatSendPermission(String chatId, String mode);

  /// إبلاغ عن رسالة/شخص/جروب بسبب من قايمة [reportReasons].
  ///
  /// [kind] واحدة من `message` / `user` / `chat`؛ [targetId] الرسالة أو
  /// الحساب أو المحادثة، و[chatId] المحادثة اللي البلاغ اتاخد منها (سياق
  /// للمراجعة، وبيه بنتأكد إن المُبلّغ عضو في المحادثة).
  Future<void> reportContent({
    required String kind,
    required String targetId,
    required String chatId,
    required String reason,
  });

  /// إشارات تغيير إعداد الاختفاء على المحادثة (من أي عضو تاني).
  Stream<Map<String, dynamic>> disappearingSignals(String chatId);

  /// حالة الكتم والتثبيت لكل محادثاتي في سؤال واحد.
  Future<Map<String, ChatFlags>> loadChatFlags();

  /// خلفية المحادثة (اختيار شخصي، بيتزامن مع السيرفر).
  Future<void> setChatWallpaper({
    required String chatId,
    Map<String, dynamic>? wallpaper,
  });

  /// حظر مستخدم: مش هيقدر يبعتلك، والمحادثة الفردية بتختفي من القايمة.
  Future<void> blockUser(String uid);

  /// فك الحظر.
  Future<void> unblockUser(String uid);

  /// اللي أنا حاظرهم (ids).
  Future<List<String>> myBlockedIds();

  /// Exact number for privacy settings; throws if the server cannot confirm it.
  Future<int> myBlockedCount();

  /// خروج من المجموعة بنفسي.
  /// خروج من المحادثة. المالك لازم يحدد [heir] — عضو في المحادثة بياخد
  /// الملكية في نفس المعاملة (`leave_chat`)، فمفيش لحظة الملكية اتسلّمت
  /// والخروج فشل.
  Future<void> leaveChat(String chatId, {String? heir});

  /// صورة المجموعة: بتحفظ مسار الصورة على المحادثة (أدمن/مالك بس).
  Future<void> setChatPhoto({required String chatId, String? path});

  /// مسح المحادثة عندي أنا بس (الرسايل بتختفي من عندي، ومحدش تاني بيتأثر).
  Future<void> clearChat(String chatId);

  /// حفظ رسالة في المحفوظات، أو شيلها منها.
  Future<void> starMessage(String messageId);
  Future<void> unstarMessage(String messageId);

  /// الرسايل المحفوظة.
  Future<List<ChatMessage>> myStarredMessages();

  /// ردود الفعل على مجموعة رسايل: message_id → (emoji → عدد) وإمبوجي بتاعي.
  Future<Map<String, ReactionSummary>> loadReactions({
    required String chatId,
    required List<String> messageIds,
  });

  /// بيضيف/بيشيل/بيبدّل رد فعلي. بيرجع الإمبوجي الجديد أو null لو اتشال.
  Future<String?> toggleReaction({required String messageId, required String emoji});

  /// استطلاعات الرسايل المعروضة (patch_172)، مفتاحها message_id.
  ///
  /// النداء الواحد بيرجّع الخيارات وعدد الأصوات وإجمالي المصوّتين وأصواتي
  /// أنا — الدالة على السيرفر بتفرض إخفاء أسماء المصوّتين، فالمخفي بيرجع
  /// بقائمة فاضية مش بترشيح في الواجهة.
  Future<Map<String, Poll>> loadPolls({
    required String chatId,
    required List<String> messageIds,
  });

  /// إنشاء استطلاع: الرسالة والاستطلاع والخيارات في معاملة واحدة على
  /// السيرفر. بيرجّع الرسالة جاهزة للمخزن مع الاستطلاع.
  ///
  /// بيرمي لو السيرفر رفض (مش عضو، قارئ، حدود السؤال/الخيارات، وقت انتهاء
  /// في الماضي، أو عدّى حد المحاولات).
  Future<CreatedPoll?> createPoll({
    required String chatId,
    required String question,
    required List<String> options,
    bool allowMultiple = false,
    bool hideVoters = false,
    DateTime? closesAt,
    String? replyTo,
    String? clientMsgId,
  });

  /// تصويت: [optionIds] هي اختياراتي النهائية (قائمة فاضية = إلغاء أصواتي).
  /// بيرجّع شكل الاستطلاع بعد التصويت زي ما السيرفر شافه.
  Future<Poll?> votePoll({
    required String pollId,
    required List<String> optionIds,
  });

  /// تغييرات الأصوات في المحادثة (realtime) — بترجّع message_id.
  Stream<String> watchPollChanges(String chatId);

  /// تغييرات ردود الفعل على الرسايل (realtime).
  ///
  /// بترجّع message_id لكل تغيير. الإشارة بتيجي على نفس قناة المحادثة
  /// المستخدمة للرسايل، مش على قناة زيادة.
  Stream<String> watchReactionChanges(String chatId);

  /// تثبيت/إلغاء تثبيت رسالة في المحادثة (realtime).
  ///
  /// بتنبّه لما حد تاني يثبت أو يشيل تثبيت، عشان الشريط اللي فوق
  /// الكومبوزر يتحدّث من غير ما الشات يتقفل ويتفتح.
  Stream<String> watchPinnedChanges(String chatId);

  /// بحث في نص رسايل محادثة واحدة.
  Future<List<ChatMessage>> searchMessages({
    required String chatId,
    required String query,
    int limit = 50,
  });

  /// رسايل الوسائط في محادثة (صور/فيديو/ملفات/صوت) — الأحدث الأول.
  ///
  /// البحث بالكلمة مش بيلاقي صورة من غير تعليق، فده طريق تاني: تختار
  /// النوع وتشوف وسايط المحادثة من غير ما تمرّر عليها.
  Future<List<ChatMessage>> chatMediaMessages({
    required String chatId,
    int limit = 200,
  });

  /// بحث في كل المحادثات اللي أنا عضو فيها.
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  });

  /// حذف مجموعة رسايل عندي أنا بس — نداء واحد بدل لفة نداءات.
  Future<int> deleteMyMessages(List<String> messageIds);

  /// معاينة رسالة واحدة (اسم المرسل + 140 حرف) — للإشعار في الخلفية.
  Future<MessagePreview?> messagePreview(String messageId);

  /// الرسايل المثبتة في محادثة (الأحدث تثبيتًا الأول).
  Future<List<ChatMessage>> pinnedMessages(String chatId);

  /// تثبيت رسالة / إلغاء تثبيتها.
  Future<void> pinMessage({required String chatId, required String messageId});
  Future<void> unpinMessage({required String chatId, required String messageId});

  Future<void> setMemberRole({required String chatId, required String uid, required ChatRole role});
  Future<void> removeMember({required String chatId, required String uid});

  // ---------- معرض الوسائط ----------
  /// صفحة من عناصر المعرض لمحادثة واحدة.
  ///
  /// الترشيح والترقيم بيتعملوا على السيرفر (seq تنازلي + range)، فالمحادثة
  /// اللي فيها آلاف الرسايل مش بتتحمّل كلها عشان المعرض يفتح: كل تبويب
  /// بيجيب [limit] عنصر بس، والباقي لما المستخدم ينزل.
  Future<GalleryPage> loadGallery({
    required String chatId,
    required GalleryKind kind,
    int offset = 0,
    int limit = 60,

    /// صفحة قبل الرسالة دي (بـseq). الترقيم بالـoffset بيسقط أو يكرر عناصر
    /// لما رسالة جديدة توصل وانت بتتمرر: الإزاحة بتتحرك تحت رجلك، والصور
    /// الجديدة بتزق القديمة لصفحة تانية. الـcursor بيثبّت النافذة على آخر
    /// seq اتشاف.
    int? beforeSeq,

    /// صفحة **بعد** الرسالة دي — بيستخدمها ترتيب «الأقدم»، اللي بيمشي في
    /// اتجاه seq التاني (نفس فكرة [beforeSeq] بس على الطرف المقابل).
    int? afterSeq,

    /// ترتيب العناصر: الأحدث (الافتراضي، زي واتساب)، الأقدم، أو الأكبر
    /// حجمًا. الترتيب بيتعمل على السيرفر — ترتيب صفحة واحدة على العميل
    /// كان هيخلي «الأكبر» يختار أكبر عناصر أول ٦٠ وبس.
    GallerySort sort = GallerySort.newest,
  });
}

/// ترتيب نافذة الوسائط (قائمة «ترتيب بحسب» في واتساب).
enum GallerySort {
  /// الأحدث الأول — الافتراضي، وبيترقّم بـseq تنازلي.
  newest,

  /// الأقدم الأول — seq تصاعدي.
  oldest,

  /// الأكبر حجمًا الأول — حجم المرفق (`metadata.size`) تنازلي.
  largest,
}

/// uuid v4 من غير أي باكدج زيادة — العميل بيولّد بيه client_msg_id.
String newClientMessageId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// حالة رابط دعوة المجموعة: متاح على السيرفر؟ وفيه كود حيّ؟
class ChatInviteState {
  const ChatInviteState({required this.available, this.code});

  /// الدوال موجودة على السيرفر.
  final bool available;

  /// الكود الحيّ، أو null لو مفيش رابط شغّال دلوقتي.
  final String? code;

  /// الترحيل ما اتطبّقش.
  static const ChatInviteState unavailable =
      ChatInviteState(available: false);

  bool get hasCode => code != null && code!.isNotEmpty;
}

/// الحقلين اللي بيتغيّروا في صف المحادثة وانت جوّاها.
class ChatMeta {
  const ChatMeta({this.sendPermission, this.disappearingSeconds});

  /// `null` = العمود لسه مش على السيرفر (قبل patch الإعداد).
  final String? sendPermission;

  /// `null` = الصف مش راجع بالعمود (نسخة قديمة من الـview).
  final int? disappearingSeconds;
}

/// سقف صفوف `boot_snapshot()` على السيرفر (patch_169).
///
/// العميل محتاجه عشان يفرّق بين «اللقطة رجعت القايمة كلها» و«رجعت الصفحة
/// الأولى بس»: لو رجعت أقل من السقف يبقى مفيش صفحة تانية، فمفيش داعي
/// نطلبها. من غير التفريق ده كل فتحة كانت بتدفع طلب `chat_list` زيادة
/// بيرجع صفر صفوف (اتقاس: ٥٨٥ مللي في آخر الموجة التانية).
///
/// **لازم يفضل مطابق للـSQL.** لو السقف اتغيّر هناك، اتغيّر هنا معاه.
///
/// ١٩/… — كان ١٠ والسيرفر ٤٠: أي حساب بين ١٠ و٣٩ محادثة كان بيعتبر اللقطة
/// «فيها صفحة تانية» فبيطلب `chat_list` كامل ويرجع صفر صفوف (اتقاس:
/// ٣٤١–٥٨٥ مللي في كل فتحة). الرقم دلوقتي من التعريف الحيّ:
/// `select * from public.chat_list order by last_message_at desc nulls last, id desc limit 40`.
const int kBootSnapshotRowCap = 40;

/// رد `boot_snapshot()`: القايمة والرايات (والباقي بيتضاف مع النسخة
/// الموسّعة: البروفايل وis_allowed).
class BootSnapshot {
  const BootSnapshot({required this.chats, required this.flags});

  final List<ChatSummary> chats;
  final Map<String, ChatFlags> flags;
}

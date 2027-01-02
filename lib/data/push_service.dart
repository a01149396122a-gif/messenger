import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../firebase_options.dart';
import '../features/calls/call_kit_service.dart';
import '../features/calls/call_service.dart';
import 'chat_repository.dart';
import 'notification_service.dart';
import 'notifications/notification_identity.dart';
import 'notifications/push_alert_mode.dart';
import 'notified_log.dart';
import 'peer_name_cache.dart';
import 'push_diagnostics.dart';
import 'push_health_ledger.dart';
import 'push_payload.dart';

/// تسجيل توكن الإشعارات.
///
/// الإرسال نفسه مش هنا: الداتابيز هي اللي بتنادي Edge Function لما رسالة
/// تتخزن. هنا بنسجّل توكن الجهاز بس في جدول device_tokens.
///
/// أي فشل هنا بيتبلع بهدوء — الإشعارات تحسين، مش شرط لتشغيل الشات.
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  bool _started = false;

  /// اتجرّب تسجيل توكن من الأساس؟ (`false` = التطبيق لسه ما وصلش لشاشة
  /// المحادثات، فمفيش حاجة نقيسها — مش «مفيش توكن»).
  bool _attempted = false;

  /// مستمعات لازم تتلغي مع unregister، وإلا كل دخول بيضيف مستمع جديد.
  final List<StreamSubscription<dynamic>> _subs = <StreamSubscription<dynamic>>[];

  /// آخر مستخدم اتسجل — عشان إعادة المحاولة عند الرجوع للمقدمة.
  String? _userId;
  ChatRepository? _repository;
  String? _token;

  /// المحادثات اللي المستخدم داس على إشعارها — الشاشة بتفتحها.
  final StreamController<String> _opens = StreamController<String>.broadcast();
  Stream<String> get chatOpens => _opens.stream;

  /// محادثة اتفتحت من إشعار قبل ما الشاشة تكون مستمعة (cold start).
  /// الـ stream بيفقد الحدث لو مفيش مستمع، فبنحتفظ بيها هنا لحد ما
  /// القايمة تفتح وتسأل عليها.
  String? _pendingChatId;

  /// بتاخد المحادثة المستنية (مرة واحدة) وتفضّيها.
  String? takePendingChat() {
    final pending = _pendingChatId;
    _pendingChatId = null;
    return pending;
  }

  /// فتح محادثة من إشعار محلي (flutter_local_notifications) أو من FCM —
  /// نفس المسار، عشان الدوس على أي إشعار يودّي لنفس المكان.
  void openChat(String chatId) {
    if (chatId.isEmpty) return;
    // لو في مستمع (قايمة المحادثات مفتوحة) الحدث بيوصله على طول — مفيش
    // داعي نخزّنه. التخزين كان بيفضل معلّق بعد ما القايمة تستهلكه، وأول
    // ما القايمة تتبني من جديد (خروج ودخول، أو إعادة بناء الشجرة)
    // takePendingChat كانت بترجّعه، فالتطبيق يفتح محادثة قديمة من غير
    // ما المستخدم يدوس أي إشعار.
    if (!_opens.hasListener) _pendingChatId = chatId;
    if (!_opens.isClosed) _opens.add(chatId);
  }

  void _handleOpen(RemoteMessage message) {
    unawaited(_openFrom(message));
  }

  Future<void> _openFrom(RemoteMessage message) async {
    final payload = PushPayload.fromData(message.data);
    final id = await resolveConversationId(
      conversationId: payload.conversationId,
      messageId: payload.messageId,
      lookupByMessage: _chatIdForMessage,
    );
    if (id == null || id.isEmpty || _opens.isClosed) return;
    // الدوس على الإشعار معناه إن المستخدم شاف الرسالة دي — بنحجز
    // المفاتيح عشان ما يظهرش إشعار تاني ليها من المسار التاني.
    final keys = payload.dedupeKeys;
    if (keys.isNotEmpty) {
      unawaited(NotifiedLog.instance.claimAny(keys));
    }
    openChat(id);
  }

  /// احتياطي لما الإشعار ييجي بـ message_id من غير conversation_id.
  /// RLS هي اللي بتقرر: لو المستخدم مش عضو، النتيجة فاضية ومفيش فتح.
  Future<String?> _chatIdForMessage(String messageId) async {
    try {
      final row = await Supabase.instance.client
          .from('messages')
          .select('chat_id')
          .eq('id', messageId)
          .maybeSingle();
      final chatId = row?['chat_id'];
      return chatId is String ? chatId : null;
    } catch (_) {
      return null;
    }
  }

  /// إشعار وصل والتطبيق شغال. النظام مش بيعرضه بنفسه في الحالة دي،
  /// فبنمرّره لخدمة الإشعارات وهي اللي تقرر تعرض ولا لأ (بعد claim
  /// مشترك مع مسار الريل تايم، عشان ما نعملش إشعارين لرسالة واحدة).
  void _handleForeground(RemoteMessage message) {
    // مكالمة واردة والتطبيق في المقدمة: بنعرضها جوه التطبيق (الريلتايم
    // ممكن يكون واقع، والإشعار بيسدّ المكان).
    if (message.data['type'] == 'incoming_call') {
      // الاسم اللي في الحمولة (نفس اللي شاشة النظام بتعرضه) بيتسلّم للشاشة
      // بدل ما نرميه ونستنى استعلام البروفايل: قبل كده الاسم كان ممكن
      // يطلع فاضي أو يفضل «مكالمة صوتية» رغم إن الاسم كان معانا.
      unawaited(CallService.instance.showIncomingById(
        '${message.data['call_id'] ?? ''}',
        peerName: '${message.data['caller_name'] ?? ''}',
      ));
      return;
    }
    final payload = PushPayload.fromData(message.data);
    unawaited(PushDiagnostics.instance.record(message.data));
    final chatId = payload.conversationId;
    if (chatId == null || chatId.isEmpty) return;
    // أي إشعار مش رسالة جديدة (تعديل/حذف) ميعملش تنبيه في المقدمة.
    if (!payload.isNewMessage) return;
    unawaited(NotificationService.instance.onPushWhileAlive(
      chatId: chatId,
      messageId: payload.messageId,
      seq: payload.seq,
      senderName: '${message.data['sender_name'] ?? ''}',
      body: '${message.data['body'] ?? ''}',
      // السيرفر بيعلّم الرسالة silent لما المحادثة تعدّي سقفها في الدقيقة
      silent: '${message.data['silent'] ?? ''}' == '1',
      // اسم الجروب في الحمولة: من غيره إشعار الجروب بيبقى اسم المرسل بس.
      chatTitle: '${message.data['chat_title'] ?? ''}',
      isGroup: flagIsTrue(message.data['is_group']),
      // مين بعت: رسالة المستخدم نفسه مالهاش إشعار، ولا رسالة لسه في
      // طابور الإرسال بتاعه.
      senderId: payload.senderId,
      clientMsgId: payload.clientMsgId,
    ));
  }

  /// آخر توكن اتعامل معاه التطبيق. `null` مع [attempted] = التطبيق حاول
  /// ومفيش توكن — عيب، مش «مش مقاس».
  String? get currentToken => _token;

  /// هل جرّبنا نسجّل توكن؟ شاشة التشخيص بتفرّق بيه بين «لسه ما اتحاولناش»
  /// و«حاولنا وفشلنا».
  bool get attempted => _attempted;

  Future<void> start(String userId, ChatRepository repository) async {
    _attempted = true;
    // **مش `if (_started) return;`** — ده كان بيخلّي أول حساب بس في العملية
    // هو اللي بيسجّل توكن. لو المستخدم بدّل الحساب من غير ما العملية تتقفل
    // (والخروج مش دايمًا بينادي `unregister`)، الحساب التاني كان يرجع من
    // هنا فورًا ومفيش توكن ليه على السيرفر خالص — لا إشعارات ولا مكالمات،
    // من غير أي أثر ولا خطأ. (متقاس 2026-12-29: جهاز واحد، حساب سجّل
    // والتاني لأ، في نفس اللحظة تقريبًا.)
    if (_started && _userId == userId) return;
    if (_started) await _detachListeners();
    if (!FirebaseConfig.isConfigured) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseConfig.options);
      }

      final messaging = FirebaseMessaging.instance;

      // إذن الإشعارات مش بيطلب من هنا خلاص: PermissionService هو المالك
      // الوحيد للأذونات، وهو اللي بيشرح للمستخدم الأول ويطلب في لحظته.
      // طلب التوكن مش محتاج إذن، فالتسجيل بيكمل عادي.

      _userId = userId;
      _repository = repository;
      final token = await messaging.getToken();
      var saved = false;
      if (token != null && token.isNotEmpty) {
        _token = token;
        saved = await _save(userId, token, repository);
      }

      // محاولة تانية بعد فشل: بنشيل المستمعين القدام الأول.
      //
      // من غير كده `retryIfNeeded` (اللي بيتنادى مع كل رجوع للمقدمة)
      // كان بيضيف ٣ مستمعين جداد كل مرة ويسيب القدام شغالين — إشعارات
      // مكررة وتوكن بيتسجل كذا مرة.
      for (final sub in _subs) {
        await sub.cancel();
      }
      _subs.clear();

      // التوكن بيتغير لوحده أحيانًا — لازم نحدّثه
      _subs.add(messaging.onTokenRefresh.listen((fresh) {
        _token = fresh;
        unawaited(_save(userId, fresh, repository));
      }));

      // الدوس على الإشعار والتطبيق في الخلفية
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_handleOpen));

      // إشعار وصل والتطبيق في المقدمة: النظام بيسكت، فإحنا بنعرض
      // (أو بنسكت لو الريل تايم سبق وعرض).
      _subs.add(FirebaseMessaging.onMessage.listen(_handleForeground));

      // والتطبيق مقفول خالص: الرسالة بتوصل هنا مرة واحدة عند الفتح
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleOpen(initial);

      // لو التوكن ما اتسجلش، مش بنعتبر الخدمة شغالة: المحاولة الجاية
      // (رجوع للمقدمة أو refresh) بتعيد التسجيل بدل ما تسكت.
      //
      // قبل كده كانت `saved || token == null || token.isEmpty` — يعني لو
      // getToken رجّع null (نت بطيء أو جوجل اتأخرت) الخدمة تتعلّم إنها
      // شغالة، وretryIfNeeded() ترفض تحاول تاني طول الجلسة. النتيجة: الجهاز
      // يفضل صامت تمامًا — لا إشعارات ولا مكالمات — لحد ما يقفل التطبيق
      // بالقوة.
      _started = saved;
      if (saved) {
        await _clearError();
      } else {
        await _noteError(token == null || token.isEmpty
            ? 'getToken رجّع فاضي'
            : 'حفظ التوكن فشل (register_device_token)');
      }
    } catch (error) {
      // مفيش بيانات Firebase أو حصل خطأ — نكمّل عادي، بس بنسيب السبب
      // على الجهاز: في release مفيش لوج بيطلع للسيرفر (ClientLogPolicy)،
      // فمن غير السطر ده كل فشل هنا بيختفي تمامًا.
      await _noteError('start: $error');
    }
  }

  /// بيتنادى لما التطبيق يرجع للمقدمة.
  ///
  /// حالتين مختلفتين، مش حالة واحدة:
  ///  * التسجيل ما كملش (`_started` = false): بنعيد `start` بالكامل.
  ///  * التسجيل كمل: **بنعيد كتابة الصف** بس.
  ///
  /// ليه إعادة الكتابة ضرورية حتى بعد نجاح التسجيل؟ السيرفر بيمسح توكن
  /// الجهاز لما FCM يقول إنه ميت (UNREGISTERED) — والتوكن نفسه بيفضل زي ما
  /// هو على الجهاز، فـ`onTokenRefresh` مش هيتنادى، و`start()` بترجع فورًا
  /// لأن `_started` اتظبطت. النتيجة قبل الإصلاح: الصف ممسوح على السيرفر
  /// والجهاز صامت تمامًا (لا إشعارات ولا مكالمات) لحد ما العملية تتقفل
  /// وتتفتح من جديد. الصف الواحد ده عند كل رجوع للمقدمة بيقفل الفجوة.
  Future<void> retryIfNeeded() async {
    final uid = _userId;
    final repo = _repository;
    if (uid == null || repo == null) return;
    if (!_started) {
      await start(uid, repo);
      return;
    }
    await _reassert(uid, repo);
  }

  /// إعادة كتابة توكن الجهاز الحالي في `device_tokens` من غير ما نلمس
  /// المستمعات ولا نعيد التهيئة.
  ///
  /// الرحلة نفسها اللي `start` بتعملها عند أول تسجيل (نفس الدالة `_save`)،
  /// يعني السيرفر بيرجّع نفس الصف بدل ما يضيف واحد جديد.
  Future<void> _reassert(String userId, ChatRepository repository) async {
    if (!FirebaseConfig.isConfigured) return;
    try {
      // من غير تهيئة مننا: `start` هي المالك الوحيد لتهيئة Firebase.
      if (Firebase.apps.isEmpty) return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      _token = token;
      if (await _save(userId, token, repository)) {
        await _clearError();
      }
    } catch (error) {
      // نفس سياسة الملف: الإشعار تحسين، والفشل بيتعوّض في الرجوع الجاي.
      await _noteError('reassert: $error');
    }
  }

  /// فك المستمعات ونسيان الحساب السابق — من غير أي نداء للسيرفر.
  ///
  /// مش بنستخدم `unregister` هنا عن قصد: تسجيل الحساب الجديد نفسه بيشيل
  /// صف الحساب القديم لنفس التوكن على السيرفر (register_device_token)،
  /// و`unregister` بيمسح الصف قبل ما الجديد يتكتب — نافذة ضياع مش لازمة.
  Future<void> _detachListeners() async {
    _started = false;
    _token = null;
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
  }

  Future<void> unregister(ChatRepository repository) async {
    final token = _token;
    // **مش بنرجع بدري لو التوكن فاضي.** قبل كده كان `return` هنا بيسيب
    // `_subs` و`_userId` زي ما هم: مستمع onTokenRefresh بيفضل شغّال
    // بالـuserId القديم، فأول توكن جديد للحساب التاني بيتسجّل تحت الحساب
    // اللي خرج — يعني إشعارات حساب تروح لحساب تاني على نفس الجهاز.
    if (token != null && token.isNotEmpty) {
      try {
        await repository.unregisterDeviceToken(token: token);
      } catch (_) {
        // لو فشل (نت مثلًا) التوكن هيتشال في أول تسجيل دخول تاني
      }
    }
    _token = null;
    _started = false;
    _userId = null;
    _repository = null;
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
  }

  /// معرّف التنصيب: ثابت على الجهاز ده طول عمر التطبيق، وبيتولد مرة واحدة.
  /// منه السيرفر بيعرف إن التوكن الجديد بتاع نفس الجهاز، فيشيل القديم
  /// بدل ما يبعت لنفس التليفون مرتين.
  static const String _deviceIdKey = 'device_install_id_v1';
  static const String _deviceNameKey = 'device_name_v1';

  /// اسم الجهاز اللي بيظهر في «الأجهزة المرتبطة»: الموديل الحقيقي
  /// (`Samsung SM-G991B`) مش «جهاز Android». بيتقرا مرة وبيتحفظ، لأن
  /// قراءته من البلجن عند كل تسجيل توكن مش مجانية.
  static Future<String?> currentDeviceName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_deviceNameKey);
      if (cached != null && cached.isNotEmpty) return cached;
      final info = DeviceInfoPlugin();
      String name;
      if (kIsWeb) {
        name = 'Web';
      } else if (Platform.isAndroid) {
        final android = await info.androidInfo;
        final model = android.model.trim();
        final brand = android.manufacturer.trim();
        name = model.isEmpty
            ? 'Android'
            : (brand.isEmpty || model.toLowerCase().startsWith(brand.toLowerCase())
                ? model
                : '$brand $model');
      } else if (Platform.isIOS) {
        final ios = await info.iosInfo;
        name = ios.utsname.machine.trim().isEmpty
            ? 'iPhone'
            : 'iPhone (${ios.utsname.machine.trim()})';
      } else {
        name = Platform.operatingSystem;
      }
      if (name.length > 64) name = name.substring(0, 64);
      await prefs.setString(_deviceNameKey, name);
      return name;
    } catch (_) {
      // البلجن مش متاح (تست/ويب مقفول): منرجعش اسم غلط، منرجعش حاجة
      // والشاشة بتعرض الافتراضي.
      return null;
    }
  }

  /// معرّف التنصيب الحالي — نفس القيمة اللي بتتسجل مع التوكن، فشاشة
  /// «الأجهزة المرتبطة» بتعرف بيها الجهاز اللي في إيد المستخدم.
  static Future<String?> currentDeviceId() => instance._deviceId();

  Future<String?> _deviceId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_deviceIdKey);
      if (id == null || id.length < 16) {
        final rnd = Random.secure();
        id = List<int>.generate(16, (_) => rnd.nextInt(256))
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
        await prefs.setString(_deviceIdKey, id);
      }
      return id;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _save(String userId, String token, ChatRepository repository) async {
    try {
      // true = النسخة دي بتفهم الحمولة data-only وبترسم الإشعار بنفسها
      await repository.saveDeviceToken(
        userId: userId,
        token: token,
        supportsInlineReply: true,
        deviceId: await _deviceId(),
        deviceName: await currentDeviceName(),
        // وضع التنبيه المختار على الجهاز — بيتكتب مع التوكن في نفس النداء
        // لأن الصف بيتمسح ويتكتب من جديد مع كل تسجيل (patch_215).
        alertMode: currentPushAlertMode().wire,
      );
      return true;
    } catch (error) {
      // لو الجدول أو RLS رفضوا، مش مشكلة حرجة — بس بنرجع false
      // عشان الخدمة تعيد المحاولة بدل ما تفترض إنها نجحت.
      await _noteError('register_device_token: $error');
      return false;
    }
  }

  /// آخر سبب فشل في تسجيل التوكن — على الجهاز.
  ///
  /// ليه مش `client_error_logs`: [ClientLogPolicy] بتمنع أي كتابة في
  /// release، يعني نسخة المستخدم ما بتبعتش حاجة. الشاشة بتعرض السطر ده
  /// فالمستخدم يصوره، ونعرف السبب من غير لوج.
  static const String _errorKey = 'push_reg_error_v1';

  Future<void> _noteError(String reason) async {
    // النص التقني بيتسجل في اللوج عشان التشخيص، والشاشة بتعرض صياغة عربية
    // ([registrationErrorText]) — مستخدم عربي مش المفروض يشوف استثناء خام.
    debugPrint('push_registration_error: $reason');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_errorKey, reason);
    } catch (_) {
      // مفيش تخزين: السبب بيضيع، ومفيش حاجة تانية نعملها.
    }
  }

  Future<void> _clearError() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_errorKey);
    } catch (_) {
      // نفس السبب
    }
  }

  /// آخر سبب فشل (null = مفيش فشل مسجّل). الشاشة بتقراه.
  static Future<String?> lastRegistrationError() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_errorKey);
      return (value == null || value.isEmpty) ? null : value;
    } catch (_) {
      return null;
    }
  }

  /// صياغة عربية للعرض بدل سبب الفشل الخام.
  ///
  /// [lastRegistrationError] بيرجّع الاستثناء زي ما جه (`start:
  /// [firebase_messaging/permission-blocked] Messaging: ...`). ده مفيد في
  /// اللوج وفي نسخ التطوير، ومش حاجة تتقال لمستخدم عربي في الإعدادات.
  /// الشاشة بتعرض الناتج ده في نسخة المستخدم، والسبب الخام بيفضل في اللوج.
  static String registrationErrorText(String reason) {
    final String lower = reason.toLowerCase();
    // حفظ التوكن فشل في السيرفر — رسالة مختلفة عن «الإذن مقفول»، عشان
    // المستخدم ميتعاملش مع إعدادات الجهاز وهو مش المشكلة.
    if (lower.contains('register_device_token') ||
        reason.contains('حفظ التوكن')) {
      return 'مش قادر أحفظ تسجيل الإشعارات — جرّب تاني.';
    }
    if (lower.contains('permission') || lower.contains('denied')) {
      // **الويب مالوش «إعدادات جهاز».** المتصفح مالوش FCM (مشروع Firebase
      // فيه تطبيق أندرويد بس، ومفيش VAPID) — فالتسجيل بيفشل دايمًا هناك،
      // والنص القديم كان بيودّي المستخدم يدوّر على إعداد مش موجود. النص
      // الجديد بيقول الحقيقة: المتصفح بيوصل والتطبيق مفتوح، والموبايل
      // بيوصل والتطبيق مقفول.
      if (kIsWeb) {
        return 'الإشعارات في المتصفح بتوصل والتطبيق مفتوح. '
            'على الموبايل بتوصلك حتى لو مقفول.';
      }
      return 'الإشعارات مش مفعّلة على الجهاز ده — فعّلها من إعدادات الجهاز.';
    }
    return 'مش قادر أسجّل الإشعارات — جرّب تاني.';
  }
}


/// معالج الإشعارات والتطبيق في الخلفية — لازم يبقى دالة على المستوى
/// الأعلى ومتسجل في main قبل runApp، وإلا أندرويد مش هيقدر ينادي عليه.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // أول سطر عن قصد: ده الدليل الوحيد إن المعالج اشتغل والتطبيق مقفول.
  // شاشة التشخيص بتقرا الوقت ده، ولو مفيش صف بتقول «مفيش تنفيذ مسجل»
  // بدل ما تدّي «تمام» من غير دليل.
  await PushHealthLedger.instance.recordBackgroundRun();
  // مكالمة واردة والتطبيق مقفول أو في الخلفية: النظام مش بيعرض حاجة لوحده،
  // فبنعرضها إحنا من خلال واجهة المكالمة (شاشة القفل).
  if (message.data['type'] == 'incoming_call') {
    // الاسم: الحمولة الأول (أحدث وأدق)، وبعدها كاش الأسماء على الجهاز.
    // الـisolate الخلفي مالوش جلسة، فمش قادر يقرا `profiles_public` بنفسه
    // لما الحمولة تيجي من غير `caller_name`؛ من غير الكاش كان الاسم
    // بيقع على «مستخدم» في شاشة القفل.
    await PeerNameCache.instance.load();
    final String callerId = '${message.data['caller_id'] ?? ''}';
    await CallKitService.instance.showIncoming(
      callId: '${message.data['call_id'] ?? ''}',
      chatId: '${message.data['chat_id'] ?? ''}',
      callerId: callerId,
      callerName: PeerNameCache.resolveCallerName(
        fromPayload: '${message.data['caller_name'] ?? ''}',
        callerId: callerId,
      ),
    );
    return;
  }
  // باقي الإشعارات: الحمولة data-only، فالنظام مش بيعرض حاجة لوحده —
  // بنرسم الإشعار هنا من النص اللي في الحمولة نفسها، من غير أي طلب شبكة.
  unawaited(PushDiagnostics.instance.record(message.data));
  await NotificationService.instance.showFromPush(message.data);
}

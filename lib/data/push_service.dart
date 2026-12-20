import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../firebase_options.dart';
import 'chat_repository.dart';
import 'notification_service.dart';
import 'notified_log.dart';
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
    _pendingChatId = chatId;
    if (!_opens.isClosed) _opens.add(chatId);
  }

  void _handleOpen(RemoteMessage message) {
    final payload = PushPayload.fromData(message.data);
    final id = payload.conversationId;
    if (id == null || id.isEmpty || _opens.isClosed) return;
    // الدوس على الإشعار معناه إن المستخدم شاف الرسالة دي — بنحجز
    // المفاتيح عشان ما يظهرش إشعار تاني ليها من المسار التاني.
    final keys = payload.dedupeKeys;
    if (keys.isNotEmpty) {
      unawaited(NotifiedLog.instance.claimAny(keys));
    }
    openChat(id);
  }

  /// إشعار وصل والتطبيق شغال. النظام مش بيعرضه بنفسه في الحالة دي،
  /// فبنمرّره لخدمة الإشعارات وهي اللي تقرر تعرض ولا لأ (بعد claim
  /// مشترك مع مسار الريل تايم، عشان ما نعملش إشعارين لرسالة واحدة).
  void _handleForeground(RemoteMessage message) {
    final payload = PushPayload.fromData(message.data);
    final chatId = payload.conversationId;
    if (chatId == null || chatId.isEmpty) return;
    // أي إشعار مش رسالة جديدة (تعديل/حذف) ميعملش تنبيه في المقدمة.
    if (!payload.isNewMessage) return;
    unawaited(NotificationService.instance.onPushWhileAlive(
      chatId: chatId,
      messageId: payload.messageId,
      seq: payload.seq,
    ));
  }

  Future<void> start(String userId, ChatRepository repository) async {
    if (_started) return;
    if (!FirebaseConfig.isConfigured) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseConfig.options);
      }

      final messaging = FirebaseMessaging.instance;

      // إذن الإشعارات مش بيطلب من هنا خلاص: PermissionService هو المالك
      // الوحيد للأذونات، وهو اللي بيشرح للمستخدم الأول ويطلب في لحظته.
      // طلب التوكن مش محتاج إذن، فالتسجيل بيكمل عادي.

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _token = token;
        await _save(userId, token, repository);
      }

      // التوكن بيتغير لوحده أحيانًا — لازم نحدّثه
      messaging.onTokenRefresh.listen((fresh) {
        _token = fresh;
        _save(userId, fresh, repository);
      });

      // الدوس على الإشعار والتطبيق في الخلفية
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpen);

      // إشعار وصل والتطبيق في المقدمة: النظام بيسكت، فإحنا بنعرض
      // (أو بنسكت لو الريل تايم سبق وعرض).
      FirebaseMessaging.onMessage.listen(_handleForeground);

      // والتطبيق مقفول خالص: الرسالة بتوصل هنا مرة واحدة عند الفتح
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleOpen(initial);

      _started = true;
    } catch (_) {
      // مفيش بيانات Firebase أو حصل خطأ — نكمّل عادي
    }
  }

  /// وقت تسجيل الخروج: بنشيل التوكن من الداتابيز عشان الجهاز ما يفضلش
  /// بيستقبل إشعارات حساب خرج منه.
  Future<void> unregister(ChatRepository repository) async {
    final token = _token;
    if (token == null || token.isEmpty) return;
    try {
      await repository.unregisterDeviceToken(token: token);
    } catch (_) {
      // لو فشل (نت مثلًا) التوكن هيتشال في أول تسجيل دخول تاني
    }
    _token = null;
    _started = false;
  }

  Future<void> _save(String userId, String token, ChatRepository repository) async {
    try {
      await repository.saveDeviceToken(userId: userId, token: token);
    } catch (_) {
      // لو الجدول أو RLS رفضوا، مش مشكلة حرجة
    }
  }
}


/// معالج الإشعارات والتطبيق في الخلفية — لازم يبقى دالة على المستوى
/// الأعلى ومتسجل في main قبل runApp، وإلا أندرويد مش هيقدر ينادي عليه.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // مفيش شغل مطلوب هنا: الإشعار نفسه بيتعرض من النظام،
  // والشات بيتحدّث لما التطبيق يفتح.
}
import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../firebase_options.dart';
import 'chat_repository.dart';
import 'notification_service.dart';
import 'notified_log.dart';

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
    _pendingChatId = chatId;
    if (!_opens.isClosed) _opens.add(chatId);
  }

  void _handleOpen(RemoteMessage message) {
    final id = message.data['chat_id'];
    if (id is String && id.isNotEmpty && !_opens.isClosed) {
      // الدوس على الإشعار معناه إن المستخدم شاف الرسالة دي — بنحجز
      // المفتاح عشان ما يظهرش إشعار تاني ليها من المسار التاني.
      final seq = int.tryParse('${message.data['seq']}');
      if (seq != null) {
        unawaited(NotifiedLog.instance.claim(
          NotifiedLog.keyFor(chatId: id, seq: seq),
        ));
      }
      openChat(id);
    }
  }

  /// إشعار وصل والتطبيق شغال. النظام مش بيعرضه بنفسه في الحالة دي،
  /// فبنمرّره لخدمة الإشعارات وهي اللي تقرر تعرض ولا لأ (بعد claim
  /// مشترك مع مسار الريل تايم، عشان ما نعملش إشعارين لرسالة واحدة).
  void _handleForeground(RemoteMessage message) {
    final chatId = message.data['chat_id'];
    final seq = int.tryParse('${message.data['seq']}');
    if (chatId is! String || chatId.isEmpty || seq == null) return;
    unawaited(NotificationService.instance.onPushWhileAlive(
      chatId: chatId,
      seq: seq,
    ));
  }

  Future<void> start(String userId, ChatRepository repository) async {
    if (_started) return;
    if (!FirebaseConfig.isConfigured) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseConfig.options);
      }

      final messaging = FirebaseMessaging.instance;

      // أندرويد 13+ بيطلب الإذن وقت التشغيل
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _token = token;
        await _save(userId, token, repository);
      }

      // التوكن بيتغير لوحده أحيانًا — لازم نحدّثه
      messaging.onTokenRefresh.listen((fresh) {
        _token = fresh;
        _save(userId, fresh, repository);
      });

      // الدوس على الإشعار والتطبيق في الخلفية
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpen);

      // إشعار وصل والتطبيق في المقدمة: النظام بيسكت، فإحنا بنعرض
      // (أو بنسكت لو الريل تايم سبق وعرض).
      FirebaseMessaging.onMessage.listen(_handleForeground);

      // والتطبيق مقفول خالص: الرسالة بتوصل هنا مرة واحدة عند الفتح
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleOpen(initial);

      _started = true;
    } catch (_) {
      // مفيش بيانات Firebase أو حصل خطأ — نكمّل عادي
    }
  }

  /// وقت تسجيل الخروج: بنشيل التوكن من الداتابيز عشان الجهاز ما يفضلش
  /// بيستقبل إشعارات حساب خرج منه.
  Future<void> unregister(ChatRepository repository) async {
    final token = _token;
    if (token == null || token.isEmpty) return;
    try {
      await repository.unregisterDeviceToken(token: token);
    } catch (_) {
      // لو فشل (نت مثلًا) التوكن هيتشال في أول تسجيل دخول تاني
    }
    _token = null;
    _started = false;
  }

  Future<void> _save(String userId, String token, ChatRepository repository) async {
    try {
      await repository.saveDeviceToken(userId: userId, token: token);
    } catch (_) {
      // لو الجدول أو RLS رفضوا، مش مشكلة حرجة
    }
  }
}


/// معالج الإشعارات والتطبيق في الخلفية — لازم يبقى دالة على المستوى
/// الأعلى ومتسجل في main قبل runApp، وإلا أندرويد مش هيقدر ينادي عليه.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // مفيش شغل مطلوب هنا: الإشعار نفسه بيتعرض من النظام،
  // والشات بيتحدّث لما التطبيق يفتح.
}

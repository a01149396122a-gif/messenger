import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'link_probe.dart';
import 'network_status.dart';

/// مالك اشتراك user:<uid> الوحيد. الإشعارات والمكالمات والقايمة
/// بياخدوا الأحداث من نفس القناة بدل ما كل واحدة تفتح اشتراك لوحدها.
class UserRealtime {
  UserRealtime._();

  static final instance = UserRealtime._();
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _calls = StreamController<Map<String, dynamic>>.broadcast();
  final _connected = StreamController<String>.broadcast();
  final _receipts = StreamController<Map<String, dynamic>>.broadcast();
  final _chatChanges = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Stream<Map<String, dynamic>> get calls => _calls.stream;
  Stream<String> get reconnected => _connected.stream;

  /// إشارات القراءة والتسليم من كل المحادثات على قناة المستخدم.
  ///
  /// نفس الإشارة بتتبعت على قناة المحادثة كمان، بس قناة المحادثة بتتقفل مع
  /// الشاشة وبتعيد الاشتراك لوحدها، وإحنا شوفنا علامة التسليم بتوصل على
  /// قناة المستخدم أكيد. الشاشة بتسمع هنا عشان العلامة تتحرك في نفس اللحظة
  /// من غير ما تستنى دورة التأمين.
  Stream<Map<String, dynamic>> get receipts => _receipts.stream;

  /// محادثة بقت موجودة عندي (اتعملت أو اتضفت ليها) من غير رسالة جديدة.
  ///
  /// قناة `user:<uid>` كانت بتبعت `message_changed` بس، واللي بيتبعت من
  /// تريجر الرسائل. يعني جروب جديد بيتعمل ويضيفني ومفيش أي رسالة فيه بعد:
  /// مفيش إشارة خالص، والقايمة بتفضل ناقصة صفه لحد ريلود كامل.
  ///
  /// دي إشارة منفصلة مش على [messages] بالعمد: مستهلكين `messages`
  /// (الإشعارات وعلامات التسليم) بيفترضوا إن ورا الحدث رسالة، وحدث إنشاء
  /// محادثة مالوش رسالة.
  Stream<Map<String, dynamic>> get chatChanges => _chatChanges.stream;

  RealtimeChannel? _channel;
  String? _uid;
  int _generation = 0;

  /// هل القناة مشتركة فعلًا دلوقتي؟ بتتظبط من رد subscribe نفسه، مش من
  /// وجود الكائن — عشان الكائن بيفضل موجود بعد ما القناة تموت.
  bool _subscribed = false;

  /// إعادة الاشتراك التلقائي: مؤقت الباك أوف وعدّاد المحاولات.
  Timer? _resubscribeTimer;
  int _resubscribeAttempt = 0;

  /// نبضة الحياة: بتكشف القناة الميتة قبل ما المستخدم يحس بالصمت.
  Timer? _heartbeat;
  int _missedBeats = 0;
  static const Duration _heartbeatEvery = Duration(seconds: 20); // design-lint: ok (مدة شبكة/باك أوف، مش حركة واجهة)
  static const Duration _maxResubscribeDelay = Duration(seconds: 60); // design-lint: ok (مدة شبكة/باك أوف، مش حركة واجهة)

  /// اشتغلنا مرة على الأقل في العمر ده. أول اشتراك مش «إعادة اتصال»،
  /// فمش بنبعت حدث reconnect؛ أي اشتراك بعده إعادة اتصال بيعمل refetch.
  bool _everConnected = false;

  /// فحص الشبكة بعد ما الاشتراك يقع، وإعادة الفحص طول ما إحنا أوفلاين.
  Timer? _linkCheck;
  Timer? _linkRetry;

  /// هل قناة user:<uid> مشتركة فعلًا دلوقتي؟
  ///
  /// بيتقرأ من الأماكن اللي بتستخدم القناة كشبكة أمان (قراءة جدول المكالمات
  /// مثلًا): طول ما الاشتراك سليم مفيش داعي نضرب السيرفر كل شوية.
  bool get isConnected => _connectedOnce;

  /// اشتركنا مرة واحدة على الأقل من أول التشغيل. بتفرّق بين «القناة لسه
  /// بتشترك» و«القناة كانت شغالة ووقعت»: الأولى مش سبب لـpoll سريع.
  bool get everConnected => _everConnected;

  bool _connectedOnce = false;

  static Map<String, dynamic> payloadOf(Map<String, dynamic> event) {
    final nested = event['payload'];
    return nested is Map ? Map<String, dynamic>.from(nested) : event;
  }

  Future<void> useUser(String? uid) async {
    if (uid == null) {
      if (_uid == null) return;
      _generation++;
      _uid = null;
      _stopTimers();
      _subscribed = false;
      _connectedOnce = false;
      _everConnected = false;
      final previous = _channel;
      _channel = null;
      if (previous != null) {
        try {
          await Supabase.instance.client.removeChannel(previous);
        } catch (_) {
          // ممكن يكون اتقفل بالفعل.
        }
      }
      return;
    }
    final sameUser = uid == _uid;
    // نفس المستخدم وقناته شغالة فعلًا: مفيش حاجة تتعمل.
    if (sameUser && _channel != null && _subscribed) return;
    // غير كده — مستخدم جديد، أو نفس المستخدم وقناته ماتت (أو ما اشتركتش
    // أصلًا) — بنعيد الاشتراك. الرجوع بدري هنا كان بيسيب التطبيق أصم
    // للأبد بعد أول مرة القناة تقع.
    final generation = ++_generation;
    _uid = uid;
    _stopTimers();
    _subscribed = false;
    _connectedOnce = false;
    _resubscribeAttempt = 0;
    if (!sameUser) _everConnected = false;
    final previous = _channel;
    _channel = null;
    if (previous != null) {
      try {
        await Supabase.instance.client.removeChannel(previous);
      } catch (_) {
        // ممكن يكون اتقفل بالفعل.
      }
    }
    if (generation != _generation) return;
    _openChannel(generation);
  }

  /// بتفتح قناة `user:<uid>` جديدة وبتشترك. منفصلة عن [useUser] عشان
  /// إعادة الاشتراك التلقائي تستخدمها من غير ما تعمل دورة حياة كاملة.
  void _openChannel(int generation) {
    final uid = _uid;
    if (uid == null || generation != _generation) return;
    try {
      final channel = Supabase.instance.client.channel(
        'user:$uid',
        opts: const RealtimeChannelConfig(private: true),
      );
      _channel = channel;
      channel
          .onBroadcast(
              event: 'message_changed',
              callback: (event) {
                if (generation == _generation) _messages.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'call_changed',
              callback: (event) {
                if (generation == _generation) _calls.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'delivery_receipt',
              callback: (event) {
                if (generation == _generation) _receipts.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'read_receipt',
              callback: (event) {
                if (generation == _generation) _receipts.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'chat_changed',
              callback: (event) {
                if (generation == _generation) {
                  _chatChanges.add(payloadOf(event));
                }
              })
          // نفس القناة، عكس الحدث: المحادثة دي بقت مش بتاعتي (اتشلت من
          // مجموعة). `chat_changed` مش بتوصل للعضو اللي اتشال — التريجر
          // بيبعت على قناة المحادثة، واللي مبقاش عضو مبقاش يستقبل عليها.
          // القايمة بتقرا الصف بعد الإشارة، و`loadChat` بترجّع null، فالصف
          // بيتشال. (شوف: supabase/patch_187_member_removed_signal.sql)
          .onBroadcast(
              event: 'chat_removed',
              callback: (event) {
                if (generation == _generation) {
                  _chatChanges.add(payloadOf(event));
                }
              })
          .subscribe((status, _) {
        if (generation != _generation) return;
        if (status == RealtimeSubscribeStatus.subscribed) {
          _onSubscribed(generation);
          return;
        }
        if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut ||
            status == RealtimeSubscribeStatus.closed) {
          _onChannelDown(generation);
        }
      });
    } catch (_) {
      if (generation == _generation) {
        _channel = null;
        _onChannelDown(generation);
      }
    }
  }

  /// الاشتراك نجح (أول مرة أو بعد إعادة اتصال).
  void _onSubscribed(int generation) {
    if (generation != _generation) return;
    _subscribed = true;
    _missedBeats = 0;
    _resubscribeAttempt = 0;
    _resubscribeTimer?.cancel();
    _resubscribeTimer = null;
    _linkCheck?.cancel();
    _linkCheck = null;
    _linkRetry?.cancel();
    _linkRetry = null;
    // رجعنا متصلين: بنعلنها قبل أي حاجة عشان الطابور يتفرّغ.
    NetworkStatus.instance.reportLink(online: true);
    _connectedOnce = true;
    // إعادة اتصال (مش أول اشتراك): اللي فات أثناء الانقطاع لازم يتجاب.
    // القايمة والمحادثة المفتوحة بيسمعوا للحدث ده وبيعملوا refetch.
    if (_everConnected) {
      final uid = _uid;
      if (uid != null) _connected.add(uid);
    }
    _everConnected = true;
    _startHeartbeat(generation);
  }

  /// القناة وقعت: بنعلنها، بنفحص الشبكة، وبنعيد الاشتراك بـباك أوف.
  void _onChannelDown(int generation) {
    if (generation != _generation) return;
    _subscribed = false;
    _connectedOnce = false;
    // النبضة بتتقفل هنا: مهمتها كشف الموت *وأنا مشترك*. بعد ما القناة
    // وقعت، إعادة الاشتراك هي اللي مسؤولة (وبتشتغل بنبضتها من جديد).
    _heartbeat?.cancel();
    _heartbeat = null;
    _missedBeats = 0;
    // الاشتراك وقع: ممكن تكون الشبكة قطعت (طيران) وممكن الوب
    // سوكت بس هو اللي ممنوع والنت شغال. فحص خفيف بعد لحظة
    // بيفرّق بينهم — ولو النت قاطع بنعلنه عشان الإرسال يدخل
    // الطابور فورًا بدل ما يستنى ٢٠ ثانية لكل رسالة.
    _scheduleLinkCheck(generation);
    _resubscribe(generation);
  }

  /// بتجدول إعادة اشتراك واحدة. الباك أوف: ٢، ٤، ٨، ١٦، ٣٢، وبعدها ٦٠
  /// ثانية كسقف. السقف مش صغير بالعمد: السوكيت بيعيد الاتصال لوحده،
  /// وإحنا مش عايزين نعمل قناة جديدة كل ثانيتين على شبكة بتقطّع.
  void _resubscribe(int generation) {
    if (generation != _generation || _uid == null) return;
    // واحد بس في الطريق — الاشتراك بيرمي أكتر من حالة في التتابع.
    if (_resubscribeTimer != null) return;
    final attempt = _resubscribeAttempt++;
    final shift = attempt > 4 ? 4 : attempt;
    var delay = Duration(seconds: 2 * (1 << shift)); // design-lint: ok (مدة شبكة/باك أوف، مش حركة واجهة)
    if (delay > _maxResubscribeDelay) delay = _maxResubscribeDelay;
    _resubscribeTimer = Timer(delay, () { // design-lint: ok (باك أوف شبكة، مش حركة)
      _resubscribeTimer = null;
      unawaited(_reconnectNow(generation));
    });
  }

  Future<void> _reconnectNow(int generation) async {
    if (generation != _generation || _uid == null) return;
    final previous = _channel;
    _channel = null;
    if (previous != null) {
      try {
        await Supabase.instance.client.removeChannel(previous);
      } catch (_) {
        // ممكن يكون اتقفل بالفعل.
      }
    }
    if (generation != _generation) return;
    _openChannel(generation);
  }

  /// نبضة حياة كل ٢٠ ثانية.
  ///
  /// ليه: القناة ممكن تموت من غير ما الـsubscribe callback يتبعت (سوكيت
  /// نص-مفتوح، تبويب نام، شبكة موبايل بدّلت). في الحالة دي الكود بيفضل
  /// فاكر نفسه مشترك والنبض بيوقف ساكت. النبضة بتقارن الحقيقة بالسوكيت.
  void _startHeartbeat(int generation) {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(_heartbeatEvery, (_) { // design-lint: ok (نبضة حياة، مش حركة)
      if (generation != _generation || _uid == null) return;
      final socketUp = Supabase.instance.client.realtime.isConnected;
      if (socketUp && _subscribed) {
        _missedBeats = 0;
        return;
      }
      if (!socketUp) {
        // السوكيت نفسه قاطع: RealtimeClient بيعيد الاتصال لوحده والقناة
        // بترجع تشترك لوحدها. مش بنعمل قنوات جديدة على نت قاطع.
        _missedBeats = 0;
        return;
      }
      _missedBeats++;
      // نبضة واحدة بايظة مش كفاية: السوكيت بيعيد الاتصال لوحده في ثانية،
      // والاشتراك بيرجع من غير تدخل. تنتين ورا بعض = القناة ميتة فعلًا.
      if (_missedBeats < 2) return;
      _missedBeats = 0;
      _subscribed = false;
      _resubscribe(generation);
    });
  }

  void _stopTimers() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _resubscribeTimer?.cancel();
    _resubscribeTimer = null;
    _linkCheck?.cancel();
    _linkCheck = null;
    _linkRetry?.cancel();
    _linkRetry = null;
    _missedBeats = 0;
  }

  /// فحص الشبكة بعد وقوع الاشتراك، وإعادة الفحص طول ما إحنا أوفلاين.
  ///
  /// ليه تأخير؟ الاشتراك بيقع ويتصل تاني في ثانية على شبكة عادية، ومش
  /// عايزين الشريط يرفّ كل شوية. تلات ثواني كفاية نعرف إنها قطعة حقيقية.
  void _scheduleLinkCheck(int generation) {
    // على الويب المتصفح بيقول الحالة بنفسه؛ مفيش فحص هنا.
    if (kIsWeb) return;
    _linkCheck?.cancel();
    _linkCheck = Timer(const Duration(seconds: 3), () async { // design-lint: ok (مهلة شبكة، مش حركة)
      if (generation != _generation) return;
      final online = await probeLink();
      if (generation != _generation) return;
      NetworkStatus.instance.reportLink(online: online);
      if (online) return;
      // لسه أوفلاين: بنعيد الفحص كل ١٥ ثانية. السوكيت ممكن ياخد وقت
      // أطول من المستخدم، والرسايل المستنية محتاجة تعرف بسرعة.
      _linkRetry?.cancel();
      _linkRetry = Timer.periodic(const Duration(seconds: 15), (_) async { // design-lint: ok (مهلة شبكة، مش حركة)
        if (generation != _generation) {
          _linkRetry?.cancel();
          _linkRetry = null;
          return;
        }
        final back = await probeLink();
        if (generation != _generation) return;
        if (!back) return;
        _linkRetry?.cancel();
        _linkRetry = null;
        NetworkStatus.instance.reportLink(online: true);
      });
    });
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_repository.dart';
import 'signed_url_cache.dart';
import '../domain/models/avatar_update.dart';

/// مصدر واحد لصور البروفايلات وصور الجروبات في التطبيق كله.
///
/// ليه مش كل شاشة بتسأل لوحدها؟ لأن الصورة بتتغير من حساب تاني، ولازم
/// تتغير عندك **وانت فاتح التطبيق** (زي واتساب). الشاشات بتقرا من هنا،
/// والـ realtime بيحدّث هنا مرة واحدة، فكل الأماكن بتتغير مع بعض:
/// قايمة المحادثات، هيدر المحادثة، شاشة المكالمة، شيت المعلومات.
///
/// المسار اللي بيتخزن هو مسار التخزين (`avatar/<uid>/<file>`)، مش لينك:
/// اللينك بيتجاب وقت العرض وبيموت بعد ١٥ دقيقة.
class AvatarStore {
  AvatarStore._();

  /// نسخة مستقلة للاختبارات: التست محتاج «إقلاع جديد» (زي reload) من غير
  /// ما يلمس [instance] اللي الشاشات شايفاه.
  @visibleForTesting
  AvatarStore.forTest();

  static final AvatarStore instance = AvatarStore._();

  /// مسار صورة كل مستخدم زي ما وصلنا آخر مرة.
  final Map<String, String?> _userPaths = <String, String?>{};

  /// مسار صورة كل جروب.
  final Map<String, String?> _chatPaths = <String, String?>{};

  /// عدّاد بيتزوّد مع كل تغيير — الودجتس بتسمع عليه وتعيد البناء.
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  final Map<String, Future<String?>> _inflight = <String, Future<String?>>{};

  /// المستخدمين اللي أكّدنا مسار صورتهم من السيرفر في الجلسة دي.
  ///
  /// مش بيتحفظ على الجهاز: ده «تحقق»، مش «معرفة». جلسة جديدة = تحقق
  /// جديد. بيمنع كل رسمة من نداء شبكة، وفي نفس الوقت بيضمن إن المسار
  /// المحفوظ بيتأكد مرة على الأقل كل جلسة — المسار القديم كان بيفضل
  /// محفوظ للأبد، فالصورة اللي الشخص غيّرها ما كانتش توصل خالص.
  final Set<String> _verifiedThisSession = <String>{};

  /// سلسلة التحققات في الخلفية: واحد ورا التاني مش كلهم مع بعض، عشان
  /// فتح القايمة ما يبقاش عشرين طلب في نفس اللحظة.
  Future<void> _verifications = Future<void>.value();

  /// آخر تحقق خلص (تست: بنستناه بدل `pump` عشوائي).
  @visibleForTesting
  Future<void> get verificationsDone => _verifications;

  ChatRepository? _repository;
  StreamSubscription<AvatarUpdate>? _sub;
  bool _started = false;
  int _scope = 0;
  bool get started => _started;

  /// مسارات الصور محفوظة على الجهاز: بعد reload المتجر بيبدأ فاضي، وكل
  /// صورة كانت بتستنى `resolveUser` (نداء شبكة لكل شخص) — ٦–٨ ثواني
  /// أيقونة رمادية على كل أفاتار في القايمة. بالمسارات المحفوظة الصورة
  /// بتتقرا من كاش القرص فورًا، والشبكة بس بتحدّث لو اتغيّرت.
  static const String _userPathsKey = 'avatar_user_paths_v1';
  static const String _chatPathsKey = 'avatar_chat_paths_v1';

  /// بيتنادى مرة واحدة بعد الدخول، وبيتقفل عند الخروج.
  void start(ChatRepository repository) {
    _repository = repository;
    if (_started) return;
    _started = true;
    // المسارات المحفوظة بتوصل قبل أي شبكة؛ الودجتس بتعيد السؤال بالـbump
    // اللي جوه [_hydrate] لما توصل.
    _hydrating = _hydrate();
    try {
      _sub = repository.watchAvatarUpdates().listen(
        _apply,
        onError: (Object error) {
          // الـ realtime مش حرج: الصور بتظهر من البيانات العادية،
          // والتحديث الفوري بيرجع لوحده لما القناة تعيد الاتصال. بس
          // السكوت التام كان بيخلّي وقوع القناة غير معروف خالص.
          debugPrint('avatar realtime: القناة وقعت: $error');
        },
      );
    } catch (_) {
      // ريبو من غير realtime (اختبارات) — مفيش اشتراك
    }
    // الودجتس اللي اتركّبت قبل ما المتجر يبدأ سألت ومالقتش مسار وفضلت
    // على الافتراضي. النبضة دي هي اللي بتخليها تعيد السؤال مرة واحدة،
    // بدل ما تحتاج مؤقت أو إعادة بناء من برّه.
    _bump();
  }

  void stop() {
    _started = false;
    _scope++;
    // الخروج بيمسح المحفوظ كمان: الحساب التاني على نفس الجهاز ما يورثش
    // صور الحساب الأول. بيتسلسل بعد الكتابات اللي في الطريق عشان ما حدش
    // يعيد حفظ الخريطة بعد المسح.
    _writeChain = _writeChain.then((_) => _forgetStored());
    // وكاش لينكات الصور الموقّعة كمان: اللينك موقّع لحساب معيّن.
    unawaited(SignedUrlCache.instance.clear());
    final sub = _sub;
    _sub = null;
    unawaited(sub?.cancel());
    _userPaths.clear();
    _chatPaths.clear();
    _inflight.clear();
    _verifiedThisSession.clear();
    _repository = null;
    _bump();
  }

  /// التطبيق رجع للمقدمة: الصور اللي على الشاشة بتتأكد من السيرفر مرة
  /// واحدة. الودجتس الحيّة هي اللي بتسأل بعد النبضة، فمفيش نداء لكل
  /// الأشخاص المعروفين على الجهاز — بس اللي ظاهر قدام المستخدم.
  void refreshOnResume() {
    if (!_started) return;
    if (_verifiedThisSession.isEmpty) return;
    _verifiedThisSession.clear();
    _bump();
  }

  void _apply(AvatarUpdate update) {
    final uid = update.uid;
    if (uid != null) {
      setUser(uid, update.path);
      return;
    }
    final chatId = update.chatId;
    if (chatId != null) setChat(chatId, update.path);
  }

  /// تحديث محلي (بعد ما أنا نفسي أرفع صورة، أو لما بيانات الشاشة
  /// توصل بمسار أحدث).
  void setUser(String uid, String? path) {
    if (uid.isEmpty) return;
    if (_userPaths.containsKey(uid) && _userPaths[uid] == path) return;
    _userPaths[uid] = path;
    _persist();
    _bump();
    // اللينك الموقّع بيتجاب دلوقتي مش وقت أول رسم: المسار لسه واصل من
    // الشبكة/الريل تايم، فبنستغل الفرصة ونملأ الكاش قبل ما الودجت يسأل.
    // `unawaited` مقصودة — مسار فتح الشات ما بيستناش حاجة هنا.
    if (path != null && path.isNotEmpty) {
      unawaited(SignedUrlCache.instance.get(path));
    }
  }

  void setChat(String chatId, String? path) {
    if (chatId.isEmpty) return;
    if (_chatPaths.containsKey(chatId) && _chatPaths[chatId] == path) return;
    _chatPaths[chatId] = path;
    _persist();
    _bump();
  }

  /// آخر مسار معروف لمستخدم من غير أي شبكة.
  String? userPath(String uid) {
    if (uid.isEmpty) return null;
    return _userPaths[uid];
  }

  bool hasUser(String uid) => _userPaths.containsKey(uid);

  bool hasChat(String chatId) => _chatPaths.containsKey(chatId);

  String? chatPath(String chatId) {
    if (chatId.isEmpty) return null;
    return _chatPaths[chatId];
  }

  /// مسار صورة المستخدم، ولو مش معروف بنسأل `profiles_public` مرة واحدة
  /// وبنحتفظ بالنتيجة. النداءات المتزامنة بتتجمّع في نفس الـ future.
  Future<String?> resolveUser(String uid) async {
    if (uid.isEmpty) return null;
    // المسار المعروف بيوقف السؤال — لكن **null مش مسار**. القيمة null
    // معناها «آخر مرة سألنا كان مفيش صورة»، وممكن يكون الشخص حطّ صورة
    // بعدها. اعتبارها إجابة نهائية هو اللي كان بيخلي صور الناس ما تظهرش
    // خالص: القايمة بتتخزن على الجهاز، والشخص يحط صورة، والتطبيق يفضل
    // يعرض الأيقونة الافتراضية للأبد من غير ما يسأل تاني.
    final String? known = _userPaths[uid];
    if (known != null) {
      // المسار المعروف بيرجع فورًا (الصورة المعروضة ما تختفيش وهي بتتأكد)،
      // ومرة واحدة في الجلسة بنسأل السيرفر في الخلفية: صورة الشخص اللي
      // غيّرها كانت بتفضل قديمة للأبد لأن المسار محفوظ على الجهاز.
      if (_verifiedThisSession.add(uid)) {
        _verifications = _verifications.then((_) => _refreshUser(uid));
      }
      return known;
    }
    final existing = _inflight[uid];
    if (existing != null) return existing;
    final repository = _repository;
    if (repository == null) return null;
    final scope = _scope;
    final future = () async {
      try {
        final path = await repository.publicAvatarPath(uid);
        if (scope != _scope) return null;
        // ممكن الـ realtime يكون وصل أحدث وهي في الطريق — فبنحترم أي مسار
        // موجود. لكن **null المحفوظ مش مسار**: معناه «آخر مرة كان مفيش
        // صورة»، فالسؤال اللي جاي لازم يكتب النتيجة الجديدة، وإلا الصورة
        // الجديدة تضيع والإجابة تفضل null للأبد.
        if (_userPaths[uid] == null) {
          _userPaths[uid] = path;
          // اللي اتعلم من الشبكة بيتحفظ زي اللي اتعلم من الداتا، عشان
          // الـreload الجاي ما يسألش تاني.
          if (path != null) _persist();
        }
        // السؤال ده نفسه هو تحقق الجلسة: مش محتاجين واحد تاني وراه.
        _verifiedThisSession.add(uid);
        return _userPaths[uid];
      } catch (_) {
        return null;
      }
    }();
    _inflight[uid] = future;
    try {
      return await future;
    } finally {
      if (identical(_inflight[uid], future)) _inflight.remove(uid);
    }
  }

  /// إعادة سؤال السيرفر عن مسار معروف، وتحديث المتجر لو اتغير.
  ///
  /// الإجابة اللي بتوصل هنا هي اللي بتحكم: صورة جديدة، أو صورة اتشالت
  /// (null)، أو نفس المسار (مفيش تغيير).
  Future<void> _refreshUser(String uid) async {
    final repository = _repository;
    if (repository == null) return;
    final scope = _scope;
    try {
      final String? path = await repository.publicAvatarPath(uid);
      if (scope != _scope) return;
      if (_userPaths[uid] == path) return;
      _userPaths[uid] = path;
      // [_persist] بيكتب المسارات بس، فالـnull هنا بيشيل المسار القديم من
      // التخزين بدل ما يسيبه يظهر تاني في الفتحة الجاية.
      _persist();
      _bump();
    } catch (_) {
      // فشل الشبكة مش دليل إن الصورة اتغيرت: المعروض بيفضل زي ما هو،
      // وبنشيل علامة «اتحقق» عشان أول نداء جاي يعيد المحاولة.
      _verifiedThisSession.remove(uid);
    }
  }

  void _bump() => version.value = version.value + 1;

  // ------------------------------------------------------- التخزين المحلي

  Future<void>? _hydrating;
  Future<void> _writeChain = Future<void>.value();

  /// جاهزية قراءة المسارات المحفوظة (تست: بنستناها بدل `pump` عشوائي).
  @visibleForTesting
  Future<void> get hydrationDone => _hydrating ?? Future<void>.value();

  /// كتابات التخزين اللي اتجدولت (تست: بنستناها قبل ما نقرا الـprefs).
  @visibleForTesting
  Future<void> get writesDone => _writeChain;

  Future<void> _hydrate() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      bool changed = false;
      if (_mergeStored(_userPaths, prefs.getString(_userPathsKey))) {
        changed = true;
      }
      if (_mergeStored(_chatPaths, prefs.getString(_chatPathsKey))) {
        changed = true;
      }
      if (changed) _bump();
    } catch (_) {
      // مفيش تخزين (اختبار/منصة غريبة): بنكمل بالشبكة زي الأول.
    }
  }

  /// بيدمج JSON محفوظ في الخريطة. المحفوظ ما بيغطّيش اللي في الذاكرة
  /// (الذاكرة أحدث دايمًا: ممكن يكون صورة اتغيّرت في الجلسة دي).
  bool _mergeStored(Map<String, String?> into, String? raw) {
    if (raw == null || raw.isEmpty) return false;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      bool changed = false;
      decoded.forEach((Object? key, Object? value) {
        if (key is! String || key.isEmpty) return;
        if (into.containsKey(key)) return;
        into[key] = value is String && value.isNotEmpty ? value : null;
        changed = true;
      });
      return changed;
    } catch (_) {
      return false;
    }
  }

  void _persist() {
    // بنحفظ المسارات بس. «مفيش صورة» مش حقيقة دائمة: لو اتخزنت، التطبيق
    // بيفتح تاني ويلاقي null محفوظ فمايسألش السيرفر أبدًا، وصورة الشخص
    // اللي حطها بعد كده ما تظهرش.
    final String users = jsonEncode(<String, String>{
      for (final MapEntry<String, String?> entry in _userPaths.entries)
        if (entry.value != null) entry.key: entry.value!,
    });
    final String chats = jsonEncode(<String, String>{
      for (final MapEntry<String, String?> entry in _chatPaths.entries)
        if (entry.value != null) entry.key: entry.value!,
    });
    _writeChain = _writeChain.then((_) async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userPathsKey, users);
        await prefs.setString(_chatPathsKey, chats);
      } catch (_) {
        // مفيش تخزين: الصور بتشتغل من الشبكة زي الأول.
      }
    });
  }

  Future<void> _forgetStored() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userPathsKey);
      await prefs.remove(_chatPathsKey);
    } catch (_) {
      // مفيش تخزين.
    }
  }
}

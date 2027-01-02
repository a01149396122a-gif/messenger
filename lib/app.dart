import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'design/app_motion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/app_route_observer.dart';
import 'data/auto_download_settings.dart';
import 'data/app_lock_service.dart';
import 'data/auth_service.dart';
import 'data/session_expiry.dart';
import 'data/media_service.dart';
import 'data/boot_reload.dart';
import 'data/avatar_store.dart';
import 'data/chat_list_cache.dart';
import 'data/account_wipe_guard.dart';
import 'data/app_version.dart';
import 'data/app_settings.dart';
import 'data/chat_repository.dart';
import 'data/invite_state_cache.dart';
import 'data/outbox_flusher.dart';
import './domain/models/app_user.dart';
import 'data/local_message_store.dart';
import 'data/media_cache.dart';
import 'data/notification_service.dart';
import 'data/push_service.dart';
import 'data/offline_error.dart';
import 'data/network_status.dart';
import 'data/outbox.dart';
import 'data/perf_log.dart';
import 'data/profile_cache.dart';
import 'data/presence_service.dart';
import 'data/self_setup_channel.dart';
import 'data/theme_mode_service.dart';
import 'data/delivery_marker.dart';
import 'data/user_realtime.dart';
import 'data/supabase_chat_repository.dart';
import 'config/features.dart';
import 'data/account_state.dart';
import 'data/draft_store.dart';
import 'data/link_preview_service.dart';
import 'data/privacy_presence_cache.dart';
import 'design/widgets/app_filled_button.dart';
import 'features/account/account_state_gate.dart';
import 'features/auth/invite_code_dialog.dart';
import 'features/auth/invite_lock_banner.dart';
import 'features/auth/new_password_screen.dart';
import 'features/auth/profile_setup_screen.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/calls/call_foreground_guard.dart';
import 'features/calls/call_kit_service.dart';
import 'features/calls/call_navigator.dart';
import 'features/calls/call_service.dart';
import 'features/chats/chat_list_screen.dart';
import 'features/lock/app_lock_gate.dart';
import 'features/update/update_gate.dart';
import 'design/app_design.dart';
import 'design/app_text_scale.dart';
import 'theme/app_theme.dart';
import 'theme/palette_store.dart';
import 'theme/arabic_material_localizations.dart';

class MessengerApp extends StatelessWidget {
  const MessengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // الوضع الافتراضي داكن، والفاتح/حسب النظام اختياري من الإعدادات.
    //
    // السمة بتتبني من `PaletteStore.current` و`activeDesign` (شوف
    // AppTheme.dark)، فلازم الماتيريال آب يعيد البناء لما يتغيّروا — غير
    // كده اختيار الباليت بيتحفظ ويبان في شاشة المظهر بس، وألوان التطبيق
    // مابتتغيّرش غير بعد إعادة تشغيل.
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        ThemeModeService.instance.mode,
        PaletteStore.current,
        activeDesign,
      ]),
      builder: (context, _) => MaterialApp(
        title: appBranding.appName,
        // زر الرجوع الافتراضي يقول «رجوع» لقارئ الشاشة زي زر المحادثة.
        // التطبيق عربي بس: من غير locale صريح فلاتر بياخد لغة النظام، وعلى
        // الويب بقت en-US — وده اللي بيخلّي الصفحة تعلن lang=en-US واتجاهها
        // ltr (سكرول القوايم والاتجاه العام بيتأثروا).
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          ArabicMaterialLocalizations.delegate,
          ArabicCupertinoLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        debugShowCheckedModeBanner: false,
        // شاشة المكالمة بتتفتح من هنا (بث وارد أو إشعار مكالمة).
        navigatorKey: callNavigatorKey,
        // المحادثة بتعرف من هنا امتى بقت هي اللي قدام المستخدم (شوف
        // appRouteObserver): من غيره إشعارات بتوصل عن شات مفتوح قدامه.
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeModeService.instance.mode.value,
        // تبديل الوضع/الباليت بيمشي على مدة الحركة (320ms) مش الافتراضي.
        themeAnimationDuration: activeDesign.value.effectiveMotion.slow,
        themeAnimationCurve: activeDesign.value.effectiveMotion.standardCurve,
        // RTL من أول يوم
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          // التولتيب: الافتراضي أبيض على أسود، فكان بيطلع صندوق أبيض بيغطي
          // الهيدر الغامق. بنلوّنه من باليت التطبيق في الوضعين.
          child: Theme(
            data: Theme.of(context).copyWith(
              tooltipTheme: TooltipThemeData(
                decoration: BoxDecoration(
                  color: context.colors.card,
                  borderRadius: BorderRadius.circular(Radii.r8),
                  border: Border.all(color: context.colors.border),
                ),
                textStyle: context.typography.meta
                    .copyWith(color: context.colors.textPrimary),
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u12,
                  vertical: Space.u8,
                ),
              ),
            ),
            // تكبير الخط على مستوى التطبيق: خط النظام × إعداد التطبيق.
            // بوابة التحديث حوالين كل الشاشات: بتقرا app_config وتنبّه لو
            // فيه نسخة أحدث، وتقفل بس لو النسخة دي مش مسموحة خلاص.
            child: AppTextScale(
              child: CallScreenHost(
                // بوابة القفل جوّه حاضنة المكالمات وفوق كل الشاشات: القفل
                // بيغطي المحتوى، والمكالمة الواردة بتفضل تظهر فوقه.
                child: AppLockGate(
                  child: UpdateGate(
                    // بوابة حالة الحساب: الحظر بيغطي كل الشاشات، والتعليق
                    // بيحط شريط «قراءة بس» فوق أي route.
                    child: AccountStateGate(
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        home: const AuthGate(),
      ),
    );
  }
}

/// بيقرر يعرض إيه: تسجيل دخول / استكمال بروفايل / قائمة المحادثات.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  final AuthService _auth = AuthService();
  final ChatRepository _repository = SupabaseChatRepository();

  User? _user;
  Future<AppUser?>? _profileFuture;
  Future<bool?>? _inviteFuture;
  String? _invitePromptHandledFor;

  /// آخر بروفايل محفوظ على الجهاز. بيتعرض لحد ما السيرفر يرد، عشان
  /// الشاشة تفتح على المحادثات بدل حلقة انتظار.
  AppUser? _fastProfile;

  /// آخر محاولة لتحميل البروفايل فشلت (شبكة). بيتحكم في إعادة المحاولة
  /// التلقائية لما الشبكة ترجع.
  bool _profileFailed = false;

  /// الجلسة خلصت لوحدها (توكن/refresh token رفضه السيرفر) من غير ما
  /// المستخدم يدوس خروج. بنقولها في شاشة الدخول بدل ما الشاشة تتقلب له
  /// من غير أي كلمة.
  bool _sessionEnded = false;

  /// شفنا مستخدم في الجلسة دي؟ بيقيس الفرق بين «خرج» و«لسه ما عرفناش».
  ///
  /// وقت الإقلاع `_auth.currentUser` بيكون null والجلسة لسه بترجع، فمسح
  /// الطابور والكاش على الحالة دي معناه محو الرسايل المستنية في كل مرة
  /// التطبيق يفتح.
  bool _hadUser = false;
  StreamSubscription<AuthState>? _sub;
  StreamSubscription<bool>? _networkSub;
  StreamSubscription<AuthState>? _recoverySub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // جلسة ميتة والسيرفر بيقول `not_signed_in`: خروج نظيف من أي شاشة.
    // المستمع تحت بيودّي المستخدم لشاشة الدخول.
    MediaService.onSessionExpired = _endSession;
    // ونفس الحكاية لأي نداء مصادَق بيرجع 401 (الإقلاع، القايمة،
    // الفلاجز): كان بيفضل يعيد المحاولة للأبد بتوكن مرفوض — ١٥ طلب
    // فاشل في ٤٥ ثانية على باقة المستخدم ومفيش شاشة دخول.
    SessionExpiry.onExpired = _endSession;
    // الضبط الذاتي — صفر تدخّل من المستخدم:
    // ١) خدمة أمامية شغّالة طول المكالمة بس، بتتظبط لوحدها.
    // ٢) فحص صلاحية الشاشة الكاملة في الخلفية؛ لو ناقصة بتتسجل في اللوج
    //    بس، ومفيش أي كارت أو طلب.
    CallForegroundGuard.instance.start(CallService.instance);
    // القفل بيوقف نبضة «أنا هنا»: حد يشوفك أونلاين والتطبيق مقفول قدامك
    // معناه إنه فاكرك شايف الرسالة. أول ما تفتح القفل بترجع النبضة.
    AppLockService.instance.locked.addListener(_onLockChanged);
    unawaited(SelfSetupChannel.logFullScreenIntent());
    _user = _auth.currentUser;
    // رقم البناء لسجلات الأخطاء: من غيره كل صف بيقول app_build: 0.
    unawaited(AppVersion.warmUp());
    _loadProfile();
    // أول ما الشبكة ترجع بنعيد تحميل البروفايل لو كان فشل: من غير كده
    // المستخدم قاعد على شاشة خطأ والرسايل المستنية محفوظة ومش بتتبعت.
    NetworkStatus.instance.start();
    _networkSub = NetworkStatus.instance.changes.listen((online) {
      if (!mounted || !online) return;
      if (_profileFuture == null) return;
      setState(() => _loadProfile());
    });
    _sub = _auth.authStateChanges.listen((state) {
      if (!mounted) return;
      final nextUser = state.session?.user;
      // أول حدث في الستريم هو الجلسة الحالية نفسها (بيوصل لحظة الاشتراك).
      // لو نفس المستخدم، البروفايل وكود التفعيل اللي اتطلبوا في initState
      // كفاية — الطلب التاني كان بيضاعف أول حاجات الإقلاع ببلاش.
      if (nextUser?.id == _user?.id) return;
      // خروج يدوي (زرار، حذف حساب، استرجاع قفل) مش «جلسة خلصت»: بنشوف
      // الوقت كمان لأن حدث الخروج في الستريم بيوصل بعد ما signOut ترجع.
      final endedOnItsOwn = nextUser == null &&
          _user != null &&
          !AuthService.signingOutManually &&
          !AuthService.signOutWasManualRecently;
      final signedOut = nextUser == null && _user != null;
      setState(() {
        _invitePromptHandledFor = null;
        _inviteFuture = null;
        _user = nextUser;
        _profileFuture = null;
        if (endedOnItsOwn) _sessionEnded = true;
        if (nextUser != null) _sessionEnded = false;
        // جلسة جديدة = العلم القديم مالوش لازمة، وإلا أول 401 في الجلسة
        // الجديدة كان هيتقري كأنه جلسة ماتت خلاص.
        if (nextUser != null) SessionExpiry.reset();
      });
      // الخروج بيغيّر شاشة الجذر، لكن المسارات اللي اتعملها push (الإعدادات،
      // البروفايل، الحوارات) بتفضل فوقها في الـNavigator — وده اللي كان
      // بيسيب حقول الدخول (والباسورد) في الشجرة وبيكدّس عقد في DOM على الويب.
      // بنرجّع الستاك للجذر بعد الفريم اللي شال الجلسة.
      if (signedOut) {
        // تنضيف حالة الحساب اللي خرج من الذاكرة.
        //
        // قبل كده كانت بتفضل زي ما هي، فحساب تاني على نفس الجهاز بيورث:
        // ظهور الحضور اللي الحساب الأول ظبطه (PrivacyPresenceCache)، وحالة
        // الحظر/التعليق (AccountStateService)، ومعاينات الروابط، ومسودات
        // الحساب السابق (DraftStore). كلهم بيانات حساب مش بيانات جهاز.
        PrivacyPresenceCache.instance.reset();
        AccountStateService.instance.state.value = AccountState.active;
        unawaited(DraftStore.clearAllUsers());
        LinkPreviewService.instance.clearMemoryCache();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final navigator = Navigator.of(context);
          if (navigator.canPop()) {
            navigator.popUntil((route) => route.isFirst);
          }
        });
      }
      _loadProfile();
    });

    // رجوع المستخدم من لينك استرجاع كلمة السر: جلسة مؤقتة بتسمح بتغيير
    // الباسورد بس، فبنفتح شاشة كلمة سر جديدة. المفتاح مفتوح على الويب
    // (شوف passwordResetWithLink)، وعلى الموبايل اللينك بيفتح نسخة الويب.
    if (passwordResetWithLink) {
      _recoverySub = _auth.recoveryEvents.listen((_) => _openNewPassword());
    }
  }

  /// جلسة ماتت: خروج نظيف مرة واحدة، والمستمع فوق بيودّي المستخدم
  /// لشاشة الدخول. `signOut` بيمسح التوكن من الذاكرة ومن التخزين المحلي،
  /// فمافيش طلب تاني بيطلع بيه.
  void _endSession() {
    if (!mounted) return;
    setState(() => _sessionEnded = true);
    unawaited(_auth.signOut());
  }

  /// شاشة كلمة سر جديدة بعد اللينك (الويب).
  void _openNewPassword() {
    final navigator = callNavigatorKey.currentState;
    if (navigator == null) return;
    navigator.push(AppPageRoute<void>(
      builder: (_) => NewPasswordScreen(auth: _auth),
    ));
  }

  /// البروفايل: من السيرفر، ولو الشبكة قطعت بنرجع لآخر نسخة محفوظة على
  /// الجهاز. من غيرها التطبيق بيفتح على شاشة خطأ مقفولة والرسايل المستنية
  /// محفوظة بس مش ظاهرة.
  /// سقف انتظار قراءة البروفايل.
  ///
  /// من غيره طلب معلّق (سيرفر بطيء، شبكة بتقطع في النص) بيسيب المستخدم على
  /// «بنجهّز التطبيق…» بلا نهاية: الطلب المعلّق ما بيرميش خطأ، فالرجوع
  /// للكاش اللي تحت ما بيشتغلش، ومفيش أي إعادة محاولة تلقائية — الحالة
  /// اللي اتقاست: ٨٠ ثانية على شاشة التحميل.
  static const Duration _profileTimeout = Duration(seconds: 12); // design-lint: ok (مهلة شبكة)

  Future<AppUser?> _profileWithCache(String uid) async {
    // الكاش الأول: صف البروفايل مش بيتغير كل فتحة، وسؤاله في الإقلاع كان
    // أبطأ طلب في الموجة الأولى (٧٨٥ مللي في قياس بناء ٣٠٣) ومعاه طلب
    // `profiles` تاني في نفس اللحظة — الاتنين بياخدوا الشبكة من اللقطة اللي
    // الشاشة مستنياها. لو عندنا نسخة محفوظة مكتملة، القايمة بتبدأ بيها
    // فورًا والسؤال بيتبعت بعد أول إطار ويحدّث لو اتغير حاجة.
    final cached = await ProfileCache.instance.load(uid);
    if (cached != null && cached.onboarded) {
      unawaited(PerfLog.mark('boot_profile_cached'));
      unawaited(_refreshProfileAfterBoot(uid));
      return cached;
    }
    try {
      final profile = await _repository.getProfile(uid).timeout(_profileTimeout);
      _profileFailed = false;
      unawaited(PerfLog.mark('boot_profile'));
      if (profile != null) unawaited(ProfileCache.instance.save(profile));
      return profile;
    } catch (e) {
      _profileFailed = true;
      // المهلة زي انقطاع الشبكة: بنكمل بنسخة محفوظة بدل ما نعلّق الشاشة.
      if (!isOfflineError(e) && e is! TimeoutException) rethrow;
      if (cached == null) rethrow;
      return cached;
    }
  }

  /// قراءة البروفايل من السيرفر **بعد** أول إطار، لما نكون فتحنا بالكاش.
  ///
  /// مش بنستخدم `_loadProfile(force: true)` هنا: دي بتعيد تشغيل الإقلاع
  /// كله (ومعاها طلب لقطة تاني). بنحدّث `_fastProfile` بس، والقايمة
  /// بتعيد البناء من غير ما تتبني من الأول.
  Future<void> _refreshProfileAfterBoot(String uid) async {
    try {
      // أول إطار خلص؟ بنستنى الفريم الحالي بدل مؤقت عشوائي.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _user?.id != uid) return;
      final profile = await _repository.getProfile(uid).timeout(_profileTimeout);
      unawaited(PerfLog.mark('boot_profile_bg'));
      if (profile == null) return;
      unawaited(ProfileCache.instance.save(profile));
      if (!mounted || _user?.id != uid) return;
      if (!profile.onboarded) {
        // البروفايل على السيرفر مش مكتمل (نادر: الكاش كان مكتمل): بنعيد
        // المسار من أوله عشان شاشة استكمال البروفايل تظهر.
        _profileFailed = false;
        setState(() => _loadProfile(force: true));
        return;
      }
      setState(() => _fastProfile = profile);
    } catch (_) {
      // فشل الشبكة: الكاش المعروض هو الصح، والرجوع للشبكة بيعيد القراءة.
    }
  }

  /// بتقرا البروفايل المحفوظ على الجهاز وبتعرضه فورًا. لو مفيش نسخة
  /// محفوظة (أول تشغيل) مفيش حاجة بتحصل، والشاشة بتستنى السيرفر.
  Future<void> _primeProfileCache(String uid) async {
    if (_fastProfile?.id == uid) return;
    final cached = await ProfileCache.instance.load(uid);
    if (!mounted || _user?.id != uid) return;
    if (cached == null || !cached.onboarded) return;
    setState(() => _fastProfile = cached);
  }

  /// نتيجة بوابة كود الدعوة: `true` = مفيش شاشة تتفرض على المستخدم.
  ///
  /// لو السؤال نفسه فشل بسبب الشبكة، بنكمّل ونعيد السؤال أول ما النت
  /// يرجع. ولو المستخدم داس «بعدين» قبل كده، الشاشة الكاملة ما ترجعش
  /// تاني حتى بعد reload — الكود يفضل متاح من الإعدادات.
  Future<bool?> _inviteGate(String userId) async {
    // الفحص ده مش شرط لرسم القايمة، وكان أبطأ طلب في الموجة الأولى
    // (٨٥٨ مللي في قياس بناء ٣٠٣) وأغلب الظن السبب إنه أول نداء PostgREST
    // بعد الجلسة. الدالة نفسها رخيصة (اتنين EXISTS على جدولين مفهرسين)،
    // والنتيجة مش بتتغير: الحساب اللي فعّل الكود بيفضل مفعّل. فبناخد
    // المحفوظة فورًا، وإعادة التحقق بتحصل في الخلفية.
    final cached = await InviteStateCache.instance.load(userId);
    if (cached == true) {
      unawaited(_refreshInviteGate(userId));
      return true;
    }
    final activated = await _auth.inviteActivated().catchError((Object e) {
      if (isOfflineError(e)) return true;
      throw e;
    });
    if (activated != null) {
      unawaited(InviteStateCache.instance.save(userId, activated));
    }
    if (activated != false) return activated;
    return !(await invitePromptDismissed(userId));
  }

  /// إعادة التحقق من كود الدعوة بعد أول إطار (من غير ما توقف أي شاشة).
  Future<void> _refreshInviteGate(String userId) async {
    try {
      await WidgetsBinding.instance.endOfFrame;
      final activated = await _auth.inviteActivated();
      if (activated == null) return;
      // بنحدّث الكاش بس: إلغاء التفعيل مش مسار موجود، والصلاحية الحقيقية
      // على السيرفر بتتحقق مع كل استعلام.
      await InviteStateCache.instance.save(userId, activated);
    } catch (e) {
      // تحديث كاش التفعيل: الفشل مش بيمنع الإقلاع، بس بيسيب الكاش قديم.
      debugPrint('app: invite cache save failed: $e');
    }
  }

  /// مخرج شاشة الإقلاع: إعادة تحميل نظيفة.
  ///
  /// على الويب أول حاجة بنمسح كاش الـservice worker ونعيد تحميل الصفحة،
  /// لأن الكاش القديم هو اللي بيسيب الإقلاع معلّق — وقراءة بروفايل جديدة
  /// على نفس الملفات القديمة مش بتفكّها. لو مفيش إعادة تحميل (الموبايل أو
  /// المتصفح رفض)، بنقرا البروفايل من الأول زي الأول.
  Future<void> _retryBoot() async {
    if (await cleanBootReload()) return;
    if (!mounted) return;
    setState(() {
      _profileFailed = false;
      _loadProfile(force: true);
    });
  }

  void _loadProfile({bool force = false}) {
    final user = _user;
    // الطلب في الطريق أو وصل خلاص؟ مفيش داعي نطلبه تاني.
    //
    // ليه: كل إعادة طلب كانت بتعمل future جديد، والـFutureBuilder بيرجع
    // لحالة «لسه» لحظة، فالقايمة تتشال وتتبني من الأول وتطلب نفس استعلام
    // المحادثات تاني — ده كان مصدر النداء المكرر في أول تحميل.
    // (المحاولة الفاشلة أو الطلب الصريح بـforce بيكمّلوا عادي.)
    if (!force && user != null && _profileFuture != null && !_profileFailed) {
      return;
    }
    if (user != null) _hadUser = true;
    _profileFuture = user == null ? null : _profileWithCache(user.id);
    if (user != null) {
      // القايمة بتطلب `boot_snapshot` عند تركيبها، والتركيب مستني قراءة
      // البروفايل من الكاش (~٣٠٠ مللي بعد أول إطار). بنبعته هنا بدري —
      // نفس النداء بالظبط، بس بدل ما يبدأ عند ~١.٢ ثانية يبدأ مع أول إطار.
      _repository.primeBootSnapshot(user.id);
    }
    unawaited(AutoDownloadSettings.instance.load());
    if (user == null) {
      _fastProfile = null;
    } else {
      unawaited(_primeProfileCache(user.id));
    }
    if (user != null) {
      // الكود لسه ما اتفعّلش؟ لو السؤال نفسه فشل بسبب الشبكة، مش بنقفل
      // التطبيق: بنكمّل ونعيد السؤال أول ما النت يرجع.
      _inviteFuture ??= _inviteGate(user.id)
          .whenComplete(() => unawaited(PerfLog.mark('boot_invite')));
      // إعدادات التنزيل التلقائي (قراءة `privacy_settings`) مش شرط لرسم
      // الشاشة — التأجيل لبعد أول إطار بيخلي طلبات الإقلاع المستعجلة
      // (البروفايل واللقطة) تاخد الشبكة لوحدها.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_loadDownloadSettings());
      });
    }

    // إشعارات الرسايل بتشتغل مع وجود مستخدم، وبتتقفل مع الخروج.
    //
    // نبضة الحضور كمان: مالك واحد بس (PresenceService) بيقول للسيرفر
    // "أنا هنا" كل 20 ثانية، في المقدمة وفي الخلفية، عشان السيرفر ما يبعتش
    // FCM لمستخدم شغال — ودي أهم حاجة في منع الإشعار المكرر.
    if (user == null) {
      unawaited(UserRealtime.instance.useUser(null));
      DeliveryMarker.instance.stop();
      unawaited(NotificationService.instance.stop());
      // مكالمات: بطلنا نسمع قناة المستخدم مع الخروج
      unawaited(CallService.instance.stopListening());
      // صور البروفايل: بنبطّل الاشتراك ونفضّي اللي معانا
      AvatarStore.instance.stop();
      // التوكن بيتشال في الأزرار اللي بتخرج (الإعدادات والبروفايل) قبل ما
      // الجلسة تموت. النداء هنا كان بعد ما الجلسة خلصت خلاص، فبيرجع «مش
      // داخل» والخطأ بيتاكل — يعني صف `device_tokens` بيفضل مكانه والجهاز
      // يستقبل نص رسايل حساب خرج منه. جلسة منتهية مفيش معاها توكن يتشال،
      // فالتنضيف بيحصل من السيرفر (main بيعمله في نص الـSQL).
      PresenceService.instance.stop();
      // الخروج بيمسح كاش الرسايل وطابور الإرسال: من غير كده حساب تاني
      // على نفس الجهاز بيشوف كاش الأول، وممكن يبعت رسايله المستنية.
      LocalMessageStore.currentUser = null;
      // الكاش نفسه مش بيتمسح (بقى لكل مستخدم لوحده)، بس المؤشر بيتصفّر
      // عشان لو حساب تاني دخل، مجلده هو اللي يتقرأ.
      MediaCache.instance.resetScope();
      // تصريف الطابور ملك التطبيق: بيتوقف مع الخروج عشان حساب تاني على
      // نفس الجهاز ما يصرفش طابور الأول.
      OutboxFlusher.stopSweeper();
      // **المسح على خروج حقيقي بس.** وقت الإقلاع الجلسة لسه ما رجعتش،
      // و`user == null` ساعتها معناها «مش عارف» مش «خرج»: المسح هنا كان
      // بيمحو طابور الرسايل المستنية والكاش في كل reload.
      if (shouldWipeAccountData(
        hadUser: _hadUser,
        signingOutManually: AuthService.signingOutManually,
      )) {
        unawaited(Outbox.instance.clearAll());
        unawaited(LocalMessageStore.clearAllUsers());
        // كاش قايمة المحادثات كمان: بدونه الحساب التالي بيفتح على أسماء
        // ومحادثات الحساب اللي خرج، من الجهاز، قبل ما السيرفر يرد.
        unawaited(ChatListCache.instance.clearAll());
      }
      // خرائط حالة قنوات الريبو: نفس السبب. القناة اللي ماتت من غير
      // callback كانت بتسيب 'subscribed' قديمة، وفحص صحة الشات بيرجع
      // بدري على أساسها بدل ما يعيد الاشتراك.
      final chatRepository = _repository;
      if (chatRepository is SupabaseChatRepository) {
        chatRepository.resetRealtimeState();
      }
    } else {
      LocalMessageStore.currentUser = user.id;
      MediaCache.instance.resetScope();
      unawaited(Outbox.instance.useUser(user.id));
      // الطابور بيتصرف من هنا (عمر التطبيق) مش من شاشة المحادثة: قبل كده
      // المؤقّت كان جوه `_ChatScreenState` وبيتشال مع قفل الشات، فالرسايل
      // المستنية كانت بتقف لحد ما حد يفتح شات تاني.
      OutboxFlusher.startSweeper(repository: _repository, uid: user.id);
      unawaited(NotificationService.instance
          .start(uid: user.id, repository: _repository));
      // القفل بيتبع الحساب اللي فعّله: حساب تاني على نفس الجهاز بيصفّره
      // بدل ما يقفله على رقم مش بتاعه.
      unawaited(AppLockService.instance.bindAccount(user.id));
      // بلاغ التسليم: «الرسالة وصلت لجهازي» — من غيرها العلامة التانية
      // في واتساب (✓✓ رمادي) ملهاش مصدر حقيقة.
      DeliveryMarker.instance.start(repository: _repository, uid: user.id);
      // نبضة «أنا هنا» الأولى بعد أول إطار: النبضة كل ٥ دقايق، فتأخير أول
      // واحدة لجزء من الثانية مش بيغيّر حاجة، وبيحرّر الشبكة لطلب القايمة.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _user?.id == user.id) {
          PresenceService.instance.start(() => _repository.touchLastSeen());
        }
      });
      // مكالمات: قناة المستخدم هي اللي بتوصل عليها المكالمات الواردة حتى
      // لو التطبيق مفتوح على شاشة تانية.
      unawaited(CallService.instance.listenForIncoming());
      // شاشة المكالمة الواردة من النظام (CallKit): من غير السماع ده،
      // «قبول» و«رفض» من الإشعار مش بيوصلوا للتطبيق خالص.
      unawaited(CallKitService.instance.init());
      AvatarStore.instance.start(_repository);
      unawaited(UserRealtime.instance.useUser(user.id));
    }
  }

  /// القفل اتفتح أو اتقفل: الحضور يتبع الحالة.
  void _onLockChanged() {
    if (_user == null) return;
    if (AppLockService.instance.isLocked) {
      PresenceService.instance.stop();
    } else {
      PresenceService.instance.start(() => _repository.touchLastSeen());
    }
  }

  Future<void> _loadDownloadSettings() async {
    try {
      await _repository.loadPrivacySettings();
    } catch (_) {
      // Manual downloads must remain available without server preferences.
    }
  }

  @override
  void dispose() {
    unawaited(_networkSub?.cancel());
    _sub?.cancel();
    _recoverySub?.cancel();
    PresenceService.instance.stop();
    AppLockService.instance.locked.removeListener(_onLockChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// (١) الحضور بيتوقف في الخلفية: «أنا هنا» والتطبيق مقفول كانت بتمنع
  /// السيرفر من إرسال إشعار للمستخدم — يعني إشعارات ضايعة وهو مش شايف
  /// حاجة. وفي الرجوع للمقدمة بنشغّلها تاني وبنعيد تسجيل التوكن لو فشل.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_user == null) return;
    // المكالمات: قراءة الجدول للمكالمة الواردة بتشتغل في المقدمة بس.
    CallService.instance.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      PresenceService.instance.stop();
      // عدّاد الشبكة بيتكتب على القرص مجمّع (١٥ ثانية)؛ في الخلفية بنكتبه
      // دلوقتي بدل ما نستنى مؤقت ممكن ما ينفّذش لو النظام قتل التطبيق.
      unawaited(AppSettings.instance.flushNetworkBytes());
      // نفس الحكاية للقياسات: بتتجمّع في الذاكرة، وبنكتبها قبل الخلفية.
      unawaited(PerfLog.flush());
    } else if (state == AppLifecycleState.resumed) {
      // التطبيق مقفول؟ مفيش نبضة «متصل»: المستخدم قدام شاشة قفل مش قدام
      // التطبيق، والسيرفر كان بيقول للناس إنه موجود. `_onLockChanged`
      // بيشغّل النبضة لحظة ما القفل يتفتح.
      if (!AppLockService.instance.isLocked) {
        PresenceService.instance.start(() => _repository.touchLastSeen());
      }
      unawaited(PushService.instance.retryIfNeeded());
      // الشبكة بتتغيّر والتطبيق في الخلفية من غير ما حد يقولنا: بنفحصها
      // بنفسنا. من غير كده الحالة تفضل «أوفلاين» من حدث قديم، والطابور
      // ما بيتفرّغش والرسايل المستنية بتقعد مكانها.
      unawaited(NetworkStatus.instance.probeNow());
      // الصور: اللي على الشاشة بيتأكد من السيرفر مرة واحدة بعد الرجوع —
      // صورة الشخص اللي غيّرها والتطبيق مقفول كانت بتفضل قديمة.
      AvatarStore.instance.refreshOnResume();
      // المؤقّتات بتقف في الخلفية: أول حاجة بعد الرجوع هي محاولة تصريف
      // فورية بدل ما الطابور يستنى الدورة الجاية.
      OutboxFlusher.resumeNow();
    }
  }

  /// تغيير مقاس النافذة أو الدوران.
  ///
  /// المشكلة اللي ده بيعالجها: على الويب، لما يتغيّر المقاس والمحرك يمسح
  /// الكانفس ويعيد القياس، أحيانًا مفيش إطار جديد بيتطلب — لأن الشجرة
  /// نفسها مش متغيّرة (شات مفتوح أو شيت فوق الشاشة). النتيجة: كانفس فاضي
  /// (شاشة سودا) لحد ما الصفحة تتعمل لها reload.
  ///
  /// `scheduleFrame` بيطلب إطار صريح، فالمحرك بيرسم الشجرة الحالية على
  /// المقاس الجديد من غير ما نفقد أي حالة (نص مكتوب، سكرول، أو شيت مفتوح).
  /// بنكررها مرة بعد ما المتصفح يخلّص الـlayout، لأن بعض المتصفحات بتغيّر
  /// المقاس على مرحلتين.
  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final binding = WidgetsBinding.instance;
    binding.scheduleFrame();
    unawaited(Future<void>.delayed(
        const Duration(milliseconds: 120), // design-lint: ok (مؤقت، مش حركة)
        () {
      if (!mounted) return;
      WidgetsBinding.instance.scheduleFrame();
    }));
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user == null) {
      return SignInScreen(
        auth: _auth,
        notice: _sessionEnded
            ? 'جلستك خلصت — ادخل تاني بنفس الإيميل وكلمة السر.'
            : null,
      );
    }

    return FutureBuilder<AppUser?>(
      future: _profileFuture,
      builder: (context, snap) {
        final loaded = snap.connectionState == ConnectionState.done;
        if (loaded && snap.hasError) {
          return _ErrorScreen(
            message: isOfflineError(snap.error!)
                ? 'مفيش نت — مش قادرين نحمّل بيانات حسابك. جرّب تاني أول ما الشبكة ترجع.'
                : AuthService.arabicError(snap.error!),
            onRetry: () => setState(() => _loadProfile(force: true)),
          );
        }
        final profile = loaded ? snap.data : null;
        if (loaded && (profile == null || !profile.onboarded)) {
          return ProfileSetupScreen(
            repository: _repository,
            authUser: user,
            onCreated: () => setState(() => _loadProfile(force: true)),
          );
        }

        // البروفايل لسه في السكة: لو فيه نسخة محفوظة على الجهاز بنفتح
        // القايمة بيها على طول. القايمة في نفس مكان الشجرة في الحالتين،
        // فحالتها (وسكرولها) ما بتتبنيش من الأول لما البيانات توصل.
        //
        // `_fastProfile` الأول لو بتاعة نفس المستخدم: هي اللي بتتحدّث من
        // السيرفر بعد أول إطار، والبروفايل اللي جوه `snap` ممكن يكون
        // النسخة القديمة اللي فتحنا بيها.
        final AppUser? fast = _fastProfile;
        final me = (fast != null && fast.id == user.id) ? fast : profile;
        if (me == null || me.id != user.id) {
          return BootLoadingScreen(onRetry: _retryBoot);
        }

        return FutureBuilder<bool?>(
          future: _inviteFuture,
          builder: (context, invite) {
            if (_invitePromptHandledFor != user.id &&
                invite.connectionState == ConnectionState.done &&
                invite.data == false) {
              return Scaffold(
                body: SafeArea(
                  child: InviteCodePrompt(
                    repository: _repository,
                    subtitle:
                        'فعّل الكود عشان تبدأ محادثات. لو الكود مش معاك، تقدر تدخله من الإعدادات بعدين.',
                    onDone: (_) {
                      // «بعدين» بيتحفظ في الجهاز: الشاشة ما ترجعش تاني
                      // بعد reload، والكود يفضل متاح من الإعدادات.
                      unawaited(markInvitePromptDismissed(user.id));
                      setState(() => _invitePromptHandledFor = user.id);
                    },
                  ),
                ),
              );
            }
            // الحساب لسه مش مفعّل (وداس «بعدين» قبل كده): الشاشة الكاملة
            // ما ترجعش تزعجه، بس الشريط بيفضل فوق المحادثات يقول له ليه
            // البحث وبدء المحادثة مش شغالين.
            if (invite.data == false) {
              return Column(
                children: <Widget>[
                  InviteLockBanner(
                    onActivate: () =>
                        showInviteCodeDialog(context, _repository),
                  ),
                  Expanded(
                    child: ChatListScreen(
                      repository: _repository,
                      auth: _auth,
                      me: me,
                      onSignOut: _auth.signOut,
                    ),
                  ),
                ],
              );
            }
            return ChatListScreen(
              repository: _repository,
              auth: _auth,
              me: me,
              onSignOut: _auth.signOut,
            );
          },
        );
      },
    );
  }
}

/// شاشة الانتظار.
///
/// كانت حلقة تحميل صغيرة على شاشة فاضية: أول ما غلاف HTML (اللي فيه
/// اللوجو والاسم) بيختفي عند أول إطار من Flutter، المستخدم كان بيشوف
/// شاشة سودا بلا أي هوية لحد ما البروفايل يرجع من السيرفر. الشكل هنا
/// نسخة طبق الأصل من الغلاف اللي في web/index.html، فمفيش أي فرق بيبان
/// في التسليم بين الاتنين.
class BootLoadingScreen extends StatefulWidget {
  const BootLoadingScreen({super.key, required this.onRetry});

  /// إعادة تحميل نظيفة لمسار الإقلاع: بتبدأ قراءة البروفايل من الأول
  /// (وعلى الويب بتمسح كاش الـSW وتعيد تحميل الصفحة).
  ///
  /// من غيرها الشاشة كانت بتفضل ثابتة على «بنجهّز التطبيق…» للأبد لو
  /// الطلب علّق (شبكة واقفة أو كاش الـSW بيرجّع ملف قديم)، والمستخدم
  /// بيتحبس من غير أي مخرج.
  final Future<void> Function() onRetry;

  /// بعد قد إيه بيظهر زرار «جرّب تاني». أطول من نص «وقت أطول من المعتاد»
  /// (١٠ ثواني) عشان الزرار ما يظهرش في إقلاع بطيء عادي.
  static const Duration retryAfter = Duration(seconds: 15); // design-lint: ok (مهلة)

  @override
  State<BootLoadingScreen> createState() => _BootLoadingScreenState();
}

class _BootLoadingScreenState extends State<BootLoadingScreen> {
  Timer? _slowTimer;
  Timer? _retryTimer;
  bool _slow = false;
  bool _canRetry = false;

  @override
  void initState() {
    super.initState();
    _startTimers();
  }

  /// مش حركة: دي نصوص بتظهر لو الانتظار طال، عشان المستخدم يعرف إن فيه
  /// حاجة بتحصل ببطء بدل ما يفضل قاعد على شاشة ساكتة — وبعدها مخرج.
  void _startTimers() {
    _slowTimer = Timer(const Duration(seconds: 10), // design-lint: ok (مؤقت)
        () {
      if (!mounted) return;
      // النص «بياخد وقت أطول» بيقول للمستخدم إن فيه مشكلة — فلازم يبقى
      // معاه مخرج في نفس اللحظة. قبل كده الزرار كان بيظهر بعد ١٥ ثانية،
      // يعني ٥ ثواني رسالة بلا إجراء (نفس عيب غلاف الويب بالظبط).
      setState(() {
        _slow = true;
        _canRetry = true;
      });
    });
    _retryTimer = Timer(BootLoadingScreen.retryAfter, () {
      if (mounted) setState(() => _canRetry = true);
    });
  }

  /// زرار المخرج: بيعيد المحاولة من الأول وبيرجّع الشاشة لحالتها الطبيعية،
  /// فلو الإقلاع نجح التاني مفيش زرار ولا نص «وقت أطول».
  Future<void> _retry() async {
    _slowTimer?.cancel();
    _retryTimer?.cancel();
    setState(() {
      _slow = false;
      _canRetry = false;
    });
    _startTimers();
    await widget.onRetry();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: context.spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLogo(size: 64, color: context.colors.primary),
              SizedBox(height: context.spacing.sm),
              Text(appBranding.appName, style: context.texts.titleLarge),
              SizedBox(height: context.spacing.xl),
              SizedBox(
                width: 38,
                height: 38,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: context.colors.primary,
                ),
              ),
              SizedBox(height: context.spacing.lg),
              Text(
                _slow
                    ? 'بنجهّز التطبيق… التحميل بياخد وقت أطول من المعتاد.'
                    : 'بنجهّز التطبيق…',
                textAlign: TextAlign.center,
                style: context.texts.bodySmall,
              ),
              if (_canRetry) ...[
                SizedBox(height: context.spacing.lg),
                FilledButton(
                  onPressed: () => unawaited(_retry()),
                  child: const Text('جرّب تاني'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.u24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline,
                  size: 48, color: Theme.of(context).colorScheme.error),
              const SizedBox(height: Space.u12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: Space.u16),
              AppFilledButton(onPressed: onRetry, child: const Text('جرّب تاني')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cupertino مش مستخدم في الواجهة، لكن MaterialApp بيطبع Warning (وبيفشّل
/// التستات) لو مفيش delegate بيدعم العربية. الـdelegate الافتراضي بيدعم
/// en بس، فبنلفّ واحد بيقول «مدعوم» وبيرجّع نفس النصوص الافتراضية.
class ArabicCupertinoLocalizations extends DefaultCupertinoLocalizations {
  const ArabicCupertinoLocalizations();

  static const LocalizationsDelegate<CupertinoLocalizations> delegate =
      ArabicCupertinoDelegate();

  @override
  String get backButtonLabel => 'رجوع';
}

class ArabicCupertinoDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const ArabicCupertinoDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture<CupertinoLocalizations>(
        const ArabicCupertinoLocalizations(),
      );

  @override
  bool shouldReload(ArabicCupertinoDelegate old) => false;
}

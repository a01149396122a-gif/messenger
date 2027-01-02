import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/oauth.dart';
import '../design/numerals.dart';
import 'avatar_service.dart';
import 'media_cache.dart';
import '../core/errors/server_messages.dart';
import 'offline_error.dart';
import 'request_timeout.dart';

/// تسجيل الدخول: إيميل + باسورد بس. مفيش SMS ولا أرقام موبايل.
/// أقل طول لكلمة السر — **سياسة السيرفر**، مش رأي الواجهة.
///
/// السيرفر بيرفض أي كلمة سر أقل من ٨ (رسالة Supabase:
/// `password should be at least 8 characters`). العميل كان بيقول ٦ في
/// خمس مواضع، فاللي بيكتب ٦ أو ٧ بيعمل بالظبط اللي الرسالة بتقوله
/// ويفضل مرفوض — من غير ما يعرف ليه. اتقاس على الباك اند الحقيقي:
/// `123456` و`Audit26` اترفضوا، و`Audit202` عدّى.
const int kMinPasswordLength = 8;

class AuthService {
  AuthService({SupabaseClient? client}) : _client = client;

  /// بيتجاب عند أول استخدام مش عند الإنشاء، عشان بناء الشاشات في اختبار
  /// أو قبل تهيئة Supabase ما يقعش.
  SupabaseClient? _client;
  SupabaseClient get _clientOrThrow => _client ??= Supabase.instance.client;

  Stream<AuthState> get authStateChanges => _clientOrThrow.auth.onAuthStateChange;

  User? get currentUser => _clientOrThrow.auth.currentUser;

  /// الحالة دي لتوجيه واجهة الدعوة بس. صلاحية المحادثات من السيرفر.
  ///
  /// **المهلة هنا مش تجميل:** الشاشة بتستنى النتيجة دي قبل ما تعرض قايمة
  /// المحادثات (بوابة الدعوة في `app.dart`). على شبكة بطيئة أو مشغولة
  /// النداء ده قعد ٦٨ ثانية في القياس، والتطبيق كله واقف على «بنجهّز
  /// التطبيق…» طول الوقت ده. أربع ثواني كفاية للنداء السريع، واللي بعدها
  /// بياخد **نفس مسار «مفيش نت» الموجود** (`isOfflineError` بيعتبر
  /// `TimeoutException` شبكة)، يعني `null` والباقي بيكمّل عادي —
  /// والصلاحية الحقيقية على السيرفر أصلًا.
  static const Duration _inviteGateTimeout = Duration(seconds: 4); // design-lint: ok (مهلة شبكة، مش حركة)

  Future<bool?> inviteActivated() async {
    try {
      final result =
          await _clientOrThrow.rpc('is_allowed').timeout(_inviteGateTimeout);
      return result is bool ? result : null;
    } on Exception {
      return null;
    }
  }

  Future<AuthResponse> signIn(String email, String password) =>
      _clientOrThrow.auth.signInWithPassword(email: email.trim(), password: password);

  /// هل الاسم متاح؟
  ///
  /// الفحص ده **تحسين لتجربة المستخدم، مش بوابة**: الحقيقة هي قيد التفرد
  /// في الداتابيز. عشان كده بيرجّع `null` لما الفحص نفسه يفشل (الصلاحية
  /// مرفوضة، أو الشبكة، أو الدالة مش منشورة) والتسجيل بيكمّل — ومحجوز
  /// الاسم بيترفض من السيرفر برسالة مفهومة. قبل كده فشل الفحص كان
  /// بيمنع التسجيل خالص.
  Future<bool?> usernameAvailable(String username) async {
    try {
      final result = await _clientOrThrow.rpc(
        'username_available',
        params: {'p_username': username.trim().toLowerCase()},
      );
      return result == true;
    } catch (_) {
      // مش قادر أتأكد — بنكمّل ونعتمد على قيد التفرد
      return null;
    }
  }

  /// إعادة إرسال لينك تأكيد الإيميل.
  ///
  /// من غيرها: حساب اتسجل والإيميل مش وصل (سبام، أو عنوان غلط) كان
  /// مقفول برّه التطبيق — مفيش أي زرار يعيد الإرسال.
  Future<void> resendConfirmation(String email) =>
      _clientOrThrow.auth.resend(email: email.trim(), type: OtpType.signup);

  Future<AuthResponse> signUp(
    String email,
    String password,
    String displayName,
    String username,
  ) =>
      _clientOrThrow.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'username': username.trim().toLowerCase(),
          'display_name': displayName.trim(),
        },
      );

  /// بيبعت كود إعادة تعيين كلمة السر على الإيميل.
  ///
  /// الكود مش لينك: لينك محتاج deep link متسجل في أندرويد، والكود بيشتغل
  /// من غير أي إعداد زيادة في التطبيق.
  Future<void> sendPasswordResetCode(String email) =>
      _clientOrThrow.auth.resetPasswordForEmail(email.trim());

  /// بيبعت لينك استرجاع كلمة السر (مسار الويب).
  ///
  /// [redirectTo] لازم يكون نفس عنوان الموقع المسجّل في Supabase، وإلا
  /// اللينك بيرجع على Site URL الافتراضي.
  Future<void> sendPasswordResetLink(String email, {String? redirectTo}) =>
      _clientOrThrow.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: redirectTo,
      );

  /// حدث استرجاع كلمة السر: المستخدم رجع من اللينك بجلسة مؤقتة بتسمح
  /// بتغيير الباسورد بس.
  Stream<AuthState> get recoveryEvents => _clientOrThrow.auth
      .onAuthStateChange
      .where((state) => state.event == AuthChangeEvent.passwordRecovery);

  /// بيتحقق من الكود. النجاح معناه جلسة مؤقتة تسمح بتغيير الباسورد بس.
  Future<AuthResponse> verifyPasswordResetCode({
    required String email,
    required String code,
  }) =>
      _clientOrThrow.auth.verifyOTP(
        email: email.trim(),
        token: code.trim(),
        type: OtpType.recovery,
      );

  /// بعد التحقق: الباسورد الجديد.
  Future<void> updatePassword(String password) =>
      _clientOrThrow.auth.updateUser(UserAttributes(password: password));

  /// حذف الحساب نهائيًا.
  ///
  /// نداء واحد بس عمدًا: السيرفر هو اللي بيقرر إيه اللي بيتشال (الرسايل،
  /// العضوية، الملفات). لو النداء فشل، الحساب بيفضل زي ما هو — مفيش
  /// "نص حذف" من ناحية العميل. لو الـ RPC اسمه اتغير عند التطبيق،
  /// ده المكان الوحيد اللي بيتعدل.
  /// النداء: POST على دالة delete-account بالتوكن بتاع المستخدم، من غير
  /// أي باراميتر — الدالة بتعرف مين صاحب التوكن.
  ///
  /// الردود المتوقعة: 200 {"deleted": true}، 401 لو مفيش جلسة صالحة،
  /// 429 لو عدّى 3 محاولات في الساعة، 500 لو Auth رفض.
  Future<void> deleteAccount() async {
    final client = _clientOrThrow;
    final session = client.auth.currentSession;
    if (session == null) {
      throw const AuthException('مفيش جلسة صالحة — ادخل تاني وبعدين احذف');
    }
    final FunctionResponse response;
    try {
      response = await client.functions.invoke(
        'delete-account',
        headers: <String, String>{
          'Authorization': 'Bearer ${session.accessToken}',
        },
        body: const <String, dynamic>{},
        // الحذف على السيرفر بياخد وقت (بيتمسح المستخدم وبياناته). من غير
        // مهلة الشاشة كانت تفضل «بيتحذف…» للأبد.
      ).timeout(const Duration(seconds: 60)); // design-lint: ok (مهلة، مش حركة)
    } on FunctionException catch (error) {
      // functions.invoke بيرمي استثناء لأي رد مش 2xx، فالفروع اللي تحت
      // مكانتش بتوصل أبدًا: المستخدم كان بياخد «حصل خطأ غير متوقع» بدل
      // «جرّبت الحذف كتير — استنى شوية» أو «الجلسة خلصت».
      throw deleteFailureMessage(error.status, error.details);
    }
    final status = response.status;
    final data = response.data;
    final deleted = data is Map && data['deleted'] == true;
    if (status == 200 && deleted) return;
    throw deleteFailureMessage(status, data);
  }

  /// رسالة فشل الحذف حسب رد الدالة (401 جلسة، 429 محاولات كتير، غيرهم
  /// رسالة السيرفر لو فيها تفصيل).
  static AuthException deleteFailureMessage(int status, Object? data) {
    if (status == 401) {
      return const AuthException('الجلسة خلصت — ادخل تاني وبعدين جرّب الحذف');
    }
    if (status == 429) {
      return const AuthException('جرّبت الحذف كتير — استنى شوية وجرّب تاني');
    }
    final detail = data is Map ? (data['detail']?.toString() ?? '') : '';
    return AuthException(
      // أرقام عربية زي باقي التطبيق: الكود بيتعرض للمستخدم في رسالة.
      detail.isEmpty ? 'السيرفر رفض الحذف (كود ${Ar.number(status)})' : detail,
    );
  }

  /// خروج المستخدم بنفسه (زرار) — عشان شاشة الدخول تفرّق بينه وبين
  /// جلسة خلصت لوحدها، وتقول للمستخدم الحقيقة في الحالة التانية.
  ///
  /// بنسجّل الوقت مش بول قيمة واحدة: حدث الخروج في الستريم بيوصل بعد
  /// `signOut` ما ترجع (توصيل غير متزامن)، فبول بيتصفّر في `finally`
  /// كان بيخلّي الخروج اليدوي يبان كأنه جلسة خلصت لوحدها.
  static bool signingOutManually = false;
  static DateTime? lastManualSignOutAt;

  /// هل فيه خروج يدوي حصل قريب؟ (نافذة قصيرة تغطي وصول الحدث.)
  static bool get signOutWasManualRecently {
    final at = lastManualSignOutAt;
    if (at == null) return false;
    return DateTime.now().difference(at) <
        const Duration(seconds: 20); // design-lint: ok (نافذة زمنية، مش حركة)
  }

  /// بيفصل حساب جوجل المحلي (لو فيه) قبل خروج Supabase.
  ///
  /// من غيره، الدخول بجوجل بعدين بيدخّل نفس الحساب تلقائيًا من غير ما
  /// يسأل — لأن جلسة GoogleSignIn المحلية لسه مفتوحة.
  ///
  /// على الويب مفيش GoogleSignIn شغّال (شوف signInWithGoogle)، فبنحاول
  /// نقفله على الموبايل بس بدل ما نرمي استثناء كل خروج.
  Future<void> _signOutGoogleLocally() async {
    if (kIsWeb) return;
    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      // مش مسجل بجوجل أصلاً — مش مشكلة
    }
  }

  Future<void> signOut() async {
    signingOutManually = true;
    lastManualSignOutAt = DateTime.now();
    // الحساب اللي خارج، **قبل** ما الجلسة تتمسح: مؤشر الكاش المحلي
    // (LocalMessageStore.currentUser) بيتصفّر مع حدث الخروج في app.dart،
    // فمسح الكاش بعد signOut كان بيحسب مجلد 'anon' ويسيب مجلد المستخدم.
    final uid = _currentUidOrNull();
    await _signOutGoogleLocally();
    try {
      // **`local` مش `global`.** الافتراضي في Supabase هو `global`، يعني
      // «تسجيل الخروج» على جهاز **بيبطّل جلسات كل الأجهزة التانية** كمان:
      // المستخدم يخرج من الموبايل، واللابتوب يفضل شغال بتوكن شكله سليم
      // (PostgREST بيقبل التوقيع) لكن الجلسة اتلغت في GoTrue — فكل نداء
      // مصادَق (زي `media-read-url`) يرجّع 401 والمستخدم يشوف «مش قادر
      // أحمّل الملف». ده اللي حصل في حساب الاختبار: 5 جلسات، وتوكن
      // `iat=20:37` رجّع `not_signed_in`.
      // الخروج من كل الأجهزة له زرّه (`signOutEverywhere`) و`scope: global`.
      await _clientOrThrow.auth.signOut(scope: SignOutScope.local);
    } finally {
      signingOutManually = false;
    }
    // كاش الميديا وكاشات الرام (لينكات موقّعة، بلاطات الخلفية) ملك الحساب
    // اللي خرج: جهاز مشترك مايفضلش فيه صور حد تاني بعد الخروج.
    await _clearMediaCacheAfterSignOut(uid);
    // **ومسح الجلسة من التخزين المحلي — مش بس من الرام.**
    //
    // العيب اللي الفحص لقاه: بعد الخروج + reload، التطبيق رجع «داخل»
    // بتوكن أقدم من الخروج. `signOut` في المكتبة بيشيل الجلسة من الذاكرة،
    // لكن أي كتابة متأخرة (تجديد توكن كان في الطريق، أو حدث auth وصل بعد
    // الخروج) بترجّعها للتخزين — والـreload بيقراها ويدخل تاني.
    // والـ`local` scope بيخلي التوكن ده **صالح على السيرفر**، فالمشكلة مش
    // شكلية: جهاز مشترك يفضل داخل بعد ما صاحبه خرج.
    await _clearPersistedSession();
  }

  /// بتمسح مفتاح جلسة Supabase من التخزين المحلي (SharedPreferences على
  /// الموبايل وlocalStorage على الويب — نفس المخزن).
  ///
  /// بنمسح بالمفتاح الفعلي (`sb-<ref>-auth-token` ومشتقاته) بدل ما نعتمد
  /// على المكتبة، لأن ده آخر خط دفاع: لو أي كتابة متأخرة رجّعت الجلسة،
  /// المسح ده هو اللي بيمنعها من إنها تفضل.
  Future<void> _clearPersistedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final doomed = prefs
          .getKeys()
          .where((String k) => k.startsWith('sb-') && k.contains('auth-token'))
          .toList(growable: false);
      for (final String key in doomed) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش تخزين (اختبار/منصة مش مدعومة): الخروج نفسه نجح خلاص.
    }
  }

  /// معرّف الحساب الحالي، أو null لو مفيش عميل/جلسة. مش بيرمي: الخروج
  /// نفسه هو اللي بيبلّغ عن غياب العميل.
  String? _currentUidOrNull() {
    try {
      return _clientOrThrow.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// المسح بعد الخروج مش جزء من نجاح الخروج: لو فشل (قرص مشغول/صلاحية)
  /// المستخدم لازم يبقى خارج الحساب برضه، والسبب يتسجّل.
  ///
  /// [uid] هو صاحب الكاش اللي بيتشال. من غيره بنسقط على `clear()` القديم
  /// (اللي بيقرا المؤشر المحلي) — أفضل من مفيش مسح.
  Future<void> _clearMediaCacheAfterSignOut(String? uid) async {
    try {
      // مسح الكاش بيلف على القرص: من غير مهلة، قرص مشغول بيعلّق الخروج.
      final cache = MediaCache.instance;
      await (uid == null ? cache.clear() : cache.clearFor(uid))
          .timeout(const Duration(seconds: 10)); // design-lint: ok (مهلة، مش حركة)
    } catch (error) {
      // المسح مش حرج: المستخدم خارج الحساب على أي حال.
      debugPrint('media cache clear after sign out failed: $error');
    }
  }

  /// خروج من كل الأجهزة: بيقفل الجلسة على الجهاز ده وعلى كل جهاز تاني
  /// داخل بنفس الحساب (Supabase scope=global).
  ///
  /// ليه ده في التطبيق؟ لأن الخروج العادي بيقفل الجهاز ده بس — حد سرق
  /// الموبايل أو دخل حسابه من جهاز تاني، مفيش طريقة يطرده من غير ده.
  Future<void> signOutEverywhere() async {
    signingOutManually = true;
    lastManualSignOutAt = DateTime.now();
    // نفس سبب signOut: المعرّف بيتاخد قبل ما الجلسة تتمسح.
    final uid = _currentUidOrNull();
    // نفس اللي بيحصل في الخروج العادي: جلسة جوجل المحلية بتتقفل كمان،
    // وإلا الضغط على «الدخول بجوجل» بيرجّع نفس الحساب من غير سؤال.
    await _signOutGoogleLocally();
    try {
      await _clientOrThrow.auth.signOut(scope: SignOutScope.global);
    } finally {
      signingOutManually = false;
    }
    await _clearMediaCacheAfterSignOut(uid);
    await _clearPersistedSession();
  }

  /// خروج من الأجهزة التانية بس: الجلسة على الجهاز ده بتفضل مفتوحة.
  ///
  /// Supabase `scope=others` بيبطّل كل refresh tokens الحساب ما عدا اللي
  /// التطبيق شايله دلوقتي — يعني إبطال حقيقي للجلسات، مش وقف إشعارات.
  Future<void> signOutOthers() async {
    await _clientOrThrow.auth.signOut(scope: SignOutScope.others);
  }

  /// عدد الجلسات المفتوحة على الحساب (بما فيها الجهاز ده).
  ///
  /// `null` معناها مش معروف: الدالة `my_session_count` لسه ما اتنشرتش،
  /// أو الشبكة قطعت. الشاشة بتقول «كل الأجهزة» بدل رقم غلط.
  Future<int?> sessionCount() async {
    try {
      final result = await _clientOrThrow.rpc('my_session_count');
      if (result is int) return result;
      if (result is num) return result.toInt();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// الدخول بجوجل: بنجيب idToken من جوجل وبنسلّمه لـ Supabase.
  ///
  /// مفيش باسورد بيتخزن في أي مكان، ولو المستخدم قفل النافذة بنرجع
  /// من غير أي خطأ.
  ///
  /// على الويب المسار مختلف: google_sign_in محتاج `clientId` (مش
  /// `serverClientId`) و`signIn()` نفسه مش بيرجّع idToken بشكل موثوق،
  /// فبدل ما نضرب في حيطة بنحوّل المستخدم لصفحة جوجل عن طريق Supabase،
  /// وبعد الرجوع Supabase بيعمل الجلسة من الرابط (authStateChanges).
  Future<AuthResponse?> signInWithGoogle() async {
    if (!googleSignInConfigured) {
      throw const GoogleNotConfigured();
    }
    if (kIsWeb) {
      final launched = await _clientOrThrow.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: googleWebRedirectUrl,
      );
      if (!launched) throw const GoogleLaunchFailed();
      return null; // الصفحة بتتحوّل، والجلسة بتيجي بعد الرجوع
    }
    final google = GoogleSignIn(
      scopes: const ['email', 'profile'],
      serverClientId: kGoogleWebClientId,
    );
    final account = await google.signIn();
    if (account == null) return null; // المستخدم قفل النافذة بنفسه
    // في google_sign_in 6.x الحقل ده Future — لازم await
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const GoogleNoToken();
    }
    return _clientOrThrow.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
  }

  static const String unexpectedError = 'حصل خطأ غير متوقع. جرّب تاني، ولو كرر اتكلم مع الدعم.';

  /// نفس [arabicError] بس لزرار جوجل: لو الخطأ مش معروف نقول حاجة
  /// مفهومة عن جوجل بدل الرسالة العامة اللي مش بتفيد المستخدم.
  static String googleError(Object error) {
    if (error is GoogleLaunchFailed) {
      return 'مقدرناش نفتح صفحة جوجل. جرّب تاني، أو ادخل بالإيميل.';
    }
    final msg = arabicError(error);
    if (msg == unexpectedError) {
      return 'الدخول بجوجل مكملش. جرّب تاني، ولو كررت نفس الحكاية ادخل بالإيميل.';
    }
    return msg;
  }

  /// رسالة سيرفر الإيميل رفض يبعت كود الاسترجاع.
  ///
  /// مش في [arabicError] عمدًا: `unexpected_failure` و`smtp` أكواد عامة
  /// بتطلع في التسجيل وتأكيد الإيميل كمان، ومش عايزين نقول لحد بيسجل
  /// «سيرفر الإيميل رفض يبعت الكود».
  static const String recoveryEmailError =
      'سيرفر الإيميل رفض يبعت الكود دلوقتي. جرّب كمان شوية أو اطلب الدعم.';

  /// أخطاء إرسال إيميل الاسترجاع: Supabase بترجّع رسالة عامة
  /// («Error sending recovery email» أو «unexpected_failure»)، وSMTP
  /// بيرجّع نص خام زي «534 5.7.9 WebLoginRequired» لما المزوّد يرفض دخول
  /// السيرفر. الرسالة الأصلية بتفضل في الاستثناء نفسه وبتتسجل في
  /// Crashlytics (من غير الإيميل)، فالتشخيص مش بيضيع.
  static bool isRecoveryEmailFailure(Object error) {
    if (error is! AuthException) return false;
    final msg = error.message.toLowerCase();
    return msg.contains('error sending recovery email') ||
        msg.contains('smtp') ||
        msg.contains('unexpected_failure') ||
        msg.contains('unexpected failure') ||
        msg.contains('534') ||
        msg.contains('5.7.9');
  }

  /// رد مسار الاسترجاع لما الإيميل مش متسجل.
  ///
  /// نفس صيغة «لو … يبقى …»: مفيش فرق بين «الإيميل متسجل» و«مش متسجل»،
  /// فمحدش يقدر يجرّب إيميلات ويعرف المسجل منها.
  static const String recoveryNeutral =
      'لو الإيميل ده متسجل عندنا، هيوصلك كود لإعادة تعيين كلمة السر.';

  /// السيرفر بيقول «user not found» لما الإيميل مش متسجل.
  static bool isUserNotFound(Object error) =>
      error is AuthException &&
      error.message.toLowerCase().contains('user not found');

  /// زي [arabicError] بس لمسار استرجاع كلمة السر: بيعرف فشل إرسال كود
  /// الاسترجاع ويقول للمستخدم السبب بدل «حصل خطأ غير متوقع»، ومش بيقول
  /// إن الإيميل متسجل ولا لأ — «مفيش حساب بالإيميل ده» كانت بتسمح لأي حد
  /// يعرف الإيميلات المسجلة واحد ورا التاني.
  static String recoveryError(Object error) {
    if (isRecoveryEmailFailure(error)) return recoveryEmailError;
    if (isUserNotFound(error)) return recoveryNeutral;
    return arabicError(error);
  }

  static String arabicError(Object error) {
    // قبل فحص «مفيش نت»: الطلب اللي عدّى مهلته سببه إن السيرفر ماردّش،
    // والرسالة دي بتقول للمستخدم الحقيقة بدل ما يقول «شبكتك واقعة».
    if (error is RequestTimeout) return RequestTimeout.message;
    // أي خطأ شبكة بيتقال بالاسم الصح. «حصل خطأ غير متوقع» بسبب النت كانت
    // بتخلي المستخدم فاكر إن فيه عطل في التطبيق ومش عارف إن الحل يستنى.
    if (isOfflineError(error)) {
      return 'مفيش نت — جرّب تاني لما الشبكة ترجع.';
    }
    if (error is GoogleNotConfigured) {
      return 'الدخول بجوجل لسه مش متظبط. ادخل بالإيميل دلوقتي، وهيتظبط قريب.';
    }
    if (error is PlatformException) {
      // أشهر سبب: بصمة التطبيق مش متسجلة على الـ OAuth client في جوجل
      if (error.code == 'sign_in_failed' || error.code == 'network_error') {
        return 'جوجل رفض الدخول من التطبيق ده. جرّب تاني، ولو كررت نفس الحكاية ادخل بالإيميل.';
      }
      return 'الدخول بجوجل مكملش. جرّب تاني أو ادخل بالإيميل.';
    }
    if (error is GoogleNoToken) {
      return 'جوجل مرجّعش تصريح دخول. جرّب تاني، ولو كررت نفس الحكاية ادخل بالإيميل.';
    }
    // رفع صورة البروفايل: الصورة مش بتتغيّر، فلازم نقول كده بصراحة بدل
    // «حصل خطأ غير متوقع» اللي مش بتقول للمستخدم يعمل إيه.
    if (error is AvatarUploadFailed) {
      return 'الصورة مرفعتش — الرفع وقف في النص. جرّب تاني، ولو كررت نفس الحكاية جرّب صورة تانية.';
    }
    if (error is AvatarRejected) return error.message;
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      // كود الاسترجاع: غلط، أو انتهت مدته، أو اتستخدم قبل كده. الرسالة
      // الإنجليزية الخام («Token has expired or is invalid») كانت بتوصل
      // للمستخدم زي ما هي، وهو مش عارف يعمل إيه.
      if (msg.contains('token has expired') ||
          msg.contains('otp_expired') ||
          msg.contains('invalid otp') ||
          msg.contains('otp has expired') ||
          msg.contains('invalid recovery')) {
        return 'الكود غلط أو انتهت مدته. اطلب كود جديد وجرّب تاني.';
      }
      // حد الإرسال على الإيميل (Supabase بيمنع رسايل كتير في وقت قصير).
      if (msg.contains('email rate limit') ||
          msg.contains('over_email_send_rate_limit') ||
          msg.contains('over email send rate limit')) {
        return 'بعتنا رسايل كتير على الإيميل ده. استنى شوية وجرّب تاني.';
      }
      if (msg.contains('user not found')) return 'مفيش حساب بالإيميل ده.';
      // حساب موقوف/مقفول من السيرفر: الرسالة الإنجليزية الخام مكانتش
      // بتقول للمستخدم حاجة، وكان بيفتكر إن التطبيق بايظ.
      if (msg.contains('banned') || msg.contains('user is blocked')) {
        return 'الحساب ده مقفول. لو ده مش صح، كلّم الدعم.';
      }
      if (msg.contains('same password') ||
          msg.contains('should be different from the old password')) {
        return 'كلمة السر الجديدة لازم تختلف عن القديمة.';
      }
      if (msg.contains('weak password') || msg.contains('password is too weak')) {
        return 'كلمة السر ضعيفة، اختار كلمة سر أقوى.';
      }
      // فشل في تريجر إنشاء البروفايل (اسم محجوز مثلًا): GoTrue بيرجّع
      // الرسالة دي بدل رسالة السيرفر العربية، فبنقولها بالعربي هنا.
      if (msg.contains('database error saving new user')) {
        return 'مش قادرين نعمل الحساب. ممكن اسم المستخدم محجوز — جرّب اسم تاني.';
      }
      if (msg.contains('auth session missing') ||
          msg.contains('session missing') ||
          msg.contains('session not found')) {
        return 'الجلسة خلصت — ادخل تاني وجرّب.';
      }
      if (msg.contains('invalid login credentials')) return 'الإيميل أو كلمة السر غلط.';
      if (msg.contains('already registered') || msg.contains('already been registered')) {
        return 'الإيميل ده متسجل قبل كده.';
      }
      if (msg.contains('password should be at least')) {
      return 'كلمة السر قصيرة، خليها $kMinPasswordLength حروف على الأقل.';
    }
      if (msg.contains('invalid format') || msg.contains('unable to validate email')) {
        return 'صيغة الإيميل مش صحيحة.';
      }
      if (msg.contains('email not confirmed')) return 'لازم تأكد الإيميل من اللينك اللي اتبعتلك.';
      if (msg.contains('rate limit') || msg.contains('too many')) return 'محاولات كتير، استنى شوية وجرّب.';
      if (msg.contains('provider is not enabled') ||
          msg.contains('unsupported provider') ||
          msg.contains('provider not enabled')) {
        return 'الدخول بجوجل لسه متفعّلش من ناحية السيرفر. ادخل بالإيميل دلوقتي.';
      }
      if (msg.contains('invalid id token') ||
          msg.contains('audience mismatch')) {
        return 'جوجل رجّع تصريح مش مطابق للإعداد. جرّب تاني، ولو كررت نفس الحكاية ادخل بالإيميل.';
      }
      // رسالة عربية جاهزة من عندنا (زي رفض الحذف): نعرضها زي ما هي بدل
      // ما نغلّفها بـ«خطأ:» كأنها رسالة تقنية من السيرفر.
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(error.message)) {
        return error.message;
      }
      return unexpectedError;
    }
    if (error is MessageGoneException) return error.message;
    if (error is PostgrestException) {
      // نوافذ التعديل/الحذف وحدود الاستخدام: نص السيرفر مفهوم، بنترجمه
      // بدل «حصل خطأ غير متوقع».
      final String? known = serverMessageArabic(error.message);
      if (known != null) return known;
      if (error.code == '23505') return 'الاسم ده محجوز، جرّب غيره.';
      if (error.code == '42501') return 'مش مسموح لك تعمل العملية دي.';
      if (error.message.contains('already deleted')) {
        return 'الرسالة دي اتحذفت، مفيش حاجة تتعدل.';
      }
      if (error.message.contains('only the author can edit')) {
        return 'مش مسموح تعدّل غير رسايلك.';
      }
      if (error.message.contains('invite_required')) {
        return 'الحساب ده محتاج كود دعوة. اطلب كود من صاحبك واكتبه.';
      }
      if (error.message.contains('الكود مش موجود')) return 'الكود ده مش صح، اتأكد منه.';
      if (error.message.contains('الكود ده ملغي')) return 'الكود ده ملغي.';
      if (error.message.contains('انتهت مدته')) return 'الكود ده انتهت مدته، اطلب كود جديد.';
      if (error.message.contains('استُخدم بالكامل')) return 'الكود ده اتستخدم قبل كده بالكامل.';
      if (error.message.contains('rate limit')) {
        return 'بتبعت بسرعة أكتر من المسموح، استنى دقيقة وجرّب.';
      }
      // أخطاء إنشاء وإدارة المجموعات جاية من دوال السيرفر بالإنجليزي،
      // وكانت بتوصل للمستخدم زي ما هي («خطأ في الداتابيز: title required»).
      if (error.message.contains('title required')) {
        return 'اكتب اسم للمجموعة الأول.';
      }
      if (error.message.contains('at least one member')) {
        return 'محتاج عضو واحد على الأقل في المجموعة.';
      }
      if (error.message.contains('too many members')) {
        return 'عدد الأعضاء أكبر من المسموح.';
      }
      if (error.message.contains('chat is full')) {
        return 'المجموعة وصلت الحد الأقصى للأعضاء.';
      }
      if (error.message.contains('groups only')) return 'العملية دي للمجموعات بس.';
      if (error.message.contains('admins only')) {
        return 'المشرفين بس اللي يقدروا يعملوا ده.';
      }
      if (error.message.contains('لازم تسلّم')) return 'لازم تسلّم الملكية لحد تاني الأول.';
      if (error.message.contains('الأدمن')) return 'المشرف مش مسموح له بالعملية دي.';
      // رسالة عربية جاهزة من الدالة نفسها (زي رفض اسم المستخدم):
      // نعرضها زي ما هي بدل ما نغلّفها بـ«خطأ في الداتابيز».
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(error.message)) {
        return error.message;
      }
      return unexpectedError;
    }
    return unexpectedError;
  }
}

/// الإعداد لسه ما اكتملش (الـ Web client id مش موجود).
class GoogleNotConfigured implements Exception {
  const GoogleNotConfigured();
}

/// المتصفح رفض يفتح صفحة جوجل (الويب).
class GoogleLaunchFailed implements Exception {
  const GoogleLaunchFailed();
}

/// جوجل رجّع حساب من غير idToken — نادر، بس بيحصل لو الـ client غلط.
class GoogleNoToken implements Exception {
  const GoogleNoToken();
}

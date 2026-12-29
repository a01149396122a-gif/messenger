import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:http/http.dart' as http;

import 'perf_log.dart';
import 'request_timeout.dart';

/// مهل نداءات الشبكة — **قيمة لكل نوع**، مش رقم واحد للكل.
///
/// المشكلة اللي بيحلها الغلاف ده: ١٦٧ نداء شبكة في التطبيق، ٨ بس عليهم
/// مهلة. أي اتصال «بيعلّق» (السوكت مفتوح والسيرفر مش بيرد — مش مقطوع)
/// كان بيخلي الشاشة على سبينر للأبد: تسجيل الدخول، تغيير الاسم، حذف
/// مجموعة، تسليم الملكية، البحث… كلهم بيقفلوا نفسهم بـ`_busy` لحد ما
/// النداء يرجع، والنداء عمره ما بيرجع.
///
/// الحل مش في ١٦٧ مكان: [http.Client] واحد بيتمرر لـ
/// `Supabase.initialize(httpClient: …)`، فكل طلبات auth/rest/storage/
/// functions بتعدّي عليه.
///
/// **ليه مهل مختلفة:** رقم واحد للكل بيبقى غلط في الاتجاهين. مهلة قصيرة
/// (٢٠ث) على رفع صورة كبيرة أو تنزيل فيديو بتقطع شغل شغال. ومهلة طويلة
/// (٥ دقايق) على `select` بسيط بتسيب المستخدم واقف خمس دقايق على سبينر
/// بدل ما يقول «جرّب تاني» بعد ثانية.
abstract final class RequestTimeouts {
  /// نداء عادي: rest/auth/realtime-token. الأغلبية الساحقة من النداءات.
  static const Duration standard = Duration(seconds: 20); // design-lint: ok (مهلة شبكة، مش حركة)

  /// دوال Edge (`/functions/v1/`): `media-verify` (٣٠ث عند المستدعي)،
  /// `delete-account` (٦٠ث)، `link-preview`. شغل سيرفر مش استعلام.
  static const Duration function = Duration(seconds: 60); // design-lint: ok (مهلة شبكة، مش حركة)

  /// نقل ملفات (`/storage/v1/object`): رفع صورة/فيديو أو تنزيله. الحد
  /// الأقصى للميديا ١٥٠ ميجا، وعلى شبكة بطيئة الرفع بياخد دقايق. النداء
  /// ده هو اللي **مايتقطعش** بمهلة قصيرة.
  static const Duration transfer = Duration(minutes: 5); // design-lint: ok (مهلة شبكة، مش حركة)

  /// مهل حسب المسار — دالة خالصة عشان تتست لوحدها.
  static Duration forPath(String path) {
    if (path.contains('/storage/v1/object')) return transfer;
    if (path.contains('/functions/v1/')) return function;
    return standard;
  }
}

/// سقف زمني على كل طلب شبكة بيروح لـSupabase.
class TimedHttpClient extends http.BaseClient {
  TimedHttpClient(this._inner, {Duration Function(String path)? timeouts})
      : _timeouts = timeouts ?? RequestTimeouts.forPath;

  final http.Client _inner;

  /// دالة المهل — قابلة للحقن عشان التست يشتغل في ملي-ثانية بدل ٢٠ ثانية.
  final Duration Function(String path) _timeouts;

  /// أول طلب في حياة العملية: مساره وزمنه.
  ///
  /// أول نداء بيحمل تكلفة DNS + TLS + فتح الاتصال، واللي بعده بيلاقي
  /// الاتصال جاهز. من غير الرقمين دول أي نداء بطيء في الإقلاع (زي
  /// `boot_snapshot_rpc` = ٦٥٢ms) مش معروف: شبكة ولا سيرفر. القاعدة
  /// بتقول ٣١ms، فالفرق كله هنا.
  @visibleForTesting
  static String? debugFirstCallPath;

  @visibleForTesting
  static int? debugFirstCallMs;

  bool _firstCallSeen = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final String path = request.url.path;
    final Duration limit = _timeouts(path);
    final Stopwatch? watch =
        _firstCallSeen ? null : (Stopwatch()..start());
    // مفيش تغيير في مسار النجاح: الطلب بيروح زي ما هو، والمهلة بتلفّه بس.
    final Future<http.StreamedResponse> sent = _inner.send(request).timeout(
          limit,
          onTimeout: () => throw RequestTimeout(request.method, path, limit),
        );
    final Stopwatch? w = watch;
    if (w == null) return sent;
    _firstCallSeen = true;
    return sent.whenComplete(() {
      // لحد هنا الوقت اللي عدّى على أول طلب = تحضير الاتصال + رد السيرفر.
      debugFirstCallPath = path;
      debugFirstCallMs = w.elapsedMilliseconds;
      unawaited(PerfLog.record('net_first_call', w.elapsedMilliseconds));
    });
  }

  @override
  void close() => _inner.close();
}

/// الغلاف اللي بيتمرر لـ`Supabase.initialize` — مكان واحد في التطبيق.
http.Client createSupabaseHttpClient() => TimedHttpClient(http.Client());

/// بيفتح اتصال DNS/TLS لـSupabase **بدري**، من غير ما يستنى أي نتيجة.
///
/// ليه: أول نداء في حياة العملية بيدفع تحضير الاتصال (DNS + TLS + HTTP).
/// القياس على الجهاز: `boot_snapshot()` بتاخد ٣١ms على السيرفر و~٦٢٠ms
/// عند العميل — يعني الوقت كله في الاتصال مش في الاستعلام. النداء ده
/// بيتبعت بعد `Supabase.initialize` مباشرة، فالتحضير بيتوازى مع قراءة
/// الإعدادات المحلية (اللي بتاخد وقت قبل أول إطار) بدل ما يتحمّل في وش
/// أول نداء حقيقي.
///
/// `/auth/v1/health` أرخض مسار: بيرد `{"version": ...}` من غير توكن ومن
/// غير أي جدول. الرد نفسه مش مهم — المهم إن السوكت بيفتح ويتحفظ في
/// بركة الاتصالات اللي `http.Client` بيستخدمها.
///
/// فشله مش مشكلة: النداءات الحقيقية بتفتح اتصالها بنفسها لو ده فشل.
Future<void> warmUpSupabaseConnection(
  http.Client client, {
  required String baseUrl,
  Duration limit = const Duration(seconds: 5), // design-lint: ok (مهلة شبكة)
}) async {
  final Stopwatch watch = Stopwatch()..start();
  try {
    final http.StreamedResponse response = await client
        .send(http.Request('GET', Uri.parse('$baseUrl/auth/v1/health')))
        .timeout(limit);
    // لازم نقرا الجسم كله، وإلا الاتصال مايتحفظش في البركة للتاني.
    await response.stream.drain<void>();
    unawaited(PerfLog.record('net_warm', watch.elapsedMilliseconds));
  } catch (_) {
    unawaited(PerfLog.record('net_warm_failed', watch.elapsedMilliseconds));
  }
}

/// يمسك عميل Supabase نفسه عشان أول تركيز على الكومبوزر يجهّز الاتصال
/// قبل ما المستخدم يضغط إرسال. المحاولة غير حاجبة وفاشلة بأمان.
abstract final class SupabaseConnectionWarmup {
  static http.Client? _client;
  static String? _baseUrl;
  static Future<void>? _inFlight;
  static bool _composerFocusUsed = false;

  static void configure({
    required http.Client client,
    required String baseUrl,
  }) {
    _client = client;
    _baseUrl = baseUrl;
    _inFlight = null;
    _composerFocusUsed = false;
  }

  static Future<void> warmAtBoot() => _start();

  /// تحضير نفس الاتصال عند فتح محادثة أو رجوع التطبيق للمقدمة.
  /// الطلب غير حاجب، وفقط نداء متزامن يتشارك Future واحدًا.
  static Future<void> onChatOpenedOrResumed() => _start();

  /// تشغيل مرة واحدة عند أول تركيز، باستخدام نفس بركة الاتصالات.
  static Future<void> onFirstComposerFocus() {
    if (_composerFocusUsed) return Future<void>.value();
    _composerFocusUsed = true;
    return _start();
  }

  static Future<void> _start() {
    final http.Client? client = _client;
    final String? baseUrl = _baseUrl;
    if (client == null || baseUrl == null || baseUrl.isEmpty) {
      return Future<void>.value();
    }
    final Future<void>? inFlight = _inFlight;
    if (inFlight != null) return inFlight;
    late final Future<void> tracked;
    tracked = warmUpSupabaseConnection(
      client,
      baseUrl: baseUrl,
    ).whenComplete(() {
      if (identical(_inFlight, tracked)) _inFlight = null;
    });
    _inFlight = tracked;
    return tracked;
  }

  @visibleForTesting
  static void resetForTesting() {
    _client = null;
    _baseUrl = null;
    _inFlight = null;
    _composerFocusUsed = false;
  }
}

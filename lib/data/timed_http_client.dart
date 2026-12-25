import 'dart:async';

import 'package:http/http.dart' as http;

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

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final String path = request.url.path;
    final Duration limit = _timeouts(path);
    // مفيش تغيير في مسار النجاح: الطلب بيروح زي ما هو، والمهلة بتلفّه بس.
    return _inner.send(request).timeout(
          limit,
          onTimeout: () => throw RequestTimeout(request.method, path, limit),
        );
  }

  @override
  void close() => _inner.close();
}

/// الغلاف اللي بيتمرر لـ`Supabase.initialize` — مكان واحد في التطبيق.
http.Client createSupabaseHttpClient() => TimedHttpClient(http.Client());

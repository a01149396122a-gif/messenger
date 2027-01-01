/// معرّفات OAuth اللي جاية من مشروع Google Cloud.
///
/// [kGoogleWebClientId] هو الـ Web client id — ده اللي Supabase بيتحقق
/// بيه من الـ idToken، ولازم يكون نفس الـ client اللي متسجل في
/// مزوّد جوجل عند Supabase.
///
/// [kGoogleAndroidClientId] متسجل على بصمتي التوقيع (debug + release)،
/// ومش محتاجينه في الكود، بس بنسيبه موثّق هنا عشان يبقى واضح.
const String kGoogleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue:
      '918866966425-mc2m6ellvadbh34d97638kv08ui3eaqq.apps.googleusercontent.com',
);

/// الـ Android client متسجل على الباكدج والبصمة دي (من مشروع messenger-a51de):
///   package: com.abdullah.messenger
///   SHA-1:   0D:B7:CE:53:12:7B:6F:77:94:AD:2D:31:07:D2:2F:D6:6E:03:41:65
///   client:  918866966425-7s1ghpdeaviit87v3epd40k00b19ao80.apps.googleusercontent.com
/// مش محتاجينه في الكود — جوجل بتطابقه بنفسها — بس بنسيبه موثّق.
const String kGoogleAndroidClientId =
    '918866966425-7s1ghpdeaviit87v3epd40k00b19ao80.apps.googleusercontent.com';

/// عنوان نسخة الويب المنشورة.
///
/// مسجّل في Supabase: Authentication → URL Configuration (Site URL و
/// Redirect URLs). بيستخدم كـ `redirectTo` في مسار استرجاع كلمة السر
/// على الموبايل، لأن اللينك بيفتح المتصفح على نسخة الويب (مفيش deep link).
const String kWebAppUrl = 'https://a01149396122a-gif.github.io/messenger-web/';

/// عنوان الرجوع بعد الدخول بجوجل على الويب.
///
/// **بيتبع العنوان اللي التطبيق شغال عليه** (`Uri.base`) مش الإنتاج
/// دايمًا: نسخة `/staging/` كانت بترجع لنسخة الإنتاج، فالمستخدم بيدخل من
/// نسخة ويلاقي نفسه في نسخة تانية (أو من غير جلسة). نفس اللي بيتعمل في
/// مسار استعادة كلمة السر.
///
/// لازم كل عنوان من دول يكون مسجّل في Supabase (Authentication → URL
/// Configuration → Redirect URLs) وفي Google Cloud (Authorized JS origins).
String get googleWebRedirectUrl {
  final Uri base = Uri.base;
  final String path = base.path;
  final String dir = path.isEmpty
      ? '/'
      : path.endsWith('/')
          ? path
          : '${path.substring(0, path.lastIndexOf('/') + 1)}';
  return base.replace(path: dir, query: '', fragment: '').toString();
}

/// هل الإعداد خلص؟ طول ما الـ id فاضي، زرار جوجل بيقول للمستخدم إن
/// الدخول بجوجل لسه مش متظبط بدل ما يبقى زرار ميّت.
bool get googleSignInConfigured => kGoogleWebClientId.isNotEmpty;

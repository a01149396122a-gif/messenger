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
  defaultValue: '',
);

/// هل الإعداد خلص؟ طول ما الـ id فاضي، زرار جوجل بيقول للمستخدم إن
/// الدخول بجوجل لسه مش متظبط بدل ما يبقى زرار ميّت.
bool get googleSignInConfigured => kGoogleWebClientId.isNotEmpty;

import 'package:supabase_flutter/supabase_flutter.dart';

/// تسجيل الدخول: إيميل + باسورد بس. مفيش SMS ولا أرقام موبايل.
class AuthService {
  AuthService({SupabaseClient? client}) : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  User? get currentUser => _client.auth.currentUser;

  Future<AuthResponse> signIn(String email, String password) =>
      _client.auth.signInWithPassword(email: email.trim(), password: password);

  Future<AuthResponse> signUp(
    String email,
    String password,
    String displayName,
    String username,
  ) =>
      _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'username': username.trim().toLowerCase(),
          'display_name': displayName.trim(),
        },
      );

  Future<void> signOut() => _client.auth.signOut();

  static String arabicError(Object error) {
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) return 'الإيميل أو الباسورد غلط.';
      if (msg.contains('already registered') || msg.contains('already been registered')) {
        return 'الإيميل ده متسجل قبل كده.';
      }
      if (msg.contains('password should be at least')) return 'الباسورد قصير، خليه 6 حروف على الأقل.';
      if (msg.contains('invalid format') || msg.contains('unable to validate email')) {
        return 'صيغة الإيميل مش صحيحة.';
      }
      if (msg.contains('email not confirmed')) return 'لازم تأكد الإيميل من اللينك اللي اتبعتلك.';
      if (msg.contains('rate limit') || msg.contains('too many')) return 'محاولات كتير، استنى شوية وجرب.';
      return 'خطأ: ${error.message}';
    }
    if (error is PostgrestException) {
      if (error.code == '23505') return 'الاسم ده محجوز، جرّب غيره.';
      if (error.code == '42501') return 'مش مسموح لك تعمل العملية دي.';
      if (error.message.contains('rate limit')) {
        return 'بتبعت بسرعة أكتر من المسموح، استنى دقيقة وجرب.';
      }
      if (error.message.contains('لازم تسلّم')) return 'لازم تسلّم الملكية لحد تاني الأول.';
      if (error.message.contains('الأدمن')) return 'الأدمن مش مسموح له بالعملية دي.';
      return 'خطأ في الداتابيز: ${error.message}';
    }
    return 'حصل خطأ غير متوقع، جرب تاني.';
  }
}

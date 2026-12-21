/// بيانات مشروع Supabase بتاعك.
///
/// من لوحة Supabase: Project Settings → API
///   - Project URL        → supabaseUrl
///   - anon public key    → supabaseAnonKey
///
/// الـ anon key مكتوب في التطبيق عادي ومش سر: RLS هو اللي بيحمي البيانات.
/// عمرك ما تحط الـ service_role key هنا.
class SupabaseConfig {
  static const String supabaseUrl = 'https://mgfjceiordojeptwtspy.supabase.co';
  static const String supabaseAnonKey =
      'sb_publishable_N0OiMXBGYePzn5Cnnzc_Rg_ZSLh6qGP';

  static bool get isConfigured =>
      !supabaseUrl.startsWith('PUT_') && !supabaseAnonKey.startsWith('PUT_');
}

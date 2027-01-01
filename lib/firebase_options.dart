import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// بيانات مشروع Firebase — للإشعارات بس (FCM).
/// قاعدة البيانات والصلاحيات كلها على Supabase.
///
/// من Firebase Console → Project settings → General → Your apps (Android):
///   apiKey / appId / messagingSenderId / projectId
///
/// لو سبتها فاضية، التطبيق شغال عادي والإشعارات بس اللي بتتقفل.
class FirebaseConfig {
  static const String projectId = 'messenger-a51de';
  static const String apiKey = 'AIzaSyCGFzo-r9liBxOol_mgXdtS4XagFhF8M34';
  static const String appId = '1:918866966425:android:d7dfb1f1eaa0c18f590508';
  static const String messagingSenderId = '918866966425';

  static bool get isConfigured =>
      !projectId.startsWith('PUT_') &&
      !apiKey.startsWith('PUT_') &&
      !appId.startsWith('PUT_') &&
      !messagingSenderId.startsWith('PUT_');

  static FirebaseOptions get options => const FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: messagingSenderId,
        projectId: projectId,
      );
}

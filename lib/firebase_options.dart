import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// بيانات مشروع Firebase — للإشعارات بس (FCM).
/// قاعدة البيانات والصلاحيات كلها على Supabase.
///
/// من Firebase Console → Project settings → General → Your apps (Android):
///   apiKey / appId / messagingSenderId / projectId
///
/// لو سبتها فاضية، التطبيق شغال عادي والإشعارات بس اللي بتتقفل.
class FirebaseConfig {
  static const String projectId = 'PUT_FIREBASE_PROJECT_ID';
  static const String apiKey = 'PUT_FIREBASE_API_KEY';
  static const String appId = 'PUT_FIREBASE_APP_ID';
  static const String messagingSenderId = 'PUT_FIREBASE_SENDER_ID';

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

import 'package:shared_preferences/shared_preferences.dart';

/// إذن "لقاء الأصحاب من التليفونات".
///
/// مقفول من الأول، وبيتفتح بموافقة صريحة. الافتراضي مقفول لأن اللي
/// بيطلع من الجهاز بصمات أرقام، والبصمة دي ممكن تتطابق مع الرقم
/// بالتجربة — يعني مش سر، ولو حد مش عايزها يبقى من حقه إنها تفضل مقفولة.
class ContactsConsent {
  ContactsConsent._();

  static const String _keyEnabled = 'contacts_discovery_enabled';
  static const String _keyDeclined = 'contacts_discovery_declined';

  /// هل المستخدم وافق؟
  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnabled) ?? false;
  }

  /// هل رفض قبل كده؟ (عشان ما نزنقوش بالسؤال كل مرة)
  static Future<bool> wasDeclined() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDeclined) ?? false;
  }

  static Future<void> enable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, true);
    await prefs.setBool(_keyDeclined, false);
  }

  static Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, false);
    await prefs.setBool(_keyDeclined, true);
  }
}

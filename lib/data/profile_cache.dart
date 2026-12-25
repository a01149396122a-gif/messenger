import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/app_user.dart';

/// آخر نسخة معروفة من بروفايل المستخدم، محفوظة على الجهاز.
///
/// ليه: التطبيق بيقفل بشاشة خطأ «حصل خطأ غير متوقع» لما يفتح من غير نت،
/// لأن البروفايل كان بيتجاب من السيرفر بس. ومعاها الطابور محفوظ وكل حاجة،
/// بس المستخدم مش شايفها — يعني الرسالة المستنية بتضيع من قدامه حتى لو
/// اتحفظت. بالنسخة دي التطبيق بيفتح offline ويوري القايمة والرسايل
/// المستنية زي ما هي.
class ProfileCache {
  ProfileCache._();

  static final ProfileCache instance = ProfileCache._();

  String _key(String uid) => 'profile_cache_v1_$uid'; // design-lint: ok

  Future<void> save(AppUser user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(user.id),
        jsonEncode(<String, dynamic>{
          'id': user.id,
          'username': user.username,
          'display_name': user.displayName,
          'avatar_url': user.avatarUrl,
          'onboarded': user.onboarded,
          // phone_hash مش بيتحفظ على الجهاز: مش محتاجينه، والبصمة
          // مالهاش لازمة في التخزين المحلي.
        }),
      );
    } catch (_) {
      // الكاش رفاهية: فشل الكتابة مش بيمنع التطبيق
    }
  }

  Future<AppUser?> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(uid));
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      return AppUser.fromMap(Map<String, dynamic>.from(map));
    } catch (_) {
      return null;
    }
  }
}

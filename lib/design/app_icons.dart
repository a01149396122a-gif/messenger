import 'package:flutter/material.dart';

/// خريطة أيقونات التطبيق: عيلة واحدة (Material)، نمط واحد (مخطط/outlined)،
/// ووزن واحد — من مكان واحد.
///
/// المشكلة اللي الملف ده بيقفلها: كانت الشاشات بتكتب `Icons.xxx` مباشرة،
/// فقعدت أيقونة مليانة (filled) جنب أيقونة مخططة في نفس الصف، والاتنين
/// بيبانوا بوزنين مختلفين. الخريطة دي بتخلي القرار واحد، و
/// `test/design_icons_test.dart` بيفشل لو حد رجع كتب `Icons.` في الشاشات.
///
/// الأيقونات اللي مش ليها نسخة مخطط في Material مكتوب عليها [noOutlined]،
/// ودي بنبلغ عنها بدل ما نغيّر العيلة كلها عشان أيقونة واحدة.
abstract final class AppIcons {
  const AppIcons._();

  // ===== الهيدر =====
  static const IconData search = Icons.search;
  static const IconData saved = Icons.star_border;
  static const IconData profile = Icons.person_outline;
  static const IconData back = Icons.arrow_back;
  static const IconData more = Icons.more_vert;
  static const IconData close = Icons.close;

  // ===== الإعدادات =====
  static const IconData account = Icons.person_outline;
  static const IconData privacy = Icons.lock_outline;
  static const IconData appLock = Icons.fingerprint_outlined;
  static const IconData notifications = Icons.notifications_none;
  static const IconData storage = Icons.data_usage_outlined;
  static const IconData appearance = Icons.brightness_6_outlined;
  static const IconData chats = Icons.chat_bubble_outline;
  static const IconData help = Icons.help_outline;
  static const IconData language = Icons.language_outlined;
  static const IconData update = Icons.system_update_alt_outlined;
  static const IconData logout = Icons.logout_outlined;

  // ===== القوايم والحالات =====
  static const IconData newChat = Icons.chat_bubble_outline;
  static const IconData newGroup = Icons.group_add_outlined;
  static const IconData invite = Icons.person_add_alt_1_outlined;
  static const IconData group = Icons.people_outline;
  static const IconData emptyChats = Icons.forum_outlined;
  static const IconData offline = Icons.cloud_off_outlined;
  static const IconData ticket = Icons.confirmation_number_outlined;
  static const IconData muted = Icons.notifications_off_outlined;
  static const IconData pinned = Icons.push_pin_outlined;
  static const IconData savedChat = Icons.bookmark_border;

  // ===== البروفايل =====
  static const IconData edit = Icons.edit_outlined;
  static const IconData delete = Icons.delete_outline;
  static const IconData verified = Icons.verified_user_outlined;
  static const IconData profileSettings = Icons.settings_outlined;
  static const IconData deviceStorage = Icons.sd_storage_outlined;
  static const IconData gallery = Icons.photo_library_outlined;
  static const IconData camera = Icons.photo_camera_outlined;
  static const IconData device = Icons.phone_android_outlined;

  // ===== عناصر تحكّم =====
  // استثناء مقصود: علامة الصح وزر الاختيار المخططين أضعف بصريًا من
  // المليانين على 22dp — المليان هو اللي بيتقري. القاعدة «مخطط دايمًا»
  // بتتوقف عند الحالة دي، والاستثناء مكتوب هنا بدل ما يبقى صامت.
  static const IconData check = Icons.check;
  static const IconData radioOn = Icons.radio_button_checked;
  static const IconData radioOff = Icons.radio_button_unchecked;

  /// أيقونات ليها نسخة مخطط فعلًا. لو أيقونة في الخريطة مش هنا، معناها
  /// إن Material ملهاش نسخة مخطط ودي استثناء لازم يتبلّغ عنه.
  static const Set<IconData> noOutlined = <IconData>{};
}

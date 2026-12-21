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


  // ===== أيقونات باقي الشاشات (نفس العيلة، نفس النمط) =====
  static const IconData accountCircleOutlined = Icons.account_circle_outlined;
  static const IconData addCircleOutline = Icons.add_circle_outline_outlined;
  static const IconData addLink = Icons.add_link_outlined;
  static const IconData addPhotoAlternateOutlined = Icons.add_photo_alternate_outlined;
  static const IconData addRounded = Icons.add_outlined;
  static const IconData alarmOutlined = Icons.alarm_outlined;
  static const IconData alternateEmail = Icons.alternate_email_outlined;
  static const IconData attachFileRounded = Icons.attach_file_outlined;
  static const IconData backspaceOutlined = Icons.backspace_outlined;
  static const IconData badgeOutlined = Icons.badge_outlined;
  static const IconData batterySaverOutlined = Icons.battery_saver_outlined;
  static const IconData block = Icons.block_outlined;
  static const IconData blockOutlined = Icons.block_outlined;
  static const IconData blockRounded = Icons.block_outlined;
  static const IconData boltOutlined = Icons.bolt_outlined;
  static const IconData bookmarkBorderRounded = Icons.bookmark_border_outlined;
  static const IconData brokenImageOutlined = Icons.broken_image_outlined;
  static const IconData brushOutlined = Icons.brush_outlined;
  static const IconData cakeOutlined = Icons.cake_outlined;
  static const IconData calculateOutlined = Icons.calculate_outlined;
  static const IconData call = Icons.call_outlined;
  static const IconData callEnd = Icons.call_end_outlined;
  static const IconData callMade = Icons.call_made_outlined;
  static const IconData callOutlined = Icons.call_outlined;
  static const IconData callReceived = Icons.call_received_outlined;
  static const IconData cardGiftcardOutlined = Icons.card_giftcard_outlined;
  static const IconData checkCircle = Icons.check_circle_outlined;
  static const IconData checkRounded = Icons.check_outlined;
  static const IconData chevronLeft = Icons.chevron_left_outlined;
  static const IconData chevronLeftRounded = Icons.chevron_left_outlined;
  static const IconData chevronRight = Icons.chevron_right_outlined;
  static const IconData chevronRightRounded = Icons.chevron_right_outlined;
  static const IconData closeRounded = Icons.close_outlined;
  static const IconData deleteOutlineRounded = Icons.delete_outline_outlined;
  static const IconData doneAll = Icons.done_all_outlined;
  static const IconData downloadOutlined = Icons.download_outlined;
  static const IconData downloadRounded = Icons.download_outlined;
  static const IconData ecoOutlined = Icons.eco_outlined;
  static const IconData emojiEmotionsOutlined = Icons.emoji_emotions_outlined;
  static const IconData errorOutlineRounded = Icons.error_outline_outlined;
  static const IconData flagOutlined = Icons.flag_outlined;
  static const IconData forwardRounded = Icons.forward_outlined;
  static const IconData grain = Icons.grain_outlined;
  static const IconData groups = Icons.groups_outlined;
  static const IconData groupsRounded = Icons.groups_outlined;
  static const IconData headphonesOutlined = Icons.headphones_outlined;
  static const IconData headsetOff = Icons.headset_off_outlined;
  static const IconData hourglassEmptyRounded = Icons.hourglass_empty_outlined;
  static const IconData icecreamOutlined = Icons.icecream_outlined;
  static const IconData imageOutlined = Icons.image_outlined;
  static const IconData infoOutline = Icons.info_outline;
  static const IconData insertDriveFileOutlined = Icons.insert_drive_file_outlined;
  static const IconData iosShareRounded = Icons.ios_share_outlined;
  static const IconData keyboardArrowUpRounded = Icons.keyboard_arrow_up_outlined;
  static const IconData linkOff = Icons.link_off_outlined;
  static const IconData localCafeOutlined = Icons.local_cafe_outlined;
  static const IconData localFloristOutlined = Icons.local_florist_outlined;
  static const IconData mailOutlineRounded = Icons.mail_outline_outlined;
  static const IconData mic = Icons.mic_outlined;
  static const IconData micNone = Icons.mic_none_outlined;
  static const IconData micNoneOutlined = Icons.mic_none_outlined;
  static const IconData micOff = Icons.mic_off_outlined;
  static const IconData monitorHeartOutlined = Icons.monitor_heart_outlined;
  static const IconData moreVertRounded = Icons.more_vert_outlined;
  static const IconData movieOutlined = Icons.movie_outlined;
  static const IconData musicNoteOutlined = Icons.music_note_outlined;
  static const IconData networkCell = Icons.network_cell_outlined;
  static const IconData northEastRounded = Icons.north_east_outlined;
  static const IconData notificationsActiveOutlined = Icons.notifications_active_outlined;
  static const IconData openInFullRounded = Icons.open_in_full_outlined;
  static const IconData password = Icons.password_outlined;
  static const IconData pauseRounded = Icons.pause_outlined;
  static const IconData person = Icons.person_outlined;
  static const IconData personAddAltOutlined = Icons.person_add_alt_outlined;
  static const IconData personRemoveOutlined = Icons.person_remove_outlined;
  static const IconData personRounded = Icons.person_outlined;
  static const IconData phoneOutlined = Icons.phone_outlined;
  static const IconData photoOutlined = Icons.photo_outlined;
  static const IconData pinOutlined = Icons.pin_outlined;
  static const IconData playArrowRounded = Icons.play_arrow_outlined;
  static const IconData playCircleOutline = Icons.play_circle_outline_outlined;
  static const IconData playCircleOutlineRounded = Icons.play_circle_outline_outlined;
  static const IconData public = Icons.public_outlined;
  static const IconData publicRounded = Icons.public_outlined;
  static const IconData refresh = Icons.refresh_outlined;
  static const IconData schedule = Icons.schedule_outlined;
  static const IconData searchOffRounded = Icons.search_off_outlined;
  static const IconData sendRounded = Icons.send_outlined;
  static const IconData shoppingBagOutlined = Icons.shopping_bag_outlined;
  static const IconData speedOutlined = Icons.speed_outlined;
  static const IconData sportsBasketballOutlined = Icons.sports_basketball_outlined;
  static const IconData star = Icons.star_outlined;
  static const IconData starBorderRounded = Icons.star_border_outlined;
  static const IconData starRounded = Icons.star_outlined;
  static const IconData swapVert = Icons.swap_vert_outlined;
  static const IconData syncRounded = Icons.sync_outlined;
  static const IconData timerOutlined = Icons.timer_outlined;
  static const IconData tripOrigin = Icons.trip_origin_outlined;
  static const IconData umbrellaOutlined = Icons.umbrella_outlined;
  static const IconData vibration = Icons.vibration_outlined;
  static const IconData videocamOffOutlined = Icons.videocam_off_outlined;
  static const IconData videocamOutlined = Icons.videocam_outlined;
  static const IconData visibilityOffOutlined = Icons.visibility_off_outlined;
  static const IconData visibilityOutlined = Icons.visibility_outlined;
  static const IconData volumeDown = Icons.volume_down_outlined;
  static const IconData volumeOffRounded = Icons.volume_off_outlined;
  static const IconData volumeUp = Icons.volume_up_outlined;
  static const IconData volumeUpOutlined = Icons.volume_up_outlined;
  static const IconData volumeUpRounded = Icons.volume_up_outlined;
  static const IconData warningAmberRounded = Icons.warning_amber_outlined;
  static const IconData wifi = Icons.wifi_outlined;

  /// أيقونات ليها نسخة مخطط فعلًا. لو أيقونة في الخريطة مش هنا، معناها
  /// إن Material ملهاش نسخة مخطط ودي استثناء لازم يتبلّغ عنه.
  static const Set<IconData> noOutlined = <IconData>{};
}

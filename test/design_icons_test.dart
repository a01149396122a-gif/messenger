import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// حارس: الشاشات ما بترسمش أيقونات بنفسها.
///
/// السبب: كان كل ملف بيكتب `Icons.xxx`، فقعدت أيقونة مليانة جنب أيقونة
/// مخططة في نفس الصف — وزنهم مختلف والعين بتحس بيه قبل ما تعرف السبب.
/// القرار بقى في `lib/design/app_icons.dart` بس (عيلة Material، نمط مخطط)،
/// والاختبار ده بيفشل لو رجع حد كتب أيقونة في شاشة.
///
/// chat_screen.dart مستثنى: الشات لسه عند صاحبه وهيتحوّل لما يتسلّم.
/// الشاشات اللي لسه ما اتحوّلتش. القايمة دي لازم تقصر بس — أي ملف جديد
/// بيستخدم أيقونة بيبان في الاختبار. الهدف صفر.
const Set<String> _notMigratedYet = <String>{
    'lib/features/auth/new_password_screen.dart',
    'lib/features/auth/sign_in_screen.dart',
    'lib/features/calls/call_button.dart',
    'lib/features/calls/call_history_screen.dart',
    'lib/features/calls/call_screen.dart',
    'lib/features/chat/cached_media_image.dart',
    'lib/features/chat/chat_doodle_painter.dart',
    'lib/features/chat/chat_wallpaper_sheet.dart',
    'lib/features/chat/forward_picker.dart',
    'lib/features/chat/group_info_screen.dart',
    'lib/features/chat/media_preview_screen.dart',
    'lib/features/chat/media_send_sheet.dart',
    'lib/features/chat/media_viewer.dart',
    'lib/features/chat/search_messages_sheet.dart',
    'lib/features/chat/sticker_picker_sheet.dart',
    'lib/features/chat/video_bubble.dart',
    'lib/features/chat/video_player_screen.dart',
    'lib/features/chats/starred_screen.dart',
    'lib/features/common/user_avatar.dart',
    'lib/features/lock/lock_screen.dart',
    'lib/features/permissions/permissions_screen.dart',
    'lib/features/profile/blocked_users_screen.dart',
    'lib/features/profile/delete_account_screen.dart',
    'lib/features/profile/profile_screen.dart',
    'lib/features/settings/account_settings_screen.dart',
    'lib/features/settings/app_lock_settings_screen.dart',
    'lib/features/settings/chats_settings_screen.dart',
    'lib/features/settings/data_storage_screen.dart',
    'lib/features/settings/help_screen.dart',
    'lib/features/settings/notifications_settings_screen.dart',
    'lib/features/settings/privacy_contacts_screen.dart',
    'lib/features/settings/privacy_settings_screen.dart',
    'lib/features/status/status_composer_screen.dart',
    'lib/features/status/status_delete_dialog.dart',
    'lib/features/status/status_image.dart',
    'lib/features/status/status_report_sheet.dart',
    'lib/features/status/status_ring.dart',
    'lib/features/status/status_tray.dart',
    'lib/features/status/status_viewer_screen.dart',
    'lib/features/status/status_viewers_sheet.dart',
    'lib/features/update/update_banner.dart',
};

void main() {
  test('مفيش أيقونة مكتوبة في الشاشات خارج خريطة AppIcons', () {
    final offenders = <String>[];
    final files = Directory('lib/features')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.endsWith('features/chat/chat_screen.dart'))
        .where((f) => !_notMigratedYet.contains(f.path));

    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.contains('// design-icons: ok')) continue;
        final match = RegExp(r'(?<![A-Za-z])Icons\.[a-zA-Z_]').firstMatch(line);
        if (match != null) {
          offenders.add('${file.path}:${i + 1} — ${match.group(0)}');
        }
      }
    }

    expect(offenders, isEmpty,
        reason: 'أيقونات مكتوبة في الشاشات (انقلها لـ AppIcons):\n'
            '${offenders.join('\n')}');
  });
}

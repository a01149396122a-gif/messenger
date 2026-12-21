import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';

/// حارس: مفيش قيمة بصرية مكتوبة في الشاشات.
///
/// كل لون/خط/مدة حركة/منحنى/مسافة/استدارة/شفافية لازم ييجي من
/// `lib/design/app_design.dart` أو من التوكنز اللي بيقراها الثيم.
///
/// القواعد بتتطبق على نص الملف كله مش على سطر واحد، فالاستدعاء اللي مقسوم
/// على كذا سطر بيتفحص زي اللي في سطر واحد.
///
/// الاستثناء الوحيد: سطر معلّم بـ `// design-lint: ok` **والسبب مكتوب على
/// نفس السطر** (زي `// design-lint: ok (مهلة شبكة، مش حركة)`). تعليق في
/// السطر اللي فوق مش استثناء، و`ok` من غير سبب مش استثناء.
void main() {
  const allowedDirs = <String>[
    'lib/design/', // الإعداد نفسه
    'lib/theme/', // تعريفات التوكنز والثيم (بما فيها status_tokens)
  ];

  // رقم غير صفري مكتوب حرفيًا. الصفر مش قيمة تصميم (صفر فراغ أو صفر شفافية
  // مش حاجة الملف ده بيحميها).
  const num = r'(?:0*[1-9]\d*(?:\.\d+)?|0?\.\d*[1-9]\d*)';

  final rules = <String, List<RegExp>>{
    'لون مثبت': <RegExp>[RegExp(r'Color\(0x'), RegExp(r'Color\.fromARGB')],
    'لون من Material': <RegExp>[RegExp(r'(?<![A-Za-z])Colors\.')],
    'اسم خط مثبت': <RegExp>[RegExp(r'fontFamily\s*:')],
    // حجم خط رقمه مكتوب في الشاشة؛ لو جاي من توكن
    // (context.typography.x.fontSize) فده مسموح لأنه مش قيمة مثبتة.
    'حجم خط مثبت': <RegExp>[RegExp(r'fontSize:\s*(?:\d|\?)')],
    'منحنى حركة مثبت': <RegExp>[RegExp(r'(?<![A-Za-z])Curves\.')],
    'مدة حركة مثبتة': <RegExp>[
      RegExp(
        r'Duration\((?:milliseconds|seconds|microseconds|minutes|hours):\s*\d',
      ),
    ],
    // شفافية رقمها مكتوب: استخدم `Opacities.a45` أو توكن نص صريح.
    // (صفر شفافية مسموح: ده عنصر مخفي مش قيمة تصميم.)
    'شفافية خام': <RegExp>[
      RegExp(r'withOpacity\(\s*' + num),
      RegExp(r'withValues\(\s*alpha:\s*' + num),
    ],
    // ضباب حي وأنيميشن متكرر في الخلفية: ممنوعين في التطبيق كله.
    'ضباب حي': <RegExp>[RegExp(r'BackdropFilter\(')],
    'أنيميشن متكرر': <RegExp>[RegExp(r'\.repeat\(')],
    // المسافات والاستدارات: أي رقم مكتوب جوه EdgeInsets (أو نسختها
    // الاتجاهية) أو SizedBox أو Radius أو ظل أو Offset.
    // `Space.u12` / `Radii.r16` مسموحين لأن الرقم ملزوق بحرف.
    'مسافة مثبتة': <RegExp>[
      RegExp(
        r'EdgeInsets(?:Directional)?\.(?:all|symmetric|only|fromLTRB|fromSTEB)\('
        r'[^)]*?[:(,]\s*' + num,
      ),
      RegExp(r'SizedBox\((?:height|width):\s*' + num),
      RegExp(r'SizedBox\.square\([^)]*?[:(,]\s*' + num),
    ],
    'استدارة مثبتة': <RegExp>[
      RegExp(r'(?:Border)?Radius\.circular\(\s*' + num),
      RegExp(
        r'BorderRadiusDirectional\.(?:only|all)\([^)]*?[:(,]\s*' + num,
      ),
    ],
    'ظل مثبت': <RegExp>[
      RegExp(r'(?:blurRadius|spreadRadius):\s*' + num),
    ],
    'إزاحة مثبتة': <RegExp>[
      RegExp(
        r'(?<![A-Za-z])Offset\(\s*-?' + num + r'\s*,\s*-?' + num + r'\s*\)',
      ),
    ],
    // القواعد اللي تحت اتضافت مع توكنز جدول ٤: كانت قبل كده مسموحة.
    'ارتفاع ظل مثبت': <RegExp>[RegExp(r'elevation:\s*' + num)],
    'لون RGBO مثبت': <RegExp>[RegExp(r'Color\.fromRGBO')],
    'شفافية withAlpha مثبتة': <RegExp>[RegExp(r'withAlpha\(\s*' + num)],
    'شفافية Opacity مثبتة': <RegExp>[RegExp(r'Opacity\(opacity:\s*' + num)],
  };

  /// قواعد بترصد أرقام لسه موجودة في شاشات قديمة. مش مسموح تزيد؛ مسموح
  /// تنقص لما حد ينضّف (ratchet). أي ملف جديد لازم يبدأ من صفر.
  final ratchetRules = <String, RegExp>{
    'مقاس أيقونة مثبت': RegExp(r'(?<![A-Za-z])size:\s*' + num),
    'سُمك خط مثبت': RegExp(r'strokeWidth:\s*' + num),
    'قيد مقاس مثبت': RegExp(r'(?:min|max)(?:Width|Height):\s*' + num),
  };

  const exemptions = <String>[
    'Colors.transparent', // مش لون، ده «من غير خلفية»
  ];

  final reason = RegExp(r'//\s*design-lint:\s*ok\s+\S');

  test('مفيش قيم بصرية مثبتة بره ملفات الإعداد', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (allowedDirs.any(entity.path.startsWith)) continue;

      final raw = entity.readAsStringSync();
      final lines = raw.split('\n');
      final code = _withoutComments(raw);

      for (final rule in rules.entries) {
        for (final pattern in rule.value) {
          for (final match in pattern.allMatches(code)) {
            final tail = code.substring(match.end);
            if (exemptions.any((e) => tail.startsWith(e.split('.').last))) {
              continue;
            }
            final lineNo =
                '\n'.allMatches(code.substring(0, match.start)).length + 1;
            if (reason.hasMatch(lines[lineNo - 1])) continue;
            offenders.add(
              '${entity.path}:$lineNo — ${rule.key}: '
              '${match.group(0)!.replaceAll('\n', ' ')}',
            );
          }
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'قيم بصرية مكتوبة في الشاشات (انقلها للإعداد أو علّم نفس السطر '
          'بسبب مكتوب: // design-lint: ok (السبب)):\n'
          '${offenders.join('\n')}',
    );
  });

  test('مفيش أرقام مقاسات جديدة في الشاشات (ratchet)', () {
    final grew = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (allowedDirs.any(entity.path.startsWith)) continue;

      final raw = entity.readAsStringSync();
      final lines = raw.split('\n');
      final code = _withoutComments(raw);

      for (final rule in ratchetRules.entries) {
        var count = 0;
        for (final match in rule.value.allMatches(code)) {
          final lineNo =
              '\n'.allMatches(code.substring(0, match.start)).length + 1;
          if (reason.hasMatch(lines[lineNo - 1])) continue;
          count++;
        }
        const baselineKey = <String, String>{
          'مقاس أيقونة مثبت': 'size',
          'سُمك خط مثبت': 'strokeWidth',
          'قيد مقاس مثبت': 'constraints',
        };
        final allowed =
            (_ratchetBaseline[entity.path] ?? const <String, int>{})[
                    baselineKey[rule.key]] ??
                0;
        if (count > allowed) {
          grew.add('${entity.path} — ${rule.key}: $count > المسموح $allowed');
        }
      }
    }

    expect(
      grew,
      isEmpty,
      reason: 'أرقام مقاسات زادت عن اللي كان موجود. استخدم توكن '
          '(Sizes.iconMd / Layout.maxWidthList ...) أو علّم السطر بسبب:\n'
          '${grew.join('\n')}',
    );
  });

  test('كل الباليتات بنفس المفاتيح ومفيش لون خارج الباليت', () {
    final emeraldLight = AppTheme.emeraldLight.toMap();
    final palettes = <String, Map<String, Color>>{
      'emerald dark': AppTheme.emeraldDark.toMap(),
      'ocean light': AppTheme.oceanLight.toMap(),
      'ocean dark': AppTheme.oceanDark.toMap(),
    };

    for (final entry in palettes.entries) {
      expect(
        entry.value.keys.toSet(),
        emeraldLight.keys.toSet(),
        reason: '${entry.key} ناقصها أو زيادة فيها مفاتيح عن emerald light',
      );
    }
  });
}

/// عدد المخالفات الموجود وقت ما القاعدة اتضافت — لكل ملف ولكل قاعدة.
/// الرقم ده بيمنع الزيادة، وبيسمح بالنقص.
const Map<String, Map<String, int>> _ratchetBaseline = <String, Map<String, int>>{
  'lib/app.dart': <String, int>{'size': 2, 'strokeWidth': 1},
  'lib/data/avatar_service.dart': <String, int>{'constraints': 4},
  'lib/features/auth/forgot_password_sheet.dart': <String, int>{'strokeWidth': 2},
  'lib/features/auth/invite_code_dialog.dart': <String, int>{'strokeWidth': 1},
  'lib/features/auth/new_password_screen.dart': <String, int>{'size': 1, 'strokeWidth': 1},
  'lib/features/auth/profile_setup_screen.dart': <String, int>{'strokeWidth': 1},
  'lib/features/auth/sign_in_screen.dart': <String, int>{'size': 2, 'strokeWidth': 2},
  'lib/features/calls/call_history_screen.dart': <String, int>{'strokeWidth': 1},
  'lib/features/calls/call_screen.dart': <String, int>{'size': 5},
  'lib/features/chat/cached_media_image.dart': <String, int>{'strokeWidth': 1},
  'lib/features/chat/chat_screen.dart': <String, int>{'constraints': 3, 'size': 17, 'strokeWidth': 4},
  'lib/features/chat/chat_wallpaper_sheet.dart': <String, int>{'size': 3},
  'lib/features/chat/forward_picker.dart': <String, int>{'size': 3},
  'lib/features/chat/link_preview_card.dart': <String, int>{'constraints': 1},
  'lib/features/chat/media_preview_screen.dart': <String, int>{'constraints': 2, 'size': 2},
  'lib/features/chat/media_send_sheet.dart': <String, int>{'constraints': 1},
  'lib/features/chat/media_viewer.dart': <String, int>{'size': 1},
  'lib/features/chat/search_messages_sheet.dart': <String, int>{'constraints': 1},
  'lib/features/chat/sticker_import_sheet.dart': <String, int>{'constraints': 1},
  'lib/features/chat/sticker_picker_sheet.dart': <String, int>{'size': 1},
  'lib/features/chat/video_bubble.dart': <String, int>{'constraints': 4, 'size': 6, 'strokeWidth': 3},
  'lib/features/chat/video_player_screen.dart': <String, int>{'size': 1, 'strokeWidth': 1},
  'lib/features/chat/voice_waveform.dart': <String, int>{'strokeWidth': 1},
  'lib/features/chats/chat_list_screen.dart': <String, int>{'constraints': 1, 'size': 5},
  'lib/features/lock/lock_screen.dart': <String, int>{'size': 3, 'strokeWidth': 1},
  'lib/features/permissions/permissions_screen.dart': <String, int>{'size': 2},
  'lib/features/profile/avatar_crop_screen.dart': <String, int>{'strokeWidth': 1},
  'lib/features/profile/change_username_dialog.dart': <String, int>{'strokeWidth': 2},
  'lib/features/profile/delete_account_screen.dart': <String, int>{'size': 1, 'strokeWidth': 1},
  'lib/features/profile/profile_screen.dart': <String, int>{'size': 11, 'strokeWidth': 1},
  'lib/features/settings/chats_settings_screen.dart': <String, int>{'size': 2},
  'lib/features/settings/help_screen.dart': <String, int>{'size': 1},
  'lib/features/settings/settings_screen.dart': <String, int>{'size': 1},
  'lib/features/settings/settings_widgets.dart': <String, int>{'size': 6},
  'lib/features/status/status_composer_screen.dart': <String, int>{'constraints': 2, 'size': 5, 'strokeWidth': 1},
  'lib/features/status/status_delete_dialog.dart': <String, int>{'constraints': 1, 'size': 1},
  'lib/features/status/status_image.dart': <String, int>{'size': 1, 'strokeWidth': 7},
  'lib/features/status/status_report_sheet.dart': <String, int>{'strokeWidth': 1},
  'lib/features/status/status_tray.dart': <String, int>{'size': 4},
  'lib/features/status/status_viewer_screen.dart': <String, int>{'constraints': 2, 'size': 4, 'strokeWidth': 1},
  'lib/features/status/status_viewers_sheet.dart': <String, int>{'size': 2},
  'lib/features/update/update_banner.dart': <String, int>{'size': 2},
  'lib/features/update/update_sheet.dart': <String, int>{'strokeWidth': 1},
  'lib/main.dart': <String, int>{'size': 1},
  'lib/widgets/app_empty_state.dart': <String, int>{'constraints': 1, 'size': 1},
};

/// نفس الملف بعد ما التعليقات بتتحول لمسافات (بنفس الطول) عشان أرقام
/// السطور ومكان كل مطابقة يفضلوا زي ما هما، والتعليقات ما تتفحصش.
String _withoutComments(String source) {
  final out = StringBuffer();
  for (final line in source.split('\n')) {
    final match = RegExp(r'(^|\s)//').firstMatch(line);
    if (match == null) {
      out.write(line);
    } else {
      final cut = match.start + match.group(1)!.length;
      out.write(line.substring(0, cut));
      out.write(' ' * (line.length - cut));
    }
    out.write('\n');
  }
  return out.toString();
}

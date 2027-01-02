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
/// على كذا سطر بيتفحص زي اللي في سطر واحد. التوسعة دي ضافت الأربع حالات
/// اللي كانت بتفلت: `SizedBox(` اللي باراميتره في سطر تحته،
/// `Container(width: 40)`، `Wrap(spacing: 8)`، و`Offset(0, 6)` (الإزاحة
/// اللي فيها صفر كانت بتفلت لأن القاعدة القديمة كانت بتطلب رقمين مش صفر).
///
/// الاستثناء الوحيد: سطر معلّم بـ `// design-lint: ok` **والسبب مكتوب على
/// نفس السطر** (زي `// design-lint: ok (مهلة شبكة، مش حركة)`). تعليق في
/// السطر اللي فوق مش استثناء، و`ok` من غير سبب مش استثناء.
void main() {
  test('مفيش قيم بصرية مثبتة بره ملفات الإعداد', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (_allowedDirs.any(entity.path.startsWith)) continue;
      if (_isGenerated(entity.path)) continue;
      offenders.addAll(
        lintViolations(entity.path, entity.readAsStringSync()),
      );
    }

    expect(
      offenders,
      isEmpty,
      reason: 'قيم بصرية مكتوبة في الشاشات (انقلها للإعداد أو علّم نفس السطر '
          'بسبب مكتوب: // design-lint: ok (السبب)):\n'
          '${offenders.join('\n')}',
    );
  });

  test('عدد ماركرات الاستثناء ما بيزيدش (سقف مرئي)', () {
    var total = 0;
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      total += _reason.allMatches(entity.readAsStringSync()).length;
    }
    expect(
      total,
      lessThanOrEqualTo(_markerBudget),
      reason: 'ماركرات الاستثناء زادت عن السقف ($_markerBudget). كل ماركر '
          'جديد لازم يتحل بتوكن الأول؛ ولو مفيش توكن، السبب يتكتب في '
          '`_markerBudget` هنا عشان العدد يفضل مرئي.',
    );
  });

  test('مفيش أرقام مقاسات جديدة في الشاشات (ratchet)', () {
    final grew = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (_allowedDirs.any(entity.path.startsWith)) continue;
      if (_isGenerated(entity.path)) continue;

      final counts = ratchetCounts(entity.path, entity.readAsStringSync());
      final allowed = _ratchetBaseline[entity.path] ?? const <String, int>{};
      for (final entry in counts.entries) {
        final cap = allowed[entry.key] ?? 0;
        if (entry.value > cap) {
          grew.add(
            '${entity.path} — ${entry.key}: ${entry.value} > المسموح $cap',
          );
        }
      }
    }

    expect(
      grew,
      isEmpty,
      reason: 'أرقام مقاسات زادت عن اللي كان موجود. استخدم توكن '
          '(Space.u12 / Sizes.iconMd / Layout.maxWidthList ...) أو علّم السطر '
          'بسبب:\n${grew.join('\n')}',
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

  group('القواعد نفسها', () {
    test('بتمسك ويدجت مكتوب غلط — سطر واحد ومتعدد الأسطر', () {
      const bad = <String>[
        'SizedBox(\n  height: 12,\n)',
        'SizedBox(\n  width: 24,\n)',
        'SizedBox(height: 12)',
        'Container(\n  width: 40,\n)',
        'Container(height: 36)',
        'Wrap(\n  spacing: 8,\n)',
        'Wrap(spacing: 8, runSpacing: 4)',
        'Transform.translate(offset: const Offset(0, 6))',
        'Transform.translate(offset: const Offset(4, 0))',
      ];

      for (final snippet in bad) {
        expect(
          _caught(snippet),
          isTrue,
          reason: 'القاعدة ما مسكتش: ${snippet.replaceAll('\n', ' ')}',
        );
      }
    });

    test('وبتسيب النسخة اللي بتقرا من التوكنز', () {
      const good = '''
Widget ok() => Column(
  children: <Widget>[
    SizedBox(height: Space.u12),
    SizedBox(
      width: Space.u24,
    ),
    Container(
      width: Sizes.avatarMd,
    ),
    Wrap(
      spacing: Space.u8,
    ),
    Transform.translate(offset: const Offset(0, Space.u0)),
  ],
);
''';
      expect(_caught(good), isFalse);
    });

    test('والاستثناء لازم يكون على نفس السطر وبسبب مكتوب', () {
      const onSameLine =
          'SizedBox(\n  height: 12,\n), // design-lint: ok (سطر تجريبي)';
      const onLineAbove =
          '// design-lint: ok (سطر تجريبي)\nSizedBox(\n  height: 12,\n)';
      const noReason = 'SizedBox(\n  height: 12,\n), // design-lint: ok';

      expect(_caught(onSameLine), isFalse);
      expect(_caught(onLineAbove), isTrue);
      expect(_caught(noReason), isTrue);
    });

    test('ratchet بيعد الجديد وبيسيب التوكنز', () {
      const snippet = 'SizedBox(\n  height: 12,\n)';
      expect(
        ratchetCounts('lib/features/x.dart', snippet),
        <String, int>{'sizedBox': 1},
      );
      expect(
        ratchetCounts('lib/features/x.dart', 'SizedBox(height: Space.u12)'),
        isEmpty,
      );
    });
  });
}

/// الحارس بيمسك الحاجة لو خالفت قاعدة صارمة، أو لو زوّدت عدد قاعدة
/// ratchet فوق المسموح (ملف جديد مسموحه صفر).
bool _caught(String source) =>
    lintViolations('lib/features/x.dart', source).isNotEmpty ||
    ratchetCounts('lib/features/x.dart', source).isNotEmpty;

const List<String> _allowedDirs = <String>[
  'lib/design/', // الإعداد نفسه
  'lib/theme/', // تعريفات التوكنز والثيم (بما فيها status_tokens)
  'lib/core/', // توكنز الميزات (voice_tokens, feature flags, haptics)
  // أدوات قياس مطوّرين، مش واجهة مستخدم: `media_bench` بيتشغّل من
  // `main.dart` ورا `--dart-define=MEDIA_BENCH=1`، و`voice_preview` نقطة
  // دخول لوحدها (`flutter build web -t lib/dev/voice_preview.dart`).
  'lib/dev/',
];

// رقم غير صفري مكتوب حرفيًا. الصفر مش قيمة تصميم (صفر فراغ أو صفر شفافية
// مش حاجة الملف ده بيحميها).
const String _num = r'(?:0*[1-9]\d*(?:\.\d+)?|0?\.\d*[1-9]\d*)';

final Map<String, List<RegExp>> _rules = <String, List<RegExp>>{
  'لون مثبت': <RegExp>[RegExp(r'Color\(0x'), RegExp(r'Color\.fromARGB')],
  'لون من Material': <RegExp>[RegExp(r'(?<![A-Za-z])Colors\.')],
  // اسم عيلة خط مكتوب حرفيًا. `AppFonts.x` توكن مش اسم حرفي، فمسموح.
  'اسم خط مثبت': <RegExp>[RegExp(r'fontFamily\s*:(?!\s*AppFonts\.)')],
  'حجم خط مثبت': <RegExp>[RegExp(r'fontSize:\s*(?:\d|\?)')],
  'منحنى حركة مثبت': <RegExp>[RegExp(r'(?<![A-Za-z])Curves\.')],
  'شفافية خام': <RegExp>[
    RegExp(r'withOpacity\(\s*' + _num),
    RegExp(r'withValues\(\s*alpha:\s*' + _num),
  ],
  'ضباب حي': <RegExp>[RegExp(r'BackdropFilter\(')],
  'أنيميشن متكرر': <RegExp>[RegExp(r'\.repeat\(')],
  'مسافة مثبتة': <RegExp>[
    RegExp(
      r'EdgeInsets(?:Directional)?\.(?:all|symmetric|only|fromLTRB|fromSTEB)\('
      r'[^)]*?[:(,]\s*' + _num,
    ),
    RegExp(r'SizedBox\((?:height|width):\s*' + _num),
    RegExp(r'SizedBox\.square\([^)]*?[:(,]\s*' + _num),
  ],
  'استدارة مثبتة': <RegExp>[
    RegExp(r'(?:Border)?Radius\.circular\(\s*' + _num),
    RegExp(
      r'BorderRadiusDirectional\.(?:only|all)\([^)]*?[:(,]\s*' + _num,
    ),
  ],
  'ظل مثبت': <RegExp>[
    RegExp(r'(?:blurRadius|spreadRadius):\s*' + _num),
  ],
  'إزاحة مثبتة': <RegExp>[
    RegExp(
      r'(?<![A-Za-z])Offset\(\s*-?' + _num + r'\s*,\s*-?' + _num + r'\s*\)',
    ),
    RegExp(r'Offset\(\s*0\s*,\s*-?' + _num + r'\s*\)'),
    RegExp(r'Offset\(\s*-?' + _num + r'\s*,\s*0\s*\)'),
  ],
  'ارتفاع ظل مثبت': <RegExp>[RegExp(r'elevation:\s*' + _num)],
  'لون RGBO مثبت': <RegExp>[RegExp(r'Color\.fromRGBO')],
  'شفافية withAlpha مثبتة': <RegExp>[RegExp(r'withAlpha\(\s*' + _num)],
  'شفافية Opacity مثبتة': <RegExp>[RegExp(r'Opacity\(opacity:\s*' + _num)],
};

/// قواعد بتتطبق على مجلدات الواجهة بس.
///
/// `Duration(seconds: 5)` في طبقة البيانات مهلة شبكة أو كاش، مش حركة — والقاعدة
/// العامة كانت بتحمّر الفحص على حاجات مش عيوب تصميم. الحركة مكانها الواجهة.
const List<String> _uiDirs = <String>['lib/features/', 'lib/widgets/'];

final Map<String, List<RegExp>> _uiRules = <String, List<RegExp>>{
  'مدة حركة مثبتة': <RegExp>[
    RegExp(
      r'Duration\((?:milliseconds|seconds|microseconds|minutes|hours):\s*\d',
    ),
  ],
};

/// ملفات مولّدة (`*.g.dart` / `*.freezed.dart`) مش كود مكتوب بإيد، ومفيش مكان
/// فيها لتوكنز — استثناؤها مش تنازل، ده تعريف لنطاق الفحص.
bool _isGenerated(String path) =>
    path.endsWith('.g.dart') || path.endsWith('.freezed.dart');

/// قواعد بترصد أرقام لسه موجودة في شاشات قديمة. مش مسموح تزيد؛ مسموح
/// تنقص لما حد ينضّف (ratchet). أي ملف جديد لازم يبدأ من صفر.
final Map<String, RegExp> _ratchetRules = <String, RegExp>{
  'مقاس أيقونة مثبت': RegExp(r'(?<![A-Za-z])size:\s*' + _num),
  'سُمك خط مثبت': RegExp(r'strokeWidth:\s*' + _num),
  'قيد مقاس مثبت': RegExp(r'(?:min|max)(?:Width|Height):\s*' + _num),
  'مسافة SizedBox مثبتة': RegExp(r'SizedBox\([^)]*?(?:height|width):\s*' + _num),
  'مقاس Container مثبت': RegExp(r'Container\([^)]*?(?:width|height):\s*' + _num),
  'مسافة Wrap مثبتة': RegExp(r'Wrap\([^)]*?(?:spacing|runSpacing):\s*' + _num),
  'إزاحة بصفر مثبتة': RegExp(
    r'Offset\(\s*(?:0\s*,\s*-?' + _num + r'|-?' + _num + r'\s*,\s*0)\s*\)',
  ),
};

/// اسم المفتاح في [_ratchetBaseline] لكل قاعدة.
const Map<String, String> _ratchetKeys = <String, String>{
  'مقاس أيقونة مثبت': 'size',
  'سُمك خط مثبت': 'strokeWidth',
  'قيد مقاس مثبت': 'constraints',
  'مسافة SizedBox مثبتة': 'sizedBox',
  'مقاس Container مثبت': 'container',
  'مسافة Wrap مثبتة': 'wrapSpacing',
  'إزاحة بصفر مثبتة': 'offset',
};

/// سقف ماركرات الاستثناء (`design-lint: ok` + `design-polish: ok`) في `lib`.
///
/// الرقم مقصود إنه يفضل ثابت: الماركر مش طريقة لتمرير قيمة ليها توكن.
/// النقص مسموح (بيتحدّث لما حد ينضّف)، والزيادة لازم تتحل هنا الأول.
// ٣٨٧: +١ في ٢ يناير — `supabase_chat_repository.dart` (شبكة أمان seq بعد
// أول رسم): `Timer(Duration(milliseconds: 300))` لتأجيل عمل، مش حركة ولا
// قيمة تصميم، فمالهاش توكن.
// ٣٩٠: +٢ في ٢ يناير — إصلاحات الإشعارات (قناة الصوت + تأخير البث)،
// و+١ قبلهما لنافذة تجاهل إعادة المزامنة في `supabase_chat_repository.dart`.
// ٣٩٢ = ٣٩٠ + ٢. الزيادة دي مش حركة ولا قيمة بصرية مكتوبة باليد:
//   • `Timeouts.bootSnapshot` (١٢ ثانية) — مهلة شبكة اتنقلت من جوه الشاشة
//     لملف المهل، والماركر كان موجود عليها هناك.
//   • `MediaUrlCache` (٢): عمر لينك القراءة (٩٠٠ ثانية) وهامش الصلاحية
//     (٦٠ ثانية) — أرقام صلاحية لينك، مفيش توكن ليها في `design_tokens`.
// الثلاثة اتضافوا في دفعة ٣٧٥/٣٧٦. أول ما يبقى فيه توكن للمهل/الصلاحيات،
// السقف ده ينزل تاني.
const int _markerBudget = 392;

const List<String> _exemptions = <String>[
  'Colors.transparent', // مش لون، ده «من غير خلفية»
];

///
/// الماركر التاني `design-polish: ok (سبب)` هو ماركر
/// `test/design_polish_test.dart`، وبيطلب سبب مكتوب على نفس السطر زي
/// الأول بالظبط. قبلناه هنا عشان ملفات `lib/fx` ما تحتاجش ماركرين على
/// سطر واحد — الشرط واحد: سبب حقيقي مكتوب، مش كلمة «مقصود».
final RegExp _reason =
    RegExp(r'//\s*design-(?:lint|polish):\s*ok\s+\S');

/// الاستثناء بيتقبل على أي سطر من السطر اللي المطابقة بتبدأ فيه لحد السطر
/// اللي بتخلص فيه — لأن الودجت المتعدد الأسطر تعليقه بيتكتب على أي سطر منه.
/// السطر اللي فوق المطابقة مش من ضمنهم.
bool _exempted(List<String> lines, String code, RegExpMatch match) {
  final first = '\n'.allMatches(code.substring(0, match.start)).length;
  final last = '\n'.allMatches(code.substring(0, match.end)).length;
  // +1: الودجت المتعدد الأسطر تعليقه بيتكتب على سطر قوس القفل، واللي
  // ساعات بيبقى بعد آخر مطابقة (زي `), // design-lint: ok`).
  for (var i = first; i <= last + 1 && i < lines.length; i++) {
    if (_reason.hasMatch(lines[i])) return true;
  }
  return false;
}

/// كل مخالفات القواعد الصارمة في ملف واحد. مكشوفة عشان الاختبارات تقدر
/// تجرّب القواعد على ويدجت مكتوب غلط من غير ما تلمس الريبو.
List<String> lintViolations(String path, String raw) {
  final lines = raw.split('\n');
  final code = _withoutComments(raw);
  final offenders = <String>[];

  final rules = <String, List<RegExp>>{
    ..._rules,
    if (_uiDirs.any(path.startsWith)) ..._uiRules,
  };

  for (final rule in rules.entries) {
    for (final pattern in rule.value) {
      for (final match in pattern.allMatches(code)) {
        final tail = code.substring(match.end);
        if (_exemptions.any((e) => tail.startsWith(e.split('.').last))) {
          continue;
        }
        final lineNo =
            '\n'.allMatches(code.substring(0, match.start)).length + 1;
        if (_exempted(lines, code, match)) continue;
        offenders.add(
          '$path:$lineNo — ${rule.key}: '
          '${match.group(0)!.replaceAll('\n', ' ')}',
        );
      }
    }
  }
  return offenders;
}

/// عدد كل قاعدة ratchet في ملف واحد (بعد استثناء السطور المعلّمة).
Map<String, int> ratchetCounts(String path, String raw) {
  final lines = raw.split('\n');
  final code = _withoutComments(raw);
  final counts = <String, int>{};

  for (final rule in _ratchetRules.entries) {
    var count = 0;
    for (final match in rule.value.allMatches(code)) {
      if (_exempted(lines, code, match)) continue;
      count++;
    }
    if (count > 0) counts[_ratchetKeys[rule.key]!] = count;
  }
  return counts;
}

/// عدد المخالفات الموجود وقت ما القاعدة اتضافت — لكل ملف ولكل قاعدة.
/// الرقم ده بيمنع الزيادة، وبيسمح بالنقص.
const Map<String, Map<String, int>> _ratchetBaseline = <String, Map<String, int>>{
  'lib/app.dart': <String, int>{'size': 2, 'sizedBox': 1, 'strokeWidth': 1},
  'lib/data/avatar_service.dart': <String, int>{'constraints': 4},
  'lib/features/auth/forgot_password_sheet.dart': <String, int>{'strokeWidth': 2},
  'lib/features/auth/invite_code_dialog.dart': <String, int>{'strokeWidth': 1},
  'lib/features/auth/new_password_screen.dart': <String, int>{'size': 1, 'strokeWidth': 1},
  'lib/features/auth/profile_setup_screen.dart': <String, int>{'strokeWidth': 1},
  'lib/features/auth/sign_in_screen.dart': <String, int>{'size': 2, 'sizedBox': 1, 'strokeWidth': 2},
  'lib/features/calls/call_diagnostics_screen.dart': <String, int>{'wrapSpacing': 1},
  'lib/features/calls/call_history_screen.dart': <String, int>{'sizedBox': 1, 'strokeWidth': 1},
  'lib/features/calls/call_screen.dart': <String, int>{'size': 5},
  'lib/features/chat/cached_media_image.dart': <String, int>{'sizedBox': 1, 'strokeWidth': 1},
  'lib/features/chat/chat_composer_bar.dart': <String, int>{'container': 2, 'sizedBox': 3},
  'lib/features/chat/chat_screen.dart': <String, int>{'constraints': 3, 'container': 1, 'size': 17, 'sizedBox': 4, 'strokeWidth': 4},
  'lib/features/chat/chat_text_bubble.dart': <String, int>{'wrapSpacing': 1},
  'lib/features/chat/chat_wallpaper_sheet.dart': <String, int>{'container': 2, 'size': 3, 'sizedBox': 1},
  'lib/features/chat/forward_picker.dart': <String, int>{'size': 3},
  'lib/features/chat/link_preview_card.dart': <String, int>{'constraints': 1, 'sizedBox': 1},
  'lib/features/chat/media_preview_screen.dart': <String, int>{'constraints': 2, 'container': 1, 'size': 2},
  'lib/features/chat/media_send_sheet.dart': <String, int>{'constraints': 1},
  'lib/features/chat/media_viewer.dart': <String, int>{'size': 1},
  'lib/features/chat/search_messages_sheet.dart': <String, int>{'constraints': 1},
  'lib/features/chat/sticker_import_sheet.dart': <String, int>{'constraints': 1},
  'lib/features/chat/sticker_picker_sheet.dart': <String, int>{'size': 1},
  'lib/features/chat/video_bubble.dart': <String, int>{'constraints': 4, 'container': 3, 'size': 6, 'sizedBox': 4, 'strokeWidth': 3},
  'lib/features/chat/voice_waveform.dart': <String, int>{'container': 1, 'sizedBox': 1, 'strokeWidth': 1},
  'lib/features/chats/chat_list_screen.dart': <String, int>{'constraints': 1, 'container': 2, 'size': 5},
  'lib/features/common/user_avatar.dart': <String, int>{'container': 2},
  'lib/features/lock/lock_screen.dart': <String, int>{'size': 3, 'sizedBox': 3, 'strokeWidth': 1},
  'lib/features/permissions/permissions_screen.dart': <String, int>{'size': 2},
  'lib/features/profile/avatar_crop_screen.dart': <String, int>{'strokeWidth': 1},
  'lib/features/profile/change_username_dialog.dart': <String, int>{'sizedBox': 2, 'strokeWidth': 2},
  'lib/features/profile/delete_account_screen.dart': <String, int>{'size': 1, 'strokeWidth': 1},
  'lib/features/profile/profile_screen.dart': <String, int>{'size': 11, 'strokeWidth': 1},
  'lib/features/report/report_screen.dart': <String, int>{'strokeWidth': 1},
  'lib/features/settings/account_settings_screen.dart': <String, int>{'sizedBox': 2},
  'lib/features/settings/chats_settings_screen.dart': <String, int>{'size': 2},
  'lib/features/settings/help_screen.dart': <String, int>{'size': 1},
  'lib/features/settings/settings_screen.dart': <String, int>{'size': 1},
  'lib/features/settings/settings_widgets.dart': <String, int>{'container': 1, 'size': 6},
  'lib/features/status/status_composer_screen.dart': <String, int>{'constraints': 2, 'container': 5, 'size': 5, 'sizedBox': 6, 'strokeWidth': 1},
  'lib/features/status/status_delete_dialog.dart': <String, int>{'constraints': 1, 'container': 1, 'size': 1, 'sizedBox': 2},
  'lib/features/status/status_image.dart': <String, int>{'container': 1, 'size': 1, 'sizedBox': 7, 'strokeWidth': 7},
  'lib/features/status/status_report_sheet.dart': <String, int>{'container': 1, 'sizedBox': 3, 'strokeWidth': 1},
  'lib/features/status/status_tray.dart': <String, int>{'container': 4, 'size': 4, 'sizedBox': 1},
  'lib/features/status/status_viewer_screen.dart': <String, int>{'constraints': 2, 'size': 4, 'strokeWidth': 1},
  'lib/features/status/status_viewers_sheet.dart': <String, int>{'container': 4, 'size': 2, 'sizedBox': 2},
  'lib/features/update/update_banner.dart': <String, int>{'size': 2},
  'lib/features/update/update_sheet.dart': <String, int>{'strokeWidth': 1},
  'lib/main.dart': <String, int>{'size': 1},
  'lib/widgets/app_empty_state.dart': <String, int>{'constraints': 1, 'size': 1},
  'lib/widgets/chat_list_skeleton.dart': <String, int>{'container': 1},
  'lib/widgets/design/stagger_in.dart': <String, int>{'offset': 1},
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

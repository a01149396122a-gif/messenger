import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// حارس: مفيش قيمة بصرية مكتوبة في الشاشات.
///
/// كل لون/خط/مدة حركة/منحنى لازم ييجي من `lib/design/app_design.dart` أو من
/// التوكنز اللي بيقراها الثيم. الاستثناء الوحيد: سطر معلّم بـ
/// `// design-lint: ok` وسبب مكتوب (زي timeout شبكة مش حركة).
void main() {
  const allowedDirs = <String>[
    'lib/design/', // الإعداد نفسه
    'lib/theme/', // تعريفات التوكنز والثيم
    'lib/features/status/status_tokens.dart', // ملف توكنز الحالات (بيتولّد من AppColors)
  ];


  final rules = <String, List<RegExp>>{
    'لون مثبت': <RegExp>[RegExp(r'Color\(0x')],
    'لون من Material': <RegExp>[RegExp(r'(?<![A-Za-z])Colors\.')],
    // حجم خط رقمه مكتوب في الشاشة؛ لو جاي من توكن (context.typography.x.fontSize)
    // فده مسموح لأنه مش قيمة مثبتة.
    'حجم خط مثبت': <RegExp>[RegExp(r'fontSize:\s*(?:\d|\?)')],
    'منحنى حركة مثبت': <RegExp>[RegExp(r'(?<![A-Za-z])Curves\.')],
    'مدة حركة مثبتة': <RegExp>[
      RegExp(r'Duration\(milliseconds:\s*\d'),
      RegExp(r'Duration\(seconds:\s*\d'),
    ],
  };

  const exemptions = <String>[
    'Colors.transparent', // مش لون، ده «من غير خلفية»
    '// design-lint: ok',
  ];

  test('مفيش قيم بصرية مثبتة بره ملفات الإعداد', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (allowedDirs.any(entity.path.startsWith)) continue;

      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final trimmed = line.trimLeft();
        if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
        if (exemptions.any(line.contains)) continue;
        // استثناء السطر اللي فوقه معلّم.
        if (i > 0 && lines[i - 1].contains('// design-lint: ok')) continue;

        for (final rule in rules.entries) {
          for (final pattern in rule.value) {
            final match = pattern.firstMatch(line);
            if (match != null) {
              offenders.add(
                '${entity.path}:${i + 1} — ${rule.key}: ${match.group(0)}',
              );
            }
          }
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'قيم بصرية مكتوبة في الشاشات (انقلها للإعداد أو علّم السطر):\n'
          '${offenders.join('\n')}',
    );
  });
}

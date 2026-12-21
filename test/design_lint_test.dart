import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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
}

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

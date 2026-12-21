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
const Set<String> _notMigratedYet = <String>{};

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

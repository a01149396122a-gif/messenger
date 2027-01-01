import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/presence_status.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/theme/status_tokens.dart';

/// حارس الأرقام في الواجهة العربية.
///
/// التطبيق كله عربي، فالأرقام اللي بتتعرض للمستخدم عربية-هندية (٠١٢٣٤٥٦٧٨٩)
/// من مكان واحد: `lib/design/numerals.dart`. الأرقام اللاتينية مسموحة بس في
/// الحاجات التقنية (رقم تليفون، كود تحقق، إصدار، امتداد ملف، دقة فيديو).
///
/// الاختبار ده بيمسك تلات طرق للرجوع:
/// 1. دالة تحويل أرقام تانية (كان فيه `_toArabicDigits` و`arabicDigits`).
/// 2. تنسيق وقت/تاريخ مكتوب بالإيد بره `Ar` (`padLeft(2, '0')`).
/// 3. نص عربي فيه رقم لاتيني أو علامة `%` بدل `٪`.
///
/// الاستثناء الوحيد: سطر معلّم بـ `// numerals-lint: ok` **والسبب مكتوب على
/// نفس السطر** (زي `// numerals-lint: ok (امتدادات ملفات)`).
void main() {
  const numeralsFile = 'lib/design/numerals.dart';

  List<File> dartFiles() => Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList();

  bool exempt(String line) =>
      line.contains('numerals-lint: ok') &&
      RegExp(r'numerals-lint: ok\s*\(.+\)').hasMatch(line);

  group('Ar', () {
    test('بيحوّل اللاتيني لعربي-هندي ويسيب باقي النص زي ما هو', () {
      expect(Ar.digits('0123456789'), '٠١٢٣٤٥٦٧٨٩');
      expect(Ar.digits('10:26'), '١٠:٢٦');
      expect(Ar.digits('12/5/2026'), '١٢/٥/٢٠٢٦');
      expect(Ar.digits('مفيش أرقام'), 'مفيش أرقام');
      expect(Ar.digits('٤٥'), '٤٥');
    });

    test('number بياخد int أو double', () {
      expect(Ar.number(12), '١٢');
      expect(Ar.number(1.5), '١.٥');
    });

    test('clock بيطلع ساعة:دقيقة بصفر بادئ', () {
      expect(Ar.clock(DateTime(2026, 12, 21, 4, 5)), '٠٤:٠٥');
      expect(Ar.clock(DateTime(2026, 12, 21, 14, 32)), '١٤:٣٢');
    });

    test('dayMonth وdate', () {
      expect(Ar.dayMonth(DateTime(2026, 1, 2)), '٢/١');
      expect(Ar.date(DateTime(2026, 1, 2)), '٢/١/٢٠٢٦');
    });

    test('duration بيطلع دقايق:ثواني وبيزيد ساعات لو لزم', () {
      expect(Ar.duration(const Duration(seconds: 65)), '٠١:٠٥');
      expect(
        Ar.duration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '٠١:٠٢:٠٣',
      );
    });
  });

  group('مفيش أرقام لاتينية في نص بيتعرض', () {
    // كل الدوال دي بتوصل نص جاهز للشاشة. لو أي واحدة رجّعت رقم لاتيني،
    // المستخدم بيشوف «14:32» في واجهة عربية.
    final samples = <String, String>{
      'Ar.digits': Ar.digits('0123456789'),
      'Ar.number': Ar.number(42),
      'Ar.clock': Ar.clock(DateTime(2026, 12, 21, 9, 4)),
      'Ar.dayMonth': Ar.dayMonth(DateTime(2026, 12, 21)),
      'Ar.date': Ar.date(DateTime(2026, 12, 21)),
      'Ar.duration': Ar.duration(const Duration(minutes: 3, seconds: 9)),
      'statusClockLabel': statusClockLabel(DateTime(2026, 12, 21, 21, 42)),
      'statusTimeLabel': statusTimeLabel(
        createdAt: DateTime(2026, 12, 21, 10),
        expiresAt: DateTime(2026, 12, 21, 23),
        now: DateTime(2026, 12, 21, 12, 30),
      ),
      'statusViewersLabel(3)': statusViewersLabel(3),
      'statusViewersLabel(12)': statusViewersLabel(12),
      'statusAgeLabel': statusAgeLabel(
        DateTime(2026, 12, 21, 8),
        DateTime(2026, 12, 21, 14),
      ),
      'presenceStatusOf': presenceStatusOf(
        DateTime(2026, 12, 21, 12),
        now: DateTime(2026, 12, 21, 12, 40),
      ).label,
      'presenceStatusOf (أيام)': presenceStatusOf(
        DateTime(2026, 12, 1, 12),
        now: DateTime(2026, 12, 21, 12, 40),
      ).label,
      'AppSettings.formatBytes': AppSettings.formatBytes(1536 * 1024),
      'AppLockService.graceLabel': AppLockService.graceLabel(
        const Duration(minutes: 15),
      ),
      'formatCallDuration': formatCallDuration(
        const Duration(minutes: 2, seconds: 7),
      ),
    };

    for (final MapEntry<String, String> entry in samples.entries) {
      test('${entry.key} مفيش فيه 0-9', () {
        expect(
          RegExp(r'[0-9]').hasMatch(entry.value),
          isFalse,
          reason: '«${entry.key}» رجّع «${entry.value}» — لازم يمر على Ar',
        );
      });
    }
  });

  group('الكود نفسه', () {
    test('مفيش دالة تحويل أرقام تانية غير Ar', () {
      final offenders = <String>[];
      for (final File file in dartFiles()) {
        final String text = file.readAsStringSync();
        for (final RegExp re in <RegExp>[
          RegExp(r'\bString\s+arabicDigits\s*\('),
          RegExp(r'\bString\s+_toArabicDigits\s*\('),
          RegExp(r'\barabicDigits\s*\('),
          RegExp(r'\b_toArabicDigits\s*\('),
        ]) {
          if (re.hasMatch(text)) offenders.add(file.path);
        }
      }
      expect(offenders.toSet(), isEmpty,
          reason: 'في دالة تحويل أرقام بره lib/design/numerals.dart — '
              'الأرقام كلها تمر على Ar.digits');
    });

    test('مفيش وقت/تاريخ بيتكتب بالإيد بره Ar', () {
      // الفورمات اليدوي هو اللي طلّع «14:32» في قايمة المحادثات: أي سطر
      // بيحط `.hour` أو `.minute` أو `.day` جوه نص من غير `Ar`.
      final offenders = <String>[];
      final dateParts = RegExp(r'\.(hour|minute|day|month|year)\b');
      for (final File file in dartFiles()) {
        if (file.path.endsWith(numeralsFile)) continue;
        final List<String> lines = file.readAsLinesSync();
        for (int i = 0; i < lines.length; i++) {
          final String line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (exempt(line)) continue;
          if (line.contains('DateFormat(')) {
            offenders.add('${file.path}:${i + 1} (DateFormat)');
            continue;
          }
          if (!line.contains(r'$')) continue;
          if (line.contains('Ar.')) continue;
          if (dateParts.hasMatch(line)) {
            offenders.add('${file.path}:${i + 1}');
          }
        }
      }
      expect(offenders, isEmpty,
          reason: 'استخدم Ar.clock / Ar.dayMonth / Ar.date بدل التنسيق اليدوي');
    });

    test('مفيش نص عربي فيه رقم لاتيني أو % بدل ٪', () {
      final offenders = <String>[];
      for (final File file in dartFiles()) {
        final List<String> lines = file.readAsLinesSync();
        for (int i = 0; i < lines.length; i++) {
          final String line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (exempt(line)) continue;
          for (final RegExpMatch m
              in RegExp(r"'([^'\\\n]*)'").allMatches(line)) {
            final String raw = m.group(1)!;
            // الـinterpolation بيتشال: `${Ar.number(x)}` مش رقم مكتوب في النص.
            final String literal =
                raw.replaceAll(RegExp(r'\$\{[^}]*\}'), '').split(r'${').first;
            final bool hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(literal);
            if (!hasArabic) continue;
            final bool hasLatinDigit = RegExp(r'[0-9]').hasMatch(literal);
            final bool hasAsciiPercent = literal.contains('%');
            if (hasLatinDigit || hasAsciiPercent) {
              offenders.add('${file.path}:${i + 1} «$raw»');
            }
          }
        }
      }
      expect(offenders, isEmpty,
          reason: 'رقم لاتيني أو % في نص عربي. حوّله بـAr.digits أو '
              'استخدم ٪، أو علّم السطر بـ// numerals-lint: ok (السبب)');
    });
  });
}

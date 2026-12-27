// حارس الانحدار: بيشغّل كل تدقيقات `test/audit/` ملف ملف، كل ملف في عملية
// `flutter test` لوحده، وبيطبع سطر لكل ملف + إجمالي في الآخر.
//
// الأمر:
//   flutter test test/audit/regression_all_test.dart
//
// ليه عملية لكل ملف؟ لأن التدقيقات بتفتح singletons (‏ChatListsPrefs،
// ChatFavouritesStore، مخزن SharedPreferences المزيّف، كاش الصور، مخزن
// الميديا). لو اتشغّلوا كلهم جوه عملية واحدة، حالة ملف بتتسرّب للي بعده
// وتطلع أحمر كاذب — ده اتقاس فعلًا: «عارض الوسائط: التنقل بين عنصرين» و
// «شرائح الفلتر» بيفشلوا مجمّعين وبيعدّوا لوحدهم.
//
// التكلفة: كل ملف بيعيد البناء، فالجلسة كلها بتاخد دقايق. ده حارس مش
// بيتشغّل مع كل كوميت، فالدقايق مقبولة مقابل إن الأحمر يبقى حقيقي.
//
// تشغيل ملف واحد أو مجموعة (للتشخيص):
//   flutter test test/audit/regression_all_test.dart --plain-name 'media'
// ignore_for_file: implementation_imports

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ملفات التدقيق: بتتقرا من المجلد وقت التشغيل، فالملف الجديد بيدخل الحارس
/// لوحده من غير ما حد يفتكر يضيفه. الملف ده نفسه مستثنى (بينادي نفسه).
List<String> _auditFiles() {
  final Directory dir = Directory('test/audit');
  final List<String> files = <String>[
    for (final FileSystemEntity entity in dir.listSync())
      if (entity is File &&
          entity.path.endsWith('_test.dart') &&
          !entity.path.endsWith('regression_all_test.dart'))
        entity.path,
  ]..sort();
  return files;
}

/// نتيجة ملف واحد.
class FileResult {
  FileResult(this.file);

  final String file;
  int passed = 0;
  final List<String> failed = <String>[];

  /// سبب فشل كل تست: الاسم لوحده مش بيقول حاجة، واللوج كان بيطلّع قايمة
  /// أسماء من غير سبب فمحدش يقدر يشخّص من الـCI.
  final Map<String, String> reasons = <String, String>{};
  bool loadFailed = false;
  int milliseconds = 0;

  int get ran => passed + failed.length;
  bool get ok => failed.isEmpty && !loadFailed;

  /// أول سطر من سبب الفشل، مقطوع، ومكتوب جنب اسم التست.
  String _reasonFor(String name) {
    final String? reason = reasons[name];
    if (reason == null) return '';
    final List<String> lines = reason
        .split('\n')
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .take(3)
        .toList();
    if (lines.isEmpty) return '';
    final String joined = lines.join(' | ');
    final String cut =
        joined.length > 300 ? '${joined.substring(0, 300)}…' : joined;
    return ' ← $cut';
  }

  String get line {
    final String short = file.replaceFirst('test/audit/', '');
    final String tail = ok
        ? ''
        : failed.isEmpty
            ? ' — الملف مااتحمّلش'
            : ' — الفاشلين: ${failed.map((String f) => '«$f»${_reasonFor(f)}').join(', ')}';
    final String secs = '${(milliseconds / 1000).toStringAsFixed(0)}s';
    return '▸ $short: $ran تست — ${ok ? 'أخضر' : 'أحمر'} ($secs)$tail';
  }
}

/// مسار أداة flutter: من FLUTTER_ROOT اللي بيحطه المشغّل، وإلا من الـPATH.
String _flutterExe() {
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) return '$root/bin/flutter';
  return 'flutter';
}

/// بيشغّل ملف تدقيق واحد في عملية لوحده.
///
/// الكومبايلر بيرمي أحيانًا ("exited unexpectedly") لو أكتر من عملية بتبني
/// في نفس الوقت — إحنا بنشغّل بالتسلسل، ولو حصل برضه بنعيد مرة واحدة.
/// الفشل الحقيقي بيفضل فاشل.
Future<FileResult> _runFile(String file) async {
  FileResult? last;
  for (int attempt = 0; attempt < 2; attempt++) {
    final FileResult result = FileResult(file);
    final Stopwatch watch = Stopwatch()..start();
    final Process process = await Process.start(
      _flutterExe(),
      <String>['test', file, '--reporter=json', '--no-pub'],
      workingDirectory: Directory.current.path,
    );
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    process.stdout.transform(utf8.decoder).listen(out.write);
    process.stderr.transform(utf8.decoder).listen(err.write);
    await process.exitCode;
    watch.stop();
    result.milliseconds = watch.elapsedMilliseconds;

    final Map<int, String> names = <int, String>{};
    for (final String raw in const LineSplitter().convert(out.toString())) {
      if (!raw.startsWith('{')) continue;
      Map<String, dynamic> event;
      try {
        event = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      if (event['type'] == 'testStart') {
        final Map<String, dynamic> t = event['test'] as Map<String, dynamic>;
        names[t['id'] as int] = t['name'] as String;
      } else if (event['type'] == 'error') {
        // السبب بييجي في حدث `error` منفصل، مش جوه `testDone`. من غيره
        // الحارس بيطلّع أسماء من غير سبب ومحدش يقدر يشخّص من الـCI.
        final String? name = names[event['testID']];
        final String? error = event['error'] as String?;
        if (name != null && error != null && error.trim().isNotEmpty) {
          result.reasons[name] = error;
        }
      } else if (event['type'] == 'testDone' && event['hidden'] != true) {
        final String name = names[event['testID']] ?? '؟';
        if (event['result'] == 'success') {
          result.passed++;
        } else if (name.startsWith('loading ')) {
          result.loadFailed = true;
        } else {
          result.failed.add(name);
        }
      }
    }

    final bool crashed =
        err.toString().contains('compiler exited unexpectedly') ||
            result.loadFailed;
    if (!crashed) return result;
    last = result;
  }
  return last!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<FileResult> results = <FileResult>[];

  tearDownAll(() {
    final int total = results.fold<int>(0, (int a, FileResult r) => a + r.ran);
    final List<FileResult> red = results.where((FileResult r) => !r.ok).toList();
    final int ms = results.fold<int>(0, (int a, FileResult r) => a + r.milliseconds);
    final StringBuffer out = StringBuffer()
      ..writeln('')
      ..writeln('════ حارس الانحدار — ${results.length} ملف ════');
    for (final FileResult r in results) {
      out.writeln(r.line);
    }
    out
      ..writeln('────────────────────────────')
      ..writeln('الإجمالي: $total تست في ${results.length} ملف — '
          '${red.isEmpty ? 'كله أخضر' : '${red.length} ملف أحمر'} '
          '(${(ms / 1000).toStringAsFixed(0)} ثانية)');
    // ignore: avoid_print
    print(out.toString());
  });

  for (final String file in _auditFiles()) {
    final String short = file.replaceFirst('test/audit/', '').replaceAll('.dart', '');
    test(
      'regression: $short',
      () async {
        final FileResult result = await _runFile(file);
        results.add(result);
        // ignore: avoid_print
        print(result.line);
        expect(result.loadFailed, isFalse,
            reason: 'الملف $short مااتحمّلش (مشكلة بناء أو كومبايلر)');
        expect(
            result.failed, isEmpty,
            reason: 'الملف $short فيه تستات فاشلة:\n'
                '${result.failed.map((String f) => '• «$f»${result._reasonFor(f)}').join('\n')}');
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }
}

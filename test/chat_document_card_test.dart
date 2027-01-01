// اختبارات بطاقة المستند: تنضيف الاسم، الصيغة، عدد الصفحات، والشكل.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/features/chat/chat_document_card.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  group('اسم الملف', () {
    test('UTF-8 مقروء غلط كـLatin-1 بيرجع عربي', () {
      // «قضايا.pdf» بايتاتها UTF-8 لما تتقرا Latin-1.
      expect(cleanFileName('Ù‚Ø¶Ø§ÙŠØ§.pdf'), 'قضايا.pdf');
    });

    test('حروف الاستبدال U+FFFD بتتشال', () {
      expect(cleanFileName('تقرير\uFFFD.pdf'), 'تقرير.pdf');
    });

    test('الاسم اللاتيني السليم ما بيتغيّرش', () {
      expect(cleanFileName('café.pdf'), 'café.pdf');
      expect(cleanFileName('report-final.pdf'), 'report-final.pdf');
    });

    test('اسم فاضي بيرجع بديل', () {
      expect(cleanFileName('   '), 'ملف');
      expect(cleanFileName('\uFFFD\uFFFD'), 'ملف');
    });
  });

  group('صيغة الملف', () {
    test('من الامتداد', () {
      expect(fileFormatLabel('a.pdf', null), 'PDF');
      expect(fileFormatLabel('تقرير.Docx', null), 'DOCX');
    });

    test('من الـmime لو مفيش امتداد', () {
      expect(fileFormatLabel('ملف', 'application/pdf'), 'PDF');
    });

    test('مفيش حاجة: FILE', () {
      expect(fileFormatLabel('ملف', null), 'FILE');
    });
  });

  group('عدد صفحات PDF', () {
    // القراءة بقت غير متزامنة وبتعدّي على MediaCache (المسار اللي في
    // الفقاعة مسار تخزين مش ملف على الجهاز)، فبنقول للكاش إن الملف الفلاني
    // موجود على القرص في المسار ده.
    void cacheFile(File f) {
      MediaCache.debugResolver = (String p, String? _) async => p == f.path ? f : null;
      addTearDown(() => MediaCache.debugResolver = null);
    }

    test('بيتقرا من /Count', () async {
      final File f = File('${Directory.systemTemp.path}/pages_fixture.pdf');
      f.writeAsStringSync('%PDF-1.4\n<< /Type /Pages /Count 36 >>\n%%EOF\n');
      cacheFile(f);
      expect(await documentPageCountAsync(f.path), 36);
    });

    test('ملف مش موجود: مفيش رقم', () async {
      expect(await documentPageCountAsync('/tmp/does-not-exist-xyz.pdf'), isNull);
      expect(await documentPageCountAsync(null), isNull);
    });

    test('ملف مش PDF: مفيش رقم', () async {
      final File f = File('${Directory.systemTemp.path}/notpdf_fixture.txt');
      f.writeAsStringSync('مرحبا');
      cacheFile(f);
      expect(await documentPageCountAsync(f.path), isNull);
    });
  });

  testWidgets('البطاقة بتعرض الاسم وسطر البيانات والميتا', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: ChatDocumentCard(
                name: 'Ù‚Ø¶Ø§ÙŠØ§.pdf',
                mime: 'application/pdf',
                sizeLabel: '٢٠٨ م.ب',
                mine: true,
                pageCount: 36,
                onTap: () {},
                meta: const Text('١٢:٠٥ م'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('قضايا.pdf'), findsOneWidget);
    expect(find.text('٣٦ صفحة • ٢٠٨ م.ب • PDF'), findsOneWidget);
    expect(find.text('١٢:٠٥ م'), findsOneWidget);
  });
}

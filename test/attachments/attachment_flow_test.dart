import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/attachments/attachment_limits.dart';
import 'package:messenger/core/attachments/attachment_size_formatter.dart';
import 'package:messenger/core/theme/attachment_colors.dart';
import 'package:messenger/features/chat/attachments/attachment_controller.dart';
import 'package:messenger/features/chat/attachments/widgets/attachment_error_dialog.dart';

Widget _host(Widget child, {double textScale = 1.0}) => MaterialApp(
      theme: ThemeData(
        brightness: Brightness.light,
        extensions: <ThemeExtension<dynamic>>[AttachmentColors.light],
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            textScaler: TextScaler.linear(textScale),
          ),
          child: child,
        ),
      ),
    );

void main() {
  group('آلة الحالات', () {
    test('الفحص: النوع قبل الحجم', () {
      // ملف .exe كبير: بيترفض كنوع مش مدعوم، مش «كبير».
      expect(
        AttachmentController.check(name: 'setup.exe', bytes: 80 * 1024 * 1024),
        AttachmentCheck.unsupported,
      );
      expect(
        AttachmentController.check(name: 'movie.mp4', bytes: 80 * 1024 * 1024),
        AttachmentCheck.oversize,
      );
      expect(
        AttachmentController.check(
          name: 'video.mp4',
          bytes: AttachmentLimits.maxBytes,
        ),
        AttachmentCheck.ok,
      );
    });

    test('idle → unsupported / oversize / picked', () {
      final c = AttachmentController();
      expect(c.state, AttachmentState.idle);

      expect(c.pick(name: 'x.exe', bytes: 10), AttachmentState.unsupported);
      expect(c.rejectedExtension, 'exe');

      expect(
        c.pick(name: 'x.mp4', bytes: AttachmentLimits.maxBytes + 1),
        AttachmentState.oversize,
      );
      expect(c.state, AttachmentState.oversize);

      expect(c.pick(name: 'x.pdf', bytes: 1024), AttachmentState.picked);
      c.reset();
      expect(c.state, AttachmentState.idle);
      expect(c.name, isNull);
    });

    test('picked → uploading → pausedOffline → failed', () {
      final c = AttachmentController();
      c.pick(name: 'x.pdf', bytes: 1000);
      c.startUpload();
      expect(c.state, AttachmentState.uploading);

      c.onProgress(400);
      expect(c.uploadedBytes, 400);
      expect(c.progress, closeTo(0.4, 0.001));

      c.onOffline();
      expect(c.state, AttachmentState.pausedOffline);

      c.startUpload();
      c.onAttemptFailed();
      expect(c.state, AttachmentState.pausedOffline);
      c.startUpload();
      c.onAttemptFailed();
      c.startUpload();
      c.onAttemptFailed();
      expect(c.state, AttachmentState.failed);
      expect(c.attempts, 3);

      c.startUpload();
      expect(c.state, AttachmentState.uploading);
      c.onDone();
      expect(c.state, AttachmentState.done);
    });

    test('التحذير بيبدأ من 10 ميجا', () {
      final c = AttachmentController();
      c.pick(name: 'x.pdf', bytes: AttachmentLimits.largeFileWarningBytes - 1);
      expect(c.isLarge, isFalse);
      c.pick(name: 'x.pdf', bytes: AttachmentLimits.largeFileWarningBytes);
      expect(c.isLarge, isTrue);
    });
  });

  group('ديالوج فوق الحد', () {
    testWidgets('النصوص والأزرار والشريحة بالحجم الفعلي', (tester) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showAttachmentErrorDialog(
                    context,
                    kind: AttachmentErrorKind.oversize,
                    fileName: 'مقابلة-الشغل.mp4',
                    fileSize: AttachmentSizeFormatter.format(68 * 1048576),
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      expect(find.text('الملف كبير زيادة عن الحد'), findsOneWidget);
      expect(find.byIcon(Icons.file_upload_off), findsOneWidget);
      expect(find.text('مقابلة-الشغل.mp4'), findsOneWidget);
      expect(
        find.text(
          'حجم الملف 68.0\u00A0ميجا والحد الأقصى هو 50 ميجا. '
          'اختار ملف أصغر عشان تقدر تبعته.',
        ),
        findsOneWidget,
      );
      expect(find.text('اختار ملف تاني'), findsOneWidget);
      expect(find.text('إلغاء'), findsOneWidget);
    });

    testWidgets('اختار ملف تاني بيرجع pickAnother', (tester) async {
      AttachmentErrorAction? result;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showAttachmentErrorDialog(
                      context,
                      kind: AttachmentErrorKind.oversize,
                      fileName: 'a.mp4',
                      fileSize: '68.0\u00A0ميجا',
                    );
                  },
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اختار ملف تاني'));
      await tester.pumpAndSettle();
      expect(result, AttachmentErrorAction.pickAnother);
    });

    testWidgets('نوع مش مدعوم: الصيغة في النص', (tester) async {
      await tester.pumpWidget(
        _host(
          AttachmentDialogHost(
            kind: AttachmentErrorKind.unsupported,
            fileName: 'setup.exe',
            extension: 'exe',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('نوع الملف ده مش مدعوم'), findsOneWidget);
      expect(find.byIcon(Icons.block_rounded), findsOneWidget);
      expect(
        find.textContaining('الصيغة exe مش بتتبعت هنا'),
        findsOneWidget,
      );
    });

    testWidgets('تكبير الخط 1.5 بيحوّل الأزرار لعمود', (tester) async {
      await tester.pumpWidget(
        _host(
          const AttachmentDialogHost(
            kind: AttachmentErrorKind.oversize,
            fileName: 'a.mp4',
            fileSize: '68.0 ميجا',
          ),
          textScale: 1.5,
        ),
      );
      await tester.pumpAndSettle();

      final primary = tester.getCenter(find.text('اختار ملف تاني'));
      final secondary = tester.getCenter(find.text('إلغاء'));
      // في العمود: «إلغاء» تحت «اختار ملف تاني».
      expect(secondary.dy, greaterThan(primary.dy));
    });
  });
}

/// بيعرض الديالوج على طول (من غير زرار) للاختبارات.
class AttachmentDialogHost extends StatelessWidget {
  const AttachmentDialogHost({
    super.key,
    required this.kind,
    required this.fileName,
    this.fileSize,
    this.extension,
  });

  final AttachmentErrorKind kind;
  final String fileName;
  final String? fileSize;
  final String? extension;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AttachmentErrorDialog(
        kind: kind,
        fileName: fileName,
        fileSize: fileSize,
        extension: extension,
      ),
    );
  }
}

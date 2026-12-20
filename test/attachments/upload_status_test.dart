import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/theme/attachment_colors.dart';
import 'package:messenger/features/chat/attachments/widgets/upload_status_card.dart';

Widget _app(Widget child, {bool dark = false}) => MaterialApp(
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        extensions: <ThemeExtension<dynamic>>[
          dark ? AttachmentColors.dark : AttachmentColors.light,
        ],
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  testWidgets('فشل: النصوص والأزرار', (tester) async {
    var retried = false;
    var deleted = false;
    await tester.pumpWidget(
      _app(
        UploadStatusCard(
          kind: UploadStatusKind.failed,
          onRetry: () => retried = true,
          onCancel: () => deleted = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الملف ماتبعتش'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('حاول تاني'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);

    await tester.tap(find.text('حاول تاني'));
    await tester.tap(find.text('حذف'));
    expect(retried, isTrue);
    expect(deleted, isTrue);
  });

  testWidgets('النت قطع: نص المحاولة ثم نص الاستسلام', (tester) async {
    await tester.pumpWidget(
      _app(const UploadStatusCard(
        kind: UploadStatusKind.offline,
        attempt: 2,
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('مفيش اتصال بالنت'), findsOneWidget);
    expect(find.textContaining('(2 من 3)'), findsOneWidget);

    await tester.pumpWidget(
      _app(const UploadStatusCard(
        kind: UploadStatusKind.offline,
        gaveUp: true,
      )),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('حاولنا 3 مرات'), findsOneWidget);
  });

  testWidgets('متوقف: الحجم المرفوع من الإجمالي', (tester) async {
    await tester.pumpWidget(
      _app(
        UploadStatusCard(
          kind: UploadStatusKind.pausedOffline,
          uploadedBytes: (18.4 * 1048576).round(),
          totalBytes: 32 * 1048576,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الرفع واقف مؤقتًا'), findsOneWidget);
    expect(
      find.textContaining('من 18.4\u00A0ميجا من 32.0\u00A0ميجا'),
      findsOneWidget,
    );
    expect(find.text('إلغاء'), findsOneWidget);
  });
}

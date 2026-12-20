import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/attachments/attachment_limits.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:messenger/core/theme/attachment_colors.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/features/chat/attachments/screens/attachment_preview_screen.dart';

Widget _app(Widget child) => MaterialApp(
      theme: ThemeData(
        brightness: Brightness.light,
        extensions: <ThemeExtension<dynamic>>[AttachmentColors.light],
      ),
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    );

void main() {
  group('نوع الشبكة', () {
    test('موبايل بس هو اللي بيتحسب داتا', () {
      expect(
        NetworkStatus.isMobileResult(<ConnectivityResult>[
          ConnectivityResult.mobile,
        ]),
        isTrue,
      );
      expect(
        NetworkStatus.isMobileResult(<ConnectivityResult>[
          ConnectivityResult.wifi,
        ]),
        isFalse,
      );
      expect(
        NetworkStatus.isMobileResult(<ConnectivityResult>[
          ConnectivityResult.mobile,
          ConnectivityResult.wifi,
        ]),
        isFalse,
      );
      expect(
        NetworkStatus.isMobileResult(<ConnectivityResult>[
          ConnectivityResult.none,
        ]),
        isFalse,
      );
    });
  });

  testWidgets('شارة الحجم بتظهر من 10 ميجا بس', (tester) async {
    await tester.pumpWidget(
      _app(
        const AttachmentPreviewScreen(
          name: 'تقرير.pdf',
          bytes: 5 * 1024 * 1024,
          mime: 'application/pdf',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SizePillBadge), findsNothing);
    expect(find.textContaining('5.0\u00A0ميجا'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        AttachmentPreviewScreen(
          name: 'تقرير.pdf',
          bytes: AttachmentLimits.largeFileWarningBytes,
          mime: 'application/pdf',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SizePillBadge), findsOneWidget);
  });

  testWidgets('بانر الداتا بيظهر بس على الموبايل ومع ملف كبير', (tester) async {
    await tester.pumpWidget(
      _app(
        AttachmentPreviewScreen(
          name: 'فيديو.mp4',
          bytes: 30 * 1024 * 1024,
          mime: 'video/mp4',
          onMobileData: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MobileDataBanner), findsOneWidget);
    expect(find.textContaining('هيستهلك من الباقة'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        AttachmentPreviewScreen(
          name: 'فيديو.mp4',
          bytes: 30 * 1024 * 1024,
          mime: 'video/mp4',
          onMobileData: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MobileDataBanner), findsNothing);
  });

  testWidgets('المستند كارت فيه الصيغة والحجم، والإرسال بيرجع التعليق',
      (tester) async {
    String? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<String>(
                    MaterialPageRoute<String>(
                      builder: (_) => const AttachmentPreviewScreen(
                        name: 'ملف.zip',
                        bytes: 12 * 1024 * 1024,
                        mime: 'application/zip',
                      ),
                    ),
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

    expect(find.text('ملف.zip'), findsOneWidget);
    expect(find.textContaining('ZIP •'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'الملفات');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(result, 'الملفات');
  });
}

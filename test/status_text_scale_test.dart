// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/design/app_text_scale.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// الشاشات دي لازم تستحمل تكبير الخط لحد 2.0x من غير أي overflow،
/// ومن غير ما تسيب حقول نص في شجرة الوصول بعد ما تقفل.
void main() {
  final now = DateTime(2026, 12, 20, 18);

  Widget host(Widget child, {required double textScale}) => MaterialApp(
        theme: AppTheme.light(),
        builder: (context, widget) => MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: widget ?? const SizedBox.shrink(),
          ),
        ),
        home: child,
      );

  List<StatusGroup> groups() => <StatusGroup>[
        StatusGroup(
          author: fakeAuthor('b', 'باسم'),
          items: <StatusItem>[
            fakeTextStatus(
              id: 'b1',
              userId: 'b',
              text: 'حالة قصيرة',
              createdAt: now.subtract(const Duration(hours: 1)),
            ),
          ],
          seenIds: <String>{},
        ),
      ];

  testWidgets('الشريط بيستحمل تكبير الخط 2.0 من غير overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      host(
        Scaffold(
          body: StatusTray(
            repository: FakeStatusRepository(),
            me: const AppUser(
              id: 'me',
              username: 'me',
              displayName: 'أنا',
              onboarded: true,
            ),
            now: () => now,
          ),
        ),
        textScale: 2,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });

  testWidgets('العارض وحقل الرد بيستحموا تكبير الخط 2.0', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      host(
        StatusViewerScreen(
          groups: groups(),
          initialGroup: 0,
          repository: FakeStatusRepository(),
          meId: 'me',
          now: () => now,
        ),
        textScale: 2,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);

    // فتح حقل الرد نفسه (أطول عنصر في الشاشة).
    final field = find.byType(TextField);
    if (field.evaluate().isNotEmpty) {
      await tester.tap(field.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      final box = tester.getSize(field.first);
      expect(box.height, greaterThan(0));
      expect(box.height, lessThanOrEqualTo(640 * 0.4 + 1));
      // الحقل لازم ياخد العرض المتاح (320 ناقص هوامش الشاشة والزر) مش يبقى
      // شرايح ضيقة، وزر الإرسال لازم يبقى جنبه على نفس السطر.
      expect(box.width, greaterThan(180));
      final send = find.bySemanticsLabel('إرسال');
      if (send.evaluate().isNotEmpty) {
        final fieldRect = tester.getRect(field.first);
        final sendRect = tester.getRect(send.first);
        // RTL: الحقل على اليمين والزر على الشمال. المسافة بينهم لازم تبقى
        // الهوامش بس (٨ + بادنج)، مش فجوة كبيرة.
        final gap = (fieldRect.left - sendRect.right) < 0
            ? (sendRect.left - fieldRect.right)
            : (fieldRect.left - sendRect.right);
        expect(gap.abs(), lessThan(30));
      }
    }
  });

  testWidgets('نص الحالة في العارض بيتبع إعداد حجم خط التطبيق', (tester) async {
    Future<double> heightAt(double factor) async {
      AppSettings.instance.textScale.value = factor;
      await tester.binding.setSurfaceSize(const Size(390, 780));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: AppTextScale(child: child ?? const SizedBox.shrink()),
          ),
          home: StatusViewerScreen(
            groups: groups(),
            initialGroup: 0,
            repository: FakeStatusRepository(),
            meId: 'me',
            now: () => now,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      return tester.getSize(find.text('حالة قصيرة').first).height;
    }

    final smallest = await heightAt(0.9);
    final biggest = await heightAt(2);
    AppSettings.instance.textScale.value = 1;
    expect(biggest, greaterThan(smallest * 1.5),
        reason: 'نص الحالة لازم يكبر مع إعداد الخط');
  });

  testWidgets('الكومبوزر بيستحمل تكبير الخط 2.0', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      host(
        StatusComposerScreen(repository: FakeStatusRepository()),
        textScale: 2,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });

  testWidgets('الكومبوزر بيسيب صفر حقول نص في الشجرة بعد ما يقفل',
      (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => StatusComposerScreen(
                      repository: FakeStatusRepository(),
                    ),
                  ),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
        textScale: 1,
      ),
    );

    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'حالة سريعة');
    await tester.pumpAndSettle();

    // نقفل بالرجوع (نفس مسار زرار النظام).
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(
      textFieldSemanticsCount(tester),
      0,
      reason: 'حقل نص شبح فضل في شجرة الوصول بعد قفل الكومبوزر',
    );

    handle.dispose();
  });
}

/// عدد عقود «حقل نص» في شجرة الوصول الحالية.
int textFieldSemanticsCount(WidgetTester tester) {
  final root = tester.binding.pipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (root == null) return 0;
  var count = 0;
  void visit(SemanticsNode node) {
    if (node.getSemanticsData().hasFlag(SemanticsFlag.isTextField)) count++;
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return count;
}

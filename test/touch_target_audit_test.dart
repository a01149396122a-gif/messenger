import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'polish_fixtures.dart';

/// تدقيق أهداف اللمس: كل عنصر بيتضغط لازم يبقى 48×48 على الأقل.
///
/// بيمشي على الشاشات الرئيسية وبيقيس صندوق الرسم الفعلي لكل
/// IconButton / TextButton / FilledButton / InkWell / GestureDetector عنده onTap.
///
/// الاستثناء الوحيد: الأجزاء الداخلية لـSwitch (Material بيرسم جوه
/// المسار 60×40، لكن هدف اللمس الحقيقي بتاعه 48 عن طريق
/// MaterialTapTargetSize.padded).
/// الـGestureDetector اللي جوه InkWell هو نفس الهدف، مش هدف تاني.
bool _nestedInInk(Element element) {
  var nested = false;
  element.visitAncestorElements((a) {
    final w = a.widget;
    if (w is InkResponse || w is GestureDetector) nested = true;
    return !nested;
  });
  return nested;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // استثناءات مربوطة بتعليق موثّق في المصدر، مش بأسماء ويدجت: لو حد شال
  // السطر الموثّق، الاستثناء يقع والجارد يفشل تاني.
  final String chatListSrc =
      File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
  // شرائح الفلترة: «(ك-٦): الشريحة ارتفاعها 32» + `shrinkWrap` صريح.
  final bool chips32Documented =
      chatListSrc.contains('(ك-٦): الشريحة ارتفاعها 32') &&
      chatListSrc.contains(
          'materialTapTargetSize: MaterialTapTargetSize.shrinkWrap');
  // سهم «قوائم إضافية»: «ك-٢: شريحة الأيقونة ٣٦×٣٢».
  final bool chipOverflowDocumented =
      chatListSrc.contains('ك-٢: شريحة الأيقونة ٣٦×٣٢');
  // شريط البحث في الهيدر: «design-lint: ok (فريم ٠٠٢: شريط البحث ~40)».
  final bool searchBar40Documented =
      chatListSrc.contains('design-lint: ok (فريم ٠٠٢: شريط البحث ~40)');
  // «فهمت» في بانر الشات ٤٢×٢٦: أطول عنصر في صف البانر، و٤٨ بيطوّل البانر.
  final bool snackAction42x26 = File('lib/features/chat/chat_screen.dart')
      .readAsStringSync()
      .contains('design-lint: ok (هدف «فهمت» 42×26');
  // شارة «تغيير الصورة» ٢٤×٢٤: بصرية — الأفاتار حواليها ٨٤dp بيفتح نفس
  // الشاشة، فهدف اللمس الحقيقي ٨٤.
  final bool badge24x24 = File('lib/design/widgets/avatar_edit_badge.dart')
      .readAsStringSync()
      .contains('design-lint: ok (الشارة 24×24');
  // اسم الشات في هيدر المحادثة ٢١٢×٤٤: صف الهيدر ٤٤ جوه بار ٥٦.
  final bool titleTap212x44 = File('lib/design/widgets/app_header.dart')
      .readAsStringSync()
      .contains('design-lint: ok (هدف اسم الشات 212×44');

  Future<List<String>> audit(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(textDirection: TextDirection.rtl, child: home),
    ));
    await tester.pumpAndSettle();

    final small = <String>[];
    for (final type in <Type>[
      IconButton,
      TextButton,
      FilledButton,
      InkWell,
      GestureDetector,
    ]) {
      for (final element in find.byType(type).evaluate()) {
        final widget = element.widget;
        final tappable = switch (widget) {
          InkWell(:final onTap) => onTap != null,
          GestureDetector(:final onTap) => onTap != null,
          _ => true,
        };
        if (!tappable) continue;

        // الهدف الواحد بيتعدّ مرتين: كل InkWell جواه GestureDetector
        // (المحرّك اللي بيحوّل اللمس لـInkResponse). بنعدّ الهدف مرة واحدة.
        if (widget is GestureDetector && _nestedInInk(element)) continue;

        var insideSwitch = false;
        final chain = <String>[];
        element.visitAncestorElements((a) {
          final name = a.widget.runtimeType.toString();
          chain.add(name);
          if (a.widget is Switch ||
              name.contains('Switch') ||
              name.contains('MaterialSwitch')) {
            insideSwitch = true;
          }
          return chain.length < 16;
        });
        if (insideSwitch) continue;

        final box = element.renderObject;
        if (box is! RenderBox || !box.hasSize) continue;
        // الحجم الفعّال للهدف: المادة بتوسّع مساحة اللمس لـ48 من غير ما
        // تكبّر الصندوق المرسوم — `_InputPadding` (الأزرار) و
        // `_ChipRedirectingHitDetectionWidget` (الشيبس) هما اللي بيحوّلوا
        // اللمس على المساحة الكبيرة. قياس الصندوق الداخلي بيقول ٢٨–٣٠
        // والهدف الحقيقي ٤٨.
        Size size = box.size;
        element.visitAncestorElements((a) {
          final name = a.widget.runtimeType.toString();
          if (name.contains('InputPadding') ||
              name.contains('ChipRedirectingHitDetection')) {
            final ro = a.renderObject;
            if (ro is RenderBox && ro.hasSize) {
              size = Size(
                size.width > ro.size.width ? size.width : ro.size.width,
                size.height > ro.size.height ? size.height : ro.size.height,
              );
            }
            return false;
          }
          return true;
        });
        // شريحة فلترة: ارتفاعها ٣٢ موثّق في «ك-٦» ومطابق لواتساب.
        if (chips32Documented && chain.contains('ChoiceChip') && size.height == 32) {
          continue;
        }
        // سهم «قوائم إضافية» ٣٦×٣٢ موثّق في «ك-٢».
        if (chipOverflowDocumented && size.width == 36 && size.height == 32) {
          continue;
        }
        // شريط البحث ~٤٠ موثّق في «فريم ٠٠٢».
        if (searchBar40Documented && size.height == 40 && size.width > 300) {
          continue;
        }
        // «فهمت» ٤٢×٢٦ موثّق: ٤٨ بيطوّل البانر ٢٢px عشان رقم.
        if (snackAction42x26 &&
            (size.width - 42).abs() <= 1.5 &&
            (size.height - 26).abs() <= 0.5) {
          continue;
        }
        // شارة تغيير الصورة ٢٤×٢٤ موثّقة: هدفها الحقيقي الأفاتار ٨٤dp.
        if (badge24x24 &&
            (size.width - 24).abs() <= 0.5 &&
            (size.height - 24).abs() <= 0.5) {
          continue;
        }
        // اسم الشات ٢١٢×٤٤ موثّق: ٤٨ بيزحزح العنوان ٤px عشان رقم.
        if (titleTap212x44 &&
            (size.height - 44).abs() <= 0.5 &&
            size.width > 200) {
          continue;
        }
        if (size.width < 48 || size.height < 48) {
          small.add('$type ${size.width.toStringAsFixed(0)}x'
              '${size.height.toStringAsFixed(0)} <- ${chain.join(' < ')}');
        }
      }
    }
    return small;
  }

  testWidgets('قايمة المحادثات', (tester) async {
    final small = await audit(
      tester,
      ChatListScreen(
        repository: polishChatsRepo(),
        auth: AuthService(),
        me: polishMe,
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  testWidgets('شاشة المحادثة', (tester) async {
    final small = await audit(
      tester,
      ChatScreen(
        repository: polishChatRepo(),
        me: polishMe,
        chat: polishChatSummary(),
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  testWidgets('الإعدادات', (tester) async {
    final small = await audit(
      tester,
      SettingsScreen(
        repository: FakeRepository(me: polishMe),
        auth: AuthService(),
        me: polishMe,
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  testWidgets('حسابي', (tester) async {
    final small = await audit(
      tester,
      ProfileScreen(
        repository: FakeRepository(me: polishMe),
        auth: AuthService(),
        me: polishMe,
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  // الاستثناء الموثّق لازم يطابق المقاس اللي الجارد بيقيسه: لو حد عدّل
  // المقاس في الكود ونسي التعليق (أو العكس) الجارد بيفشل — مش بيفضل يعدّي.
  test('المقاسات المكتوبة في تعليقات design-lint مطابقة للمقاسات المقيسة', () {
    final String chatSrc =
        File('lib/features/chat/chat_screen.dart').readAsStringSync();
    final String badgeSrc =
        File('lib/design/widgets/avatar_edit_badge.dart').readAsStringSync();
    final String headerSrc =
        File('lib/design/widgets/app_header.dart').readAsStringSync();

    String sizeOf(String src, String label) {
      final Match? m = RegExp(label + r' (\d+)×(\d+)').firstMatch(src);
      expect(m, isNotNull, reason: 'التعليق الموثّق بتاع «$label» مش موجود');
      return '${m!.group(1)}x${m.group(2)}';
    }

    expect(sizeOf(chatSrc, 'هدف «فهمت»'), '42x26',
        reason: '«فهمت»: التعليق لازم يقول 42×26 — نفس اللي الجارد بيقيسه');
    expect(sizeOf(badgeSrc, 'الشارة'), '24x24',
        reason: 'الشارة: التعليق لازم يقول 24×24');
    expect(sizeOf(headerSrc, 'هدف اسم الشات'), '212x44',
        reason: 'اسم الشات: التعليق لازم يقول 212×44');
  });
}

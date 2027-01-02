import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';

/// أدوات مشتركة لتستات قائمة الرسالة.
///
/// من `8534a28` القائمة بقت **كبسولة سريعة** فيها أيقونات بتلميح = اسم
/// البند، وزرار «⋮» بيفتح باقي البنود بأسمائها. أي تست بيدوس على بند لازم
/// يدوّر عليه في المكانين، مش في النص بس.


/// بديل `pumpAndSettle` الآمن هنا: شاشة المحادثة بترسم مؤشر باستمرار
/// (مفيش «استقرار»)، فـ`pumpAndSettle` بيلف لحد مهلته ويقع بـTimeout.
/// بنجرّب الاستقرار بمهلة قصيرة، ولو ما حصلش بنمشي ببمبات محدودة —
/// كفاية لفتح/قفل القوائم.
Future<void> settleMenu(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
  } catch (_) {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

/// البند: نص ظاهر (قايمة الزيادة) أو تلميح (كبسولة الأيقونات).
Finder messageMenuLabel(String label) {
  final Finder byText = find.text(label);
  if (byText.evaluate().isNotEmpty) return byText;
  return find.byTooltip(label);
}

/// بيفتح قايمة «⋮» بتاعة الكبسولة (مش زرار الهيدر). بيرجّع true لو فتحها.
///
/// قايمة «⋮» barrier بيغطي الشاشة، فطول ما هي مفتوحة مفيش دوسة بتوصل
/// لأيقونات الكبسولة.
Future<bool> openMessageOverflow(WidgetTester tester) async {
  final Finder more = find.descendant(
    of: find.byType(MessageActionsOverlay),
    matching: find.byIcon(Icons.more_vert),
  );
  if (more.evaluate().isEmpty) return false;
  await tester.tap(more.first);
  await settleMenu(tester);
  return find.byType(PopupMenuItem<String>).evaluate().isNotEmpty;
}

/// بيتأكد إن البند في القائمة (كبسولة أو «⋮»)، أو مش فيها خالص.
///
/// لو محتاج يفتح «⋮» بيفتحها ويقفلها تاني عشان التست يكمّل على الكبسولة.
Future<void> expectInMenu(
  WidgetTester tester,
  String label, {
  bool present = true,
}) async {
  if (messageMenuLabel(label).evaluate().isNotEmpty) {
    expect(present, isTrue, reason: 'البند «$label» المفروض مايظهرش');
    return;
  }
  final bool opened = await openMessageOverflow(tester);
  final bool inOverflow = find.text(label).evaluate().isNotEmpty;
  if (opened) {
    // نقفل قايمة ⋮ بالضغط على الـbarrier (بره القايمة).
    await tester.tapAt(const Offset(4, 560));
    await settleMenu(tester);
  }
  expect(inOverflow, present, reason: 'البند «$label» في القائمة');
}

/// بيدوس بند في القائمة: من الكبسولة لو موجود، وإلا بيفتح «⋮» الأول.
Future<void> tapMessageMenuLabel(WidgetTester tester, String label) async {
  Finder target = messageMenuLabel(label);
  if (target.evaluate().isEmpty) {
    await openMessageOverflow(tester);
    target = messageMenuLabel(label);
  }
  await tester.ensureVisible(target.first);
  await settleMenu(tester);
  await tester.tap(target.first);
  await settleMenu(tester);
}

/// «حذف للجميع» بيسأل قبل ما ينفّذ (حوار «حذف للجميع؟»). بيدوس «حذف» لو ظهر.
/// بيكمّل دايلوج الحذف: بيختار [choose] (افتراضي «حذف عندي»).
///
/// الدايلوج بقى هو المسار الوحيد لكل أنواع الحذف (زرار السلة، بنود ⋮،
/// المحفوظات)، وبيعرض اختيارين بدل زرار «حذف» واحد.
Future<void> confirmDeleteDialog(
  WidgetTester tester, {
  String choose = 'حذف عندي',
}) async {
  final Finder dialog = find.byType(AlertDialog);
  if (dialog.evaluate().isEmpty) return;
  final Finder option = find.descendant(
    of: dialog,
    matching: find.text(choose),
  );
  await tester.tap(option.last);
  await settleMenu(tester);
}

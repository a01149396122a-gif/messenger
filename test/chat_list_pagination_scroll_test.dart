// فرضية من مراجعة المصدر (حساب ٣٦٣، تذكرة SOURCE_ONLY):
// «تحميل صفحة تانية في قايمة المحادثات ممكن يهزّ موضع المستخدم».
//
// السبب المحتمل: `_loadMoreChats` بيضم الصفحة الجديدة ثم بيعيد ترتيب القايمة
// كلها (`_sortChats`) في `setState`. لو الصفحة الجديدة فيها صفوف بتتسلسل فوق
// الصفوف الظاهرة (رسالة جديدة وصلت، أو محادثة مثبّتة)، القايمة بتتحرك تحت
// إيد المستخدم.
//
// الاختبار بيقيس الشيء الوحيد اللي يهم المستخدم: الصف اللي قدامه بيفضل في
// نفس المكان على الشاشة بعد ما الصفحة التانية تتحمّل.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(int i) => ChatSummary(
      id: 'c$i',
      type: ChatType.group,
      title: 'فريق $i',
      myRole: ChatRole.owner,
      seq: i,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة $i',
      // الأحدث الأول: الصف ١ أحدث صف، والترتيب ثابت مع الترتيب المتوقع.
      lastMessageAt: DateTime(2026, 12, 20, 12).subtract(Duration(minutes: i)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('تحميل صفحة تانية ما بيحركش الصف اللي قدام المستخدم',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // ١٢٠ محادثة: الصفحة الأولى ٥٠، فمحتاجين تمرير لآخرها عشان الفوتر
    // يطلب الصفحة التانية.
    final repo = FakeRepository(
      chats: <ChatSummary>[for (var i = 1; i <= 120; i++) row(i)],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(repo.calls.where((String c) => c.startsWith('loadChats:')).toList(),
        <String>['loadChats:0'],
        reason: 'التحميل الأول بيطلب الصفحة الأولى بس');

    // نمرّر لآخر الصفحة الأولى: الفوتر (مؤشر التحميل) بيتولد فيبعت الطلب.
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pump();
    }
    await tester.pump();

    // سكون كامل قبل أي قياس: الصفوف بتدخل بتدرّج (`StaggerIn`، تأخير لكل
    // صف)، فالقياس قبل ما التدرّج يخلص بيقيس أنيميشن مش حركة قايمة. ده كان
    // سبب 3.99px في أول تشغيل، مش عيب منتج.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));

    final List<String> calls = repo.calls
        .where((String c) => c.startsWith('loadChats:'))
        .toList();
    expect(calls, contains('loadChats:50'),
        reason: 'الفوتر لازم يطلب الصفحة التانية بـoffset ٥٠');

    // بنقيس صف من **الصفحة الأولى** (١..٥٠): هو اللي المفروض يفضل مكانه لما
    // الصفحة التانية تتضاف تحته. النسخة الأولى قاست على «فريق 60» وهو من
    // الصفحة التانية، فمش موجود أصلًا وقت القياس وكان فشل تجهيز مش عيب.
    // بنقيس أي صف ظاهر بمفتاحه (`swipe-cN`) بدل ما نفترض إن صف معيّن هيبان:
    // موضع السكرول بعد ٨ سحبات مش مضمون، والافتراض ده خلّى النسخة الأولى
    // تفشل في التجهيز مش في القياس.
    Key? anchorKey;
    for (var i = 1; i <= 120; i++) {
      final Key k = ValueKey<String>('swipe-c$i');
      if (find.byKey(k).evaluate().isNotEmpty) {
        anchorKey = k;
        break;
      }
    }
    expect(anchorKey, isNotNull,
        reason: 'لازم يبقى فيه صف ظاهر عشان نقيس عليه');
    final Offset before = tester.getTopLeft(find.byKey(anchorKey!));

    // نخلّي طلب الصفحة التانية يخلص والـsetState يترسم.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    final Offset after = tester.getTopLeft(find.byKey(anchorKey));
    expect((after.dy - before.dy).abs(), lessThan(1.0),
        reason: 'الصف اللي قدام المستخدم اتحرك '
            '${(after.dy - before.dy).abs()}px بعد تحميل الصفحة التانية '
            '— القايمة بتتزحزح تحت إيده');
  });
}

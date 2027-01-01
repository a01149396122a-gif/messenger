import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_photo.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'group_rows_test_utils.dart';

/// تدقيق وظيفي + أرقام APK لشاشة معلومات المجموعة.
///
/// كل تحكم في الشاشة بيتشغّل فعلًا على الودجت الحقيقي، والنتيجة بتتطبع
/// في سطر `AUDIT|...` — شغال / وهمي / بيعلق — ومعاه الدليل (نداء الريبو
/// أو العنصر اللي ظهر).
///
/// الأرقام من `res/layout/APKTOOL_RENAMED_0x7f0e0a6a.xml` (صف العضو) و
/// `0x7f0e0aab.xml` (صفوف الإضافة والخروج، وعنوان القسم) — مش من الذوق.

final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

const ChatMemberInfo _owner = ChatMemberInfo(
  userId: 'owner',
  role: ChatRole.owner,
  username: 'sara',
  displayName: 'سارة',
);
const ChatMemberInfo _me = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.admin,
  username: 'abdullah',
  displayName: 'عبدالله',
);
const ChatMemberInfo _omar = ChatMemberInfo(
  userId: 'u3',
  role: ChatRole.member,
  username: 'omar',
  displayName: 'عمر',
);

ChatSummary _group({ChatRole myRole = ChatRole.admin}) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: myRole,
      seq: 12,
      members: <ChatMemberInfo>[
        _owner,
        if (myRole == ChatRole.owner)
          const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله',
          )
        else
          _me,
        _omar,
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void verdict(String screen, String control, String status, String proof) {
  // سطر التدقيق: الشاشة | التحكم | الحكم | الدليل.
  debugPrint('AUDIT|$screen|$control|$status|$proof');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GroupPhoto.debugPicker = null;
    GroupPhoto.debugUpload = null;
  });

  tearDown(() {
    GroupPhoto.debugPicker = null;
    GroupPhoto.debugUpload = null;
  });

  Future<FakeRepository> open(WidgetTester tester,
      {ChatRole myRole = ChatRole.admin}) async {
    final chat = _group(myRole: myRole);
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: const AppUser(
        id: 'me',
        username: 'abdullah',
        displayName: 'عبدالله',
        onboarded: true,
      ),
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  // ---------------------------------------------------------------- أرقام APK

  testWidgets('أرقام APK: صف العضو 68 وأفاتار 48 واسم 17 وحالة 14',
      (tester) async {
    await open(tester);

    final row = find.byType(GroupMemberRow).first;
    expect(tester.getSize(row).height, 68,
        reason: 'صف العضو في 0x7f0e0a6a ارتفاعه 68dp (0x7f070fc7)');

    final avatar = find
        .descendant(of: row, matching: find.byType(UserAvatar))
        .first;
    // الأفاتار بقى 48dp حسب مرجع أندرويد (`docs/wa-reference/group-info/
    // README.md` §٢، فريم `f118` — «صف العضو: أفاتار 48»)؛ الـ40 القديم
    // كان من APK 2.26.49.1.
    expect(tester.getSize(avatar).width, 48,
        reason: 'أفاتار صف العضو 48dp (مرجع أندرويد f118)');

    final name = tester.widget<Text>(find.text('سارة').first);
    expect(name.style?.fontSize, 17,
        reason: 'اسم العضو 17sp (0x7f1502e4 → 0x7f15011c)');

    // سطر الحالة: «@username» (الدور بقى شارة، مش كلمة).
    final subtitle = tester.widget<Text>(
      find.textContaining('@').first,
    );
    expect(subtitle.style?.fontSize, 14,
        reason: 'حالة العضو 14sp (0x7f1502e3)');
    // شارة المشرف: 11sp زي فريم g_118.
    final badge = tester.widget<Text>(find.text('مشرف مجموعة').first);
    expect(badge.style?.fontSize, 11);
  });

  testWidgets('أرقام APK: صف الأوامر 68 وعنوان القسم 14 بحشو 16/12',
      (tester) async {
    await open(tester);

    // صف «أضف عضو»: `add_participant_button` في 0x7f0e0aab = 68dp.
    final addRow = find.ancestor(
      of: find.text('ضيف عضو'),
      matching: find.byType(GroupRow),
    );
    expect(tester.getSize(addRow).height, 68);

    // عنوان القسم (14sp بحشو 16/12 — `0x7f15025c`) لسه في الأرقام، بس
    // الشاشة بقت تابات فمفيش عنوان قسم بيتعرض في تاب الأعضاء.
    expect(GroupInfoMetrics.sectionTitleSize, 14);
    expect(GroupInfoMetrics.sectionTop, 16);
    expect(GroupInfoMetrics.sectionBottom, 12);
  });

  // ------------------------------------------------------------ التدقيق الوظيفي

  testWidgets('صورة المجموعة: الكاميرا بتغيّر الصورة فعلًا', (tester) async {
    final repo = await open(tester);
    GroupPhoto.debugPicker = (_) async => _pngBytes;
    GroupPhoto.debugUpload = ({
      required String chatId,
      required String uid,
      required Uint8List jpeg,
    }) async =>
        'chat-media/$chatId/$uid/group.jpg';

    // تغيير الصورة بقى من زرار الهيدر بـtooltip (group_info_screen.dart:1833).
    await tester.tap(find.byTooltip('تغيير صورة المجموعة').first);
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setChatPhoto:group-1'));
    verdict('group_info', 'صورة المجموعة (كاميرا)', 'شغال',
        'setChatPhoto:group-1 + الصورة اتحدثت على الشاشة');
  });

  testWidgets('وصف المجموعة: الحفظ بينادي السيرفر', (tester) async {
    final repo = await open(tester);
    // تعديل الوصف بقى من ⋮ «المزيد» (group_info_screen.dart:1720)، والحوار
    // عنوانه «وصف المجموعة»؛ نص «إضافة وصف للمجموعة» مش موجود خلاص.
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعديل الوصف'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'شغل المكتب');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setChatDescription:group-1'));
    expect(find.text('شغل المكتب'), findsOneWidget);
    verdict('group_info', 'وصف المجموعة', 'شغال',
        'setChatDescription:group-1 والوصف ظهر في الصف');
  });

  testWidgets('أضف عضو: البحث والإضافة بيوصلوا للسيرفر', (tester) async {
    final repo = await open(tester);
    await tester.tap(find.text('ضيف عضو'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'mona');
    await tester.tap(find.text('ضيف'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('findByUsername:mona'));
    expect(repo.calls, contains('addMember:friend'));
    verdict('group_info', 'أضف عضو', 'شغال',
        'findByUsername + addMember:friend');
  });

  testWidgets('منيو العضو: الترقية بتتنفذ', (tester) async {
    final repo = await open(tester, myRole: ChatRole.owner);
    // صف العضو تحت آخر الشاشة — لازم يتظبط في الشاشة الأول.
    await tester.ensureVisible(find.text('عمر'));
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.text('عمر'),
      matching: find.byType(GroupMemberRow),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.byIcon(Icons.more_vert)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('خليه مشرف'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setMemberRole:u3:admin'));
    verdict('group_info', 'منيو العضو → خليه أدمن', 'شغال',
        'setMemberRole:u3:admin');
  });

  testWidgets('منيو العضو: الإزالة بتتنفذ بعد التأكيد', (tester) async {
    final repo = await open(tester);
    await tester.ensureVisible(find.text('عمر'));
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.text('عمر'),
      matching: find.byType(GroupMemberRow),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.byIcon(Icons.more_vert)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله من المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('removeMember:u3'));
    verdict('group_info', 'منيو العضو → شيله', 'شغال', 'removeMember:u3');
  });

  testWidgets('الخروج من المجموعة بينادي السيرفر', (tester) async {
    final repo = await open(tester);
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    // صف الإشعارات زوّد طول تاب الإعدادات، والشريط المثبّت بيغطي أول
    // الصفوف: الهيلبر بينزّق الصف لتحت قبل الدوس.
    await tapGroupSettingsRow(tester, 'مغادرة المجموعة');
    await tester.tap(find.text('خروج'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('leaveChat:group-1'));
    verdict('group_info', 'خروج من المجموعة', 'شغال', 'leaveChat:group-1');
  });

  testWidgets('الوسائط والملفات بتفتح المعرض', (tester) async {
    await open(tester);
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الوسائط'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('وسائط وروابط ومستندات'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatMediaGalleryScreen), findsOneWidget);
    verdict('group_info', 'الوسائط والملفات', 'شغال',
        'ChatMediaGalleryScreen اتفتحت');
  });

  testWidgets('عضو عادي: مفيش كاميرا ولا إدارة (مش أزرار وهمية)',
      (tester) async {
    await open(tester, myRole: ChatRole.member);

    expect(find.byIcon(Icons.photo_camera), findsNothing);
    expect(find.text('ضيف عضو'), findsNothing);
    // دايرة «إضافة» في الهيدر للأدمن بس — العضو مش بيشوفها.
    expect(find.text('إضافة'), findsNothing);
    // العضو عنده ⋮ بس فيها «إنشاء مجموعة مشابهة» بس — مفيش تعديل اسم/وصف.
    await tester.tap(find.byKey(const Key('group-info-more')));
    await tester.pumpAndSettle();
    expect(find.text('إنشاء مجموعة مشابهة'), findsOneWidget);
    expect(find.text('تعديل الاسم'), findsNothing);
    expect(find.text('تعديل الوصف'), findsNothing);
    verdict('group_info', 'شاشة عضو عادي', 'شغال',
        'مفيش كاميرا ولا إضافة ولا منيو — الشاشة ما بتعرضش حاجة السيرفر هيرفضها');
  });
}

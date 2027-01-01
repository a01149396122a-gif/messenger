import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/domain/models/business_profile.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/business_account_card.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_system_text.dart';
import 'package:messenger/features/chat/manage_members_screen.dart';
import 'package:messenger/features/chat/member_changes_screen.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// صفوف النظام + شاشتين الجروبات + كارت الحساب التجاري.
///
/// الهدف مش «الشكل اترسم»: كل اختبار بيتأكد إن الفعل اللي المستخدم
/// بيشوفه بيحصل فعلًا (نداء للسيرفر، أو نص متجمّع صح).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('نص صف النظام', () {
    test('في الجروب: اسم اللي عمل الحاجة قبل الفعل', () {
      expect(
        systemRowText(
          body: 'أضاف محمد',
          isGroup: true,
          isMe: false,
          actorName: 'سارة',
        ),
        'سارة أضاف محمد',
      );
    });

    test('أنا: صيغة المتكلم بدل الاسم', () {
      expect(
        systemRowText(
          body: 'أضاف محمد',
          isGroup: true,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'أنت ضفت محمد',
      );
      expect(
        systemRowText(
          body: 'خرج من المجموعة',
          isGroup: true,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'أنت خرجت من المجموعة',
      );
      expect(
        systemRowText(
          body: 'غيّر اسم المجموعة لـ «الشلة»',
          isGroup: true,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'أنت غيّرت اسم المجموعة لـ «الشلة»',
      );
    });

    test('الفردية: مفيش أسماء خالص', () {
      expect(
        systemRowText(
          body: 'غيّرت مدة الرسائل المختفية إلى ٢٤ ساعة',
          isGroup: false,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'غيّرت مدة الرسائل المختفية إلى ٢٤ ساعة',
      );
    });

    test('اسم مش معروف: الفعل لوحده بدل «حساب محذوف أضاف…»', () {
      expect(
        systemRowText(
          body: 'أضاف محمد',
          isGroup: true,
          isMe: false,
          actorName: null,
        ),
        'أضاف محمد',
      );
    });

    test('فعل جديد من السيرفر بيتعرض زي ما هو', () {
      expect(
        systemRowText(
          body: 'ثبّت الرسالة',
          isGroup: true,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'ثبّت الرسالة',
      );
    });

    test('تغييرات الأعضاء بس هي اللي بتظهر في الشاشة', () {
      expect(isMemberChange('أضاف محمد'), isTrue);
      expect(isMemberChange('شال محمد'), isTrue);
      expect(isMemberChange('خلّى محمد أدمن'), isTrue);
      expect(isMemberChange('خرج من المجموعة'), isTrue);
      expect(isMemberChange('غيّر اسم المجموعة لـ «الشلة»'), isFalse);
      expect(isMemberChange('غيّر إعداد الرسايل: المشرفين بس'), isFalse);
    });
  });

  test('قايمة الأعضاء: الشارة بتتقرا من business_verified', () {
    final ChatMemberInfo verified = ChatMemberInfo.fromMap(<String, dynamic>{
      'user_id': 'biz',
      'role': 'member',
      'username': 'kokly',
      'display_name': 'كوكلي',
      'is_business': true,
      'business_name': 'كوكلي',
      'business_verified': true,
    });
    expect(verified.isBusiness, isTrue);
    expect(verified.isVerified, isTrue);
    expect(verified.businessName, 'كوكلي');

    // المفتاح القديم (is_verified) مش هو اللي الـview بتبعته: ما بيديش شارة.
    final ChatMemberInfo unverified = ChatMemberInfo.fromMap(<String, dynamic>{
      'user_id': 'biz2',
      'role': 'member',
      'username': 'other',
      'display_name': 'تاني',
      'is_verified': true,
    });
    expect(unverified.isVerified, isFalse);
  });

  testWidgets('عرض تغييرات الأعضاء: بيقرا رسايل النظام ويفلترها',
      (WidgetTester tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[groupChat()],
      messages: <String, List<ChatMessage>>{
        'group-1': <ChatMessage>[
          message(
            id: 's1',
            chatId: 'group-1',
            seq: 1,
            content: 'أضاف محمد',
            type: 'system',
          ),
          message(
            id: 's2',
            chatId: 'group-1',
            seq: 2,
            content: 'غيّر اسم المجموعة لـ «الشلة»',
            type: 'system',
          ),
          message(
            id: 's3',
            chatId: 'group-1',
            seq: 3,
            content: 'خرج من المجموعة',
            senderId: 'me',
            type: 'system',
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MemberChangesScreen(
        repository: repo,
        chat: groupChat(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    // العضوية بس: «سارة أضاف محمد» و«أنت خرجت من المجموعة».
    expect(find.text('سارة أضاف محمد'), findsOneWidget);
    expect(find.text('أنت خرجت من المجموعة'), findsOneWidget);
    // تغيير الاسم مش تغيير أعضاء.
    expect(find.textContaining('غيّر اسم المجموعة'), findsNothing);
  });

  testWidgets('إدارة الأعضاء: «شيله» بتعمل نداء إزالة فعلي',
      (WidgetTester tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[groupChat()],
      messages: <String, List<ChatMessage>>{'group-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ManageMembersScreen(
        repository: repo,
        chat: groupChat(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    // أنا (المالك) مش بيتشال من هنا، وسارة (عضو) ليها زرار.
    expect(find.text('سارة'), findsOneWidget);
    expect(find.byTooltip('شيله من المجموعة'), findsOneWidget);

    await tester.tap(find.byTooltip('شيله من المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('removeMember:friend'));
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('كارت الحساب التجاري: الاسم والأزرار بيعملوا حاجة',
      (WidgetTester tester) async {
    bool blocked = false;
    bool profileOpened = false;
    final repo = FakeRepository(
      chats: <ChatSummary>[groupChat()],
      messages: <String, List<ChatMessage>>{'group-1': <ChatMessage>[]},
    );
    repo.businessProfiles['biz'] = const BusinessProfile(
      userId: 'biz',
      businessName: 'كوكلي',
      category: 'متجر',
      description: 'ملابس وأحذية',
      address: 'القاهرة',
      website: 'kokly.example',
      phone: '+201000000000',
    );
    const member = ChatMemberInfo(
      userId: 'biz',
      role: ChatRole.member,
      username: 'kokly',
      displayName: 'كوكلي',
      isBusiness: true,
      businessName: 'كوكلي',
      businessPhone: '+201000000000',
      isVerified: true,
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: BusinessAccountCard(
            member: member,
            repository: repo,
            blocked: false,
            onOpenProfile: () => profileOpened = true,
            onBlock: () => blocked = true,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // البيانات من الجدول وصلت للكارت (الفئة والوصف).
    expect(find.text('حساب تجاري · متجر'), findsOneWidget);
    expect(find.text('ملابس وأحذية'), findsOneWidget);
    expect(find.text('أدوات الأمان'), findsOneWidget);

    await tester.tap(find.text('ملف شخصي'));
    await tester.pumpAndSettle();
    expect(profileOpened, isTrue);

    await tester.tap(find.text('حظر'));
    await tester.pumpAndSettle();
    expect(blocked, isTrue);
  });

  group('أفاتار صف إدارة الأعضاء', () {
    setUpAll(_loadShotFonts);

    final String shotTag = Platform.environment['SHOT_TAG'] ?? 'after';

    testWidgets('قطر الأفاتار المرسوم 48', (WidgetTester tester) async {
      final ChatSummary chat = _manageGroup();
      final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);

      await tester.pumpWidget(_manageScreen(repo, chat, AppTheme.dark()));
      await tester.pumpAndSettle();

      final Finder avatars = find.byType(UserAvatar);
      expect(avatars, findsNWidgets(chat.members.length));
      for (int i = 0; i < chat.members.length; i++) {
        final Size size = tester.getSize(avatars.at(i));
        expect(
          size,
          const Size(48, 48),
          reason: 'العضو «${chat.members[i].displayName}» اترسم بقطر '
              '${size.width}×${size.height}',
        );
        expect(tester.widget<UserAvatar>(avatars.at(i)).radius, 24);
      }

      // الثابت المشترك ما اتلمسش: شاشة تغييرات الأعضاء لسه بترسم 40.
      expect(GroupInfoMetrics.avatar, 40);
    });

    Future<void> shoot(WidgetTester tester, String width, Size viewport) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ChatSummary chat = _manageGroup();
      final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
      final ThemeData base = AppTheme.dark();
      await tester.pumpWidget(_manageScreen(
        repo,
        chat,
        base.copyWith(
          textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/manage_members_avatar_${shotTag}_$width.png'),
      );
    }

    testWidgets('إدارة الأعضاء — 412 داكن', skip: !_shotFontsReady,
        (WidgetTester tester) async {
      await shoot(tester, '412', const Size(412, 892));
    });

    testWidgets('إدارة الأعضاء — 360 داكن', skip: !_shotFontsReady,
        (WidgetTester tester) async {
      await shoot(tester, '360', const Size(360, 800));
    });
  });

}

/// أعضاء مصطنعين لصفوف «إدارة الأعضاء»: مالك، أنا مشرف، وعضوين.
ChatMemberInfo _manageMember(String id, ChatRole role, String name) =>
    ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

ChatSummary _manageGroup() => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: <ChatMemberInfo>[
        _manageMember('owner', ChatRole.owner, 'سارة'),
        _manageMember('me', ChatRole.admin, 'عبدالله'),
        _manageMember('u3', ChatRole.member, 'عمر'),
        _manageMember('u4', ChatRole.member, 'هالة'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _manageScreen(FakeRepository repo, ChatSummary chat, ThemeData theme) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ManageMembersScreen(
          repository: repo,
          chat: chat,
          me: repo.me,
        ),
      ),
    );

String get _shotSdkFonts {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  final String root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _shotFontsReady =>
    File('$_shotSdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf')
        .existsSync();

Future<void> _loadShotFonts() async {
  final File iconFile = File('$_shotSdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final FontLoader icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final FontLoader roboto = FontLoader('Roboto');
  for (final String name in <String>['Regular', 'Medium', 'Bold']) {
    final File file = File('$_shotSdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  await roboto.load();
  // العربي بعيلة مستقلة: عيلة Roboto في بيئة الاختبار بترجع مربعات للنص
  // العربي، و«Noto Sans Arabic» بتشتغل زي ما هي.
  final File arabic =
      File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  if (arabic.existsSync()) {
    final FontLoader noto = FontLoader('Noto Sans Arabic');
    noto.addFont(
      Future<ByteData>.value(ByteData.view(arabic.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

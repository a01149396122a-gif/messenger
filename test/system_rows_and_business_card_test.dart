import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/domain/models/business_profile.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/business_account_card.dart';
import 'package:messenger/features/chat/group_system_text.dart';
import 'package:messenger/features/chat/manage_members_screen.dart';
import 'package:messenger/features/chat/member_changes_screen.dart';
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
}

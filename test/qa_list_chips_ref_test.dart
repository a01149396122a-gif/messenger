// مطابقة سكرين شوت المستخدم (٣٤١٥٣٧): شرائح بعدّادات + «+»، شارة غير
// المقروء تحت الوقت، دبوس تحت الوقت، ووقت بصيغة «٤:٤٦ ص» / «٢٠٢٦/١٢/١٩».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_favourites_store.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/lists_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct(
  String id,
  String uid,
  String name, {
  int unread = 0,
  DateTime? at,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: at ?? DateTime.now(),
      lastSenderId: uid,
      unreadCount: unread,
    );

ChatSummary _group(String id, String title) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 9,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        const ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'اجتماع',
      lastMessageAt: DateTime.now().subtract(const Duration(days: 5)),
      lastSenderId: 'sara',
    );

Future<FakeRepository> _pump(WidgetTester tester,
    {bool pinSara = false, DateTime? at}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: <ChatSummary>[
    _direct('c1', 'sara', 'سارة', unread: 3, at: at),
    _direct('c2', 'mona', 'منى', unread: 120),
    _group('g1', 'فريق الشغل'),
  ]);
  if (pinSara) {
    repo.chatFlags['c1'] = ChatFlags(pinnedAt: DateTime.now());
  }
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await ChatFavouritesStore.instance.load();
  });

  testWidgets('R1 الشرايط فيها المفضلة و«+»', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.textContaining('المفضلة'), findsOneWidget);
    expect(find.byKey(const Key('chat_lists_add_chip')), findsOneWidget);
  });

  testWidgets('R2 العدّاد على «غير مقروءة» و«المجموعات»',
      (WidgetTester tester) async {
    await _pump(tester);
    // ٣ + ١٢٠ = ١٢٣ → «٩٩+»
    expect(find.textContaining('غير مقروءة ٩٩+'), findsOneWidget);
    expect(find.textContaining('المجموعات ١'), findsOneWidget);
  });

  testWidgets('R3 «+» بيفتح شاشة القوائم', (WidgetTester tester) async {
    await _pump(tester);
    // السلوك اتغيّر بالتصميم: الضغطة على «+» بتفتح قائمة «قوائم إضافية»،
    // وشاشة القوائم بقت على الضغط المطوّل (`chat_list_screen.dart:2836`
    // و`2845`). التست كان بيدوس دوسة عادية ويتوقع الشاشة.
    await tester.longPress(find.byKey(const Key('chat_lists_add_chip')));
    await tester.pumpAndSettle();
    expect(find.byType(ListsSettingsScreen), findsOneWidget);
  });

  testWidgets('R4 شارة غير المقروء تحت الوقت مش على الأفاتار',
      (WidgetTester tester) async {
    await _pump(tester);
    final badge = find.text('٣');
    expect(badge, findsOneWidget);
    final badgeBox = tester.getRect(badge);
    final rowBox = tester.getRect(find.text('سارة'));
    // الشارة في العمود الشمال: أقصى يسار الصف، وتحته خط الاسم.
    expect(badgeBox.center.dx, lessThan(rowBox.center.dx),
        reason: 'الشارة على الشمال (RTL) مش جنب الاسم');
    expect(badgeBox.top, greaterThan(rowBox.top),
        reason: 'الشارة تحت مستوى الاسم (تحت الوقت)');
  });

  testWidgets('R5 الوقت النهارده ١٢ ساعة بفترة', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.textContaining(RegExp(r'[صم]$')), findsWidgets,
        reason: 'الوقت بينتهي بـ«ص» أو «م»');
  });

  testWidgets('R6 الوقت القديم تاريخ يوم/شهر/سنة', (WidgetTester tester) async {
    // قاعدة القايمة (`SmartDateAr`): النهارده = ساعة، أمس = «أمس»، آخر
    // أسبوع = اسم اليوم، وبعد كده تاريخ. اللي قبل السنة دي بياخد السنة.
    final DateTime old = DateTime(DateTime.now().year - 1, 12, 22);
    await _pump(tester, at: old);
    // الأرقام عربية-هندية زي باقي التطبيق.
    final String label = '${Ar.number(old.day)}/${Ar.number(old.month)}/'
        '${Ar.number(old.year)}';
    expect(find.text(label), findsOneWidget,
        reason: 'الأقدم من أسبوع بيتكتب يوم/شهر/سنة');
  });

  testWidgets('R8 الدبوس تحت الوقت مش جنب الاسم',
      (WidgetTester tester) async {
    await _pump(tester, pinSara: true);
    final pin = find.byIcon(Icons.push_pin_rounded);
    expect(pin, findsOneWidget);
    final pinBox = tester.getRect(pin);
    final nameBox = tester.getRect(find.text('سارة'));
    expect(pinBox.center.dx, lessThan(nameBox.center.dx),
        reason: 'الدبوس في العمود الشمال (RTL)');
    expect(pinBox.top, greaterThan(nameBox.top),
        reason: 'الدبوس تحت مستوى الاسم — تحت الوقت');
  });

  testWidgets('R7 «أضف للمفضلة» بتضيف والشريحة بتفلتر',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    // الليبل في الكود «إضافة إلى المفضلة» (`chat_list_screen.dart:887`).
    await tester.tap(find.text('إضافة إلى المفضلة'));
    await tester.pumpAndSettle();
    expect(ChatFavouritesStore.instance.contains('c1'), isTrue);
    // نقفل وضع التحديد ونفلتر على المفضلة.
    await tester.tap(find.byTooltip('إلغاء التحديد'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('المفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('منى'), findsNothing, reason: 'مش في المفضلة');
  });
}

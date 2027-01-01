import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:messenger/design/widgets/rs_avatar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// حارس أرقام قائمة الشات — كل رقم هنا مصدره APK واتساب 2.26.49.1:
/// - صف المحادثة: `res/layout/APKTOOL_RENAMED_0x7f0e0759.xml`
///   `contact_row_container` minHeight = `@dimen 0x7f070507` = 76dp،
///   `contact_selector` (عمود الأفاتار) عرضه `0x7f070937` = 80dp،
///   `conversations_row_content` paddingEnd `0x7f07093a` = 16dp،
///   `bottom_row` marginTop `0x7f070474` → `0x7f070feb` = 2dp،
///   شارة غير المقروء `conversations_row_message_count` marginStart
///   `0x7f07048b` = 4dp.
/// - نص المعاينة: `?attr 0x7f04047b` → `style 0x7f1502e0` = 15sp، من غير
///   lineHeight. اسم المحادثة: `0x7f1502e4` = 17sp. الوقت: `0x7f150643`
///   = 12sp.
/// - الأفاتار: `WDSProfilePhoto` مقاس medium، وأكتر مقاس صريح له في
///   الـlayouts هو `0x7f07005e` = 48dp.
/// - خلفية شاشة القائمة والبار: `?attr 0x7f0409d8` = خلفية الثيم =
///   `@color 0x7f060264` = #0B141A.
/// - الأكسنت (شارة غير المقروء + وقت المحادثة غير المقروءة) = #21C063
///   (واتساب ٢٠٢٦؛ كان #00A884 في الثيم القديم).

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  required String preview,
  required int minutes,
  int unread = 0,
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
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt:
          DateTime(2026, 12, 24, 2, 10).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

FakeRepository _repo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          preview: 'تمام، نتقابل الساعة ٧',
          minutes: 2,
          unread: 2,
        ),
        _direct(
          id: 'c2',
          uid: 'mona',
          name: 'منى',
          preview: 'ابعتلي الملف لما تخلص',
          minutes: 40,
        ),
      ],
    );

const double _w = 412;

Future<void> _pump(WidgetTester tester) async {
  // التست ده بيقيس ألوان **بريست واتساب الداكن** بالأرقام، فلازم يثبّته.
  // الافتراضي بقى `luxury`، ومن غير التثبيت التست بيقيس باليت تانية
  // ويقول إن الألوان غلط وهي صح.
  PaletteStore.current.value = AppPalette.waDark;
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(_w, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: ChatListScreen(
      repository: _repo(),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

/// وقت الصف: أول نص شكله وقت (ساعة أو «أمس» أو تاريخ) في الشجرة.
TextStyle? _timeStyle(WidgetTester tester) {
  // الوقت بقى بيجي مع علامة ص/م زي واتساب («٧:١٦ ص»)، فالنمط بيقبلها.
  // و`dd/mm` بياخد السنة كمان لما التاريخ في سنة تانية («٢٤/١٢/٢٠٢٦») —
  // التست ده اتكتب في ٢٠٢٦ وكان بيمشي بالصدفة؛ من أول ٢٠٢٧ التاريخ بقى
  // بسنة، فالنمط لازم يقبلها.
  final re = RegExp(
    r'^([٠-٩0-9]{1,2}:[٠-٩0-9]{2}(\s*[صم])?|أمس|'
    r'[٠-٩0-9]{1,2}/[٠-٩0-9]{1,2}(/[٠-٩0-9]{2,4})?)$',
  );
  for (final e in find.byType(Text).evaluate()) {
    final t = e.widget as Text;
    if (t.data != null && re.hasMatch(t.data!)) return t.style;
  }
  return null;
}

TextStyle? _styleOf(WidgetTester tester, String text) {
  final finder = find.text(text);
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<Text>(finder.first).style;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('صف المحادثة: ٧٦dp و٤٨ أفاتار وبداية المحتوى عند ٨٠',
      (WidgetTester tester) async {
    await _pump(tester);

    final avatar = find.byType(RsAvatar);
    expect(avatar, findsWidgets);
    final Size avatarSize = tester.getSize(avatar.first);
    expect(avatarSize.width, 48,
        reason: 'APK: عمود الأفاتار 80dp والـWDSProfilePhoto medium = 48dp');

    // بداية المحتوى بعد عمود الأفاتار: 80dp من حرف البداية.
    final Rect title = tester.getRect(find.text('سارة'));
    expect(title.right, _w - 80,
        reason: 'APK: 16dp + 48dp أفاتار + 16dp = 80dp قبل النص');
  });

  testWidgets('نصوص الصف: اسم ١٧، معاينة ١٥، وقت ١٢، من غير lineHeight',
      (WidgetTester tester) async {
    await _pump(tester);

    final title = _styleOf(tester, 'سارة');
    expect(title?.fontSize, 17, reason: 'APK style 0x7f1502e4 = 17sp');
    expect(title?.height, isNull,
        reason: 'الـAPK مابيحطش lineHeight على نص الصف');

    final preview = _styleOf(tester, 'تمام، نتقابل الساعة ٧');
    expect(preview?.fontSize, 15,
        reason: 'APK style 0x7f1502e0 (نمط single_msg_tv) = 15sp');
    expect(preview?.height, isNull);

    final time = _timeStyle(tester);
    expect(time, isNotNull, reason: 'مفيش نص وقت في الشجرة');
    expect(time?.fontSize, 12, reason: 'APK style 0x7f150643 = 12sp');
    expect(time?.height, isNull);
  });

  testWidgets('شارة غير المقروء: لون الأكسنت وهامش ٤',
      (WidgetTester tester) async {
    await _pump(tester);

    expect(AppPalette.waDark.badge, const Color(0xFF21C063),
        reason: 'الأكسنت = #21C063 (واتساب ٢٠٢٦)');

    // شارة «٢» جوه صف سارة.
    final badge = find.text('٢');
    expect(badge, findsOneWidget);
    final Container container = tester.widget<Container>(
      find.ancestor(of: badge, matching: find.byType(Container)).first,
    );
    final BoxDecoration? deco = container.decoration as BoxDecoration?;
    expect(deco?.color, const Color(0xFF21C063),
        reason: 'شارة غير المقروء بلون الأكسنت، مش primary');
    final EdgeInsetsGeometry? margin = container.margin;
    expect(margin, isNotNull);
    expect((margin as EdgeInsetsDirectional).start, 4,
        reason: 'APK: marginStart الشارة = 4dp');
  });

  testWidgets('وقت المحادثة غير المقروءة بلون الأكسنت', (WidgetTester tester) async {
    await _pump(tester);
    final time = _timeStyle(tester);
    expect(time?.color, const Color(0xFF21C063),
        reason: 'وقت غير المقروء = الأكسنت #21C063');
  });

  testWidgets('خلفية القائمة والبار = #0B1014', (WidgetTester tester) async {
    await _pump(tester);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor ?? AppTheme.dark().scaffoldBackgroundColor,
        const Color(0xFF0B1014),
        // ثيم واتساب الداكن ٢٠٢٦: #0B1014 (كان #0B141A في الثيم القديم).
        // مقاس من لقطات المستخدم على واتساب الحقيقي.
        reason: 'خلفية الشاشة = خلفية الثيم #0B1014');
  });
}

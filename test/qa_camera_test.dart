import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/camera_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// شاشة الكاميرا: تصوير → اختيار المحادثة → إرسال.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct(String id, String uid, String name) => ChatSummary(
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
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: <ChatSummary>[
    _direct('c1', 'sara', 'سارة'),
  ]);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: CameraScreen(
      repository: repo,
      me: _me,
      capture: () async => PickedMedia.fromBytes(
        name: 'photo.jpg',
        mime: 'image/jpeg',
        isImage: true,
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
      ),
      upload: (ChatSummary chat, PickedMedia media) async =>
          'chat-media/${chat.id}/photo.jpg',
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('K1 الشاشة بتبدأ بدعوة للتصوير', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('افتح الكاميرا'), findsOneWidget);
  });

  testWidgets('K2 بعد التصوير بتظهر قايمة المحادثات',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('افتح الكاميرا'));
    await tester.pumpAndSettle();
    expect(find.text('ابعت لمين؟'), findsWidgets);
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('K3 اختيار المحادثة بيبعت الرسالة', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('افتح الكاميرا'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(
      repo.calls.any((String c) => c.startsWith('sendMessage')),
      isTrue,
      reason: 'الرسالة اتبعتت للمحادثة',
    );
  });
}

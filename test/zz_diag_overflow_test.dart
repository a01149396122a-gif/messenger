@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// لقطات البحث في قائمة الشات: الحقل مفتوح، وبعد كتابة كلمة ليها نتايج.
///   flutter test test/wa_chatlist_search_shots_test.dart --update-goldens

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  String? avatar,
  required String preview,
  required int minutes,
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
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
          avatarUrl: avatar,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt:
          DateTime(2026, 12, 24, 2, 10).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
    );

FakeRepository _repo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          avatar: avatarWoman1,
          preview: 'تمام، نتقابل الساعة ٧',
          minutes: 2,
        ),
        _direct(
          id: 'c2',
          uid: 'mona',
          name: 'منى',
          avatar: avatarWoman2,
          preview: 'ابعتلي الملف لما تخلص',
          minutes: 40,
        ),
        _direct(
          id: 'c3',
          uid: 'khaled',
          name: 'خالد',
          preview: 'أبشر',
          minutes: 120,
        ),
      ],
    );

void main() {
  testWidgets('DIAG: البحث بنتايج على ٣٢٠ ومقياس ١.٣', (WidgetTester t) async {
    await shoot(t, 'diag', query: 'سارة', size: const Size(320, 700), scale: 1.3);
  });
}

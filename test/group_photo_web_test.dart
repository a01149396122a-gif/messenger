import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_photo.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// صورة المجموعة على الويب.
///
/// المنتقي على الويب بيرجّع بايتات من غير ملف محلي (`PickedMedia.fromBytes`)،
/// فـ`picked.file` بترمي `StateError('Browser media has no local file')`،
/// و`getTemporaryDirectory()` مش موجودة أصلًا. المسار كله (قص ← ضغط ← رفع)
/// كان بيقف عند أول سطر من غير أي رسالة للمستخدم.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ChatMemberInfo owner = ChatMemberInfo(
    userId: 'owner',
    role: ChatRole.owner,
    username: 'sara',
    displayName: 'سارة',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GroupPhoto.debugUpload = null;
    GroupPhoto.debugIsWeb = null;
    MediaService.debugUpload = null;
  });

  tearDown(() {
    GroupPhoto.debugUpload = null;
    GroupPhoto.debugIsWeb = null;
    MediaService.debugUpload = null;
  });

  test('بايتات المنتقي: صورة بلا ملف محلي (شكل الويب) بتتقرا', () async {
    final bytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
    final picked = PickedMedia.fromBytes(
      bytes: bytes,
      name: 'photo.jpg',
      mime: 'image/jpeg',
      isImage: true,
    );
    expect(picked.localFile, isNull);
    expect(await GroupPhoto.bytesOf(picked), bytes);
  });

  test('الرفع على الويب بيمشي بالبايتات، من غير مجلد مؤقت ولا ملف', () async {
    GroupPhoto.debugIsWeb = () => true;
    PickedMedia? uploaded;
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) async {
      uploaded = media;
      return 'chat/$chatId/$uid/group.jpg';
    };

    final repo = FakeRepository(chats: <ChatSummary>[]);
    final path = await GroupPhoto.upload(
      repository: repo,
      chatId: 'group-1',
      uid: 'me',
      jpeg: Uint8List.fromList(<int>[9, 9, 9]),
    );

    expect(path, 'chat/group-1/me/group.jpg');
    expect(uploaded, isNotNull);
    // ويب = بايتات على طول: مفيش `File` (اللي كان بيحتاج path_provider).
    expect(uploaded!.localFile, isNull);
    expect(uploaded!.bytes, isNotNull);
    expect(uploaded!.mime, 'image/jpeg');
    expect(repo.calls, contains('setChatPhoto:group-1'));
  });
}

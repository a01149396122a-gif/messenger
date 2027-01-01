import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_service.dart';

/// مرفوع وهمي: بيسجّل اللي وصله ويرجّع مسار زي السيرفر.
class _FakeUploader implements AvatarUploader {
  _FakeUploader({this.fail});

  final Object? fail;
  final List<String> uploadedUids = <String>[];
  final List<String> deleted = <String>[];
  int lastSize = 0;

  @override
  Future<String> upload({required String uid, required Uint8List jpeg}) async {
    uploadedUids.add(uid);
    lastSize = jpeg.length;
    if (fail != null) throw fail!;
    return avatarPathFor(uid);
  }

  @override
  Future<void> delete(String path) async {
    deleted.add(path);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AvatarService.debugCompressor = null;
  });
  tearDown(() {
    AvatarService.debugCompressor = null;
  });

  test('المسار: avatar/<uid>/<timestamp>.jpg', () {
    final path = avatarPathFor(
      '11111111-1111-1111-1111-111111111111',
      at: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );
    expect(path, 'avatar/11111111-1111-1111-1111-111111111111/1700000000000.jpg');
  });

  test('الضغط بينزّل الجودة لحد ما الصورة توصل تحت ٢٠٠ ك.ب', () async {
    final sizes = <int>[];
    AvatarService.debugCompressor = (bytes, size, quality) async {
      sizes.add(quality);
      // أول جودة كبيرة، وبعدها بتصغر
      return Uint8List(quality * 3000);
    };
    final service = AvatarService(uploader: _FakeUploader());
    final out = await service.compress(Uint8List(1000));
    expect(out.length, lessThanOrEqualTo(AvatarService.maxBytes));
    expect(sizes.first, 85);
  });

  test('صورة مستحيل تصغر: رفض برسالة مفهومة', () async {
    AvatarService.debugCompressor = (bytes, size, quality) async {
      return Uint8List(500000);
    };
    final service = AvatarService(uploader: _FakeUploader());
    await expectLater(
      service.compress(Uint8List(1000)),
      throwsA(isA<AvatarRejected>()),
    );
  });

  test('الرفع بيرفض الصورة الأكبر من الحد قبل أي شبكة', () async {
    final uploader = _FakeUploader();
    final service = AvatarService(uploader: uploader);
    await expectLater(
      service.upload(
        uid: 'u1',
        jpeg: Uint8List(AvatarService.maxBytes + 1),
      ),
      throwsA(isA<AvatarRejected>()),
    );
    expect(uploader.uploadedUids, isEmpty);
  });

  test('الرفع الناجح بيرجّع المسار ويحفظ نفس الحجم', () async {
    final uploader = _FakeUploader();
    final service = AvatarService(uploader: uploader);
    final jpeg = Uint8List(120 * 1024);
    final path = await service.upload(uid: 'u1', jpeg: jpeg);
    expect(path, startsWith('avatar/u1/'));
    expect(uploader.uploadedUids, <String>['u1']);
    expect(uploader.lastSize, jpeg.length);
  });

  test('رفض التخزين بيطلع كخطأ مفهوم، مش مسار ناقص', () async {
    final uploader = _FakeUploader(
      fail: const AvatarRejected('الصورة كبيرة أوي. جرّب صورة تانية أصغر.'),
    );
    final service = AvatarService(uploader: uploader);
    await expectLater(
      service.upload(
        uid: 'u1',
        jpeg: Uint8List.fromList(List<int>.filled(1024, 1)),
      ),
      throwsA(isA<AvatarRejected>()),
    );
    expect(uploader.uploadedUids, <String>['u1']);
  });

  test('الحذف بيمشي على نفس المرفوع', () async {
    final uploader = _FakeUploader();
    final service = AvatarService(uploader: uploader);
    await service.delete('avatar/u1/1.jpg');
    expect(uploader.deleted, <String>['avatar/u1/1.jpg']);
  });
}

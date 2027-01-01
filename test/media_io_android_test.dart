import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_io_android.dart';

/// قناة أندرويد للحفظ والمشاركة: الأسماء والوسائط اللي بتوصل للـKotlin.
///
/// أي غلط في اسم method أو في اسم الوسيط بيخلي الزرار يرجّع false من غير
/// أي رسالة، فبنقفلهم في اختبار.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel(AndroidMediaIo.channelName);
  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    AndroidMediaIo.debugForceAndroid = true;
  });

  tearDown(() {
    AndroidMediaIo.debugForceAndroid = false;
    messenger().setMockMethodCallHandler(channel, null);
  });

  test('الحفظ بيبعت المسار والاسم والنوع', () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });

    final bool ok = await saveMediaToDevice(
      url: null,
      filePath: '/data/user/0/com.abdullah.messenger/files/media_cache/u/photo.webp',
      fileName: 'photo.webp',
    );

    expect(ok, isTrue);
    expect(calls.single.method, 'saveMedia');
    expect(calls.single.arguments, <String, Object?>{
      'path': '/data/user/0/com.abdullah.messenger/files/media_cache/u/photo.webp',
      'name': 'photo.webp',
      'mime': 'image/webp',
    });
  });

  test('المشاركة بتبعت النص مع الملف', () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });

    final bool ok = await shareMedia(
      url: null,
      filePath: '/tmp/clip.mp4',
      fileName: 'clip.mp4',
      text: 'شوف ده',
    );

    expect(ok, isTrue);
    expect(calls.single.method, 'shareMedia');
    expect(calls.single.arguments, <String, Object?>{
      'path': '/tmp/clip.mp4',
      'name': 'clip.mp4',
      'mime': 'video/mp4',
      'text': 'شوف ده',
    });
  });

  test('مشاركة النص لوحدها بتتقص وتتبعت', () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });

    final bool ok = await shareText('  https://example.com/x  ');

    expect(ok, isTrue);
    expect(calls.single.method, 'shareText');
    expect(calls.single.arguments, <String, Object?>{'text': 'https://example.com/x'});
  });

  test('نص فاضي مش بيتبعت أصلًا', () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });

    expect(await shareText('   '), isFalse);
    expect(calls, isEmpty);
  });

  test('مسار فاضي مش بيتبعت أصلًا', () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });

    expect(
      await saveMediaToDevice(url: null, filePath: null, fileName: 'x.jpg'),
      isFalse,
    );
    expect(calls, isEmpty);
  });

  test('خطأ من القناة بيرجع false بدل ما يرمي', () async {
    messenger().setMockMethodCallHandler(channel, (MethodCall call) async {
      throw PlatformException(code: 'failed');
    });

    expect(
      await saveMediaToDevice(url: null, filePath: '/tmp/a.jpg', fileName: 'a.jpg'),
      isFalse,
    );
  });

  test('النوع بيتحدد من الامتداد', () {
    expect(mimeTypeFor('a.JPG'), 'image/jpeg');
    expect(mimeTypeFor('a.webp'), 'image/webp');
    expect(mimeTypeFor('a.mp4'), 'video/mp4');
    expect(mimeTypeFor('a.pdf'), 'application/pdf');
    expect(mimeTypeFor('a.bin'), 'application/octet-stream');
    expect(mimeTypeFor('بلا امتداد'), 'application/octet-stream');
  });
}

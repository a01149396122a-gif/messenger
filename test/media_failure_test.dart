import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PickedMedia _media({bool video = false}) => PickedMedia.fromBytes(
      bytes: Uint8List(1),
      name: video ? 'clip.mp4' : 'photo.jpg',
      mime: video ? 'video/mp4' : 'image/jpeg',
      isVideo: video,
    );

void main() {
  test('413 = رسالة الحجم، والسقف واحد (50 ميجا) للكل', () {
    final video = uploadFailureText(const MediaTooLarge(1), media: _media(video: true));
    final file = uploadFailureText(const MediaTooLarge(1), media: _media());
    expect(video, contains('50 ميجا'));
    expect(file, contains('50 ميجا'));
  });

  test('415 = النوع مش مدعوم (نص الخدمة)', () {
    const error = MediaUploadRejected('النوع ده مش مسموح في الشات. جرّب صورة أو ملف تاني.');
    expect(uploadFailureText(error), error.message);
  });

  test('403 invite_required = الحساب مش مفعّل', () {
    const error = FunctionException(status: 403, details: <String, Object>{'error': 'invite_required'});
    expect(uploadFailureText(error), 'حسابك لسه مش مفعّل.');
  });

  test('404 = الملف مش وصل للسيرفر', () {
    const error = FunctionException(status: 404, details: <String, Object>{'error': 'not_found'});
    expect(uploadFailureText(error), 'الملف مش وصل للسيرفر، جرّب تاني.');
  });

  test('مساحة التخزين خلصت = رسالة الخدمة', () {
    expect(uploadFailureText(const MediaStorageFull()), MediaStorageFull.message);
  });

  test('أي فشل تاني = الرفع فشل', () {
    expect(uploadFailureText(StateError('boom')), 'الرفع فشل، جرّب تاني.');
  });
}

// م3 (P0): مشاركة لينك موقّع على الويب = تسريب. لينك Supabase عمره ١٥
// دقيقة وبيوصل لملف خاص من برّه التطبيق، فمشاركته كبديل صامت عن «فشلت
// المشاركة» بتدّي وصول لملف مش المفروض يتشارك.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/features/chat/share_service.dart';

void main() {
  test('قرار المشاركة: نجحت = shared', () {
    expect(
      decideShareOutcome(
          supported: true, prepared: true, shared: true, cancelled: false),
      ShareOutcome.shared,
    );
  });

  test('المستخدم قفل الشيت = cancelled مش فشل', () {
    expect(
      decideShareOutcome(
          supported: true, prepared: true, shared: false, cancelled: true),
      ShareOutcome.cancelled,
    );
  });

  test('مفيش دعم أو مفيش ملف = unsupported (مفيش لينك بديل)', () {
    expect(
      decideShareOutcome(
          supported: false, prepared: true, shared: false, cancelled: false),
      ShareOutcome.unsupported,
    );
    expect(
      decideShareOutcome(
          supported: true, prepared: false, shared: false, cancelled: false),
      ShareOutcome.unsupported,
    );
  });

  test('فشل لسبب تاني = failed', () {
    expect(
      decideShareOutcome(
          supported: true, prepared: true, shared: false, cancelled: false),
      ShareOutcome.failed,
    );
  });

  test('ShareService بيشارك الملف مش اللينك، والنتيجة بتتحول لقرار', () async {
    final calls = <String?>[];
    final service = ShareService(
      share: ({required String? url, required String? filePath, required String fileName, String? text}) async {
        calls.add(filePath);
        return true;
      },
      shareTextHandler: (String text) async => true,
    );
    final outcome = await service.shareFile(
      url: 'https://example.com/signed?token=abc',
      filePath: '/tmp/photo.jpg',
      fileName: 'photo.jpg',
    );
    expect(outcome, ShareOutcome.shared);
    expect(calls, <String?>['/tmp/photo.jpg']);
  });

  test('من غير مصدر للملف: unsupported ومفيش أي نداء', () async {
    var called = false;
    final service = ShareService(
      share: ({required String? url, required String? filePath, required String fileName, String? text}) async {
        called = true;
        return true;
      },
      shareTextHandler: (String text) async => true,
    );
    final outcome =
        await service.shareFile(url: null, filePath: null, fileName: 'x.jpg');
    expect(outcome, ShareOutcome.unsupported);
    expect(called, isFalse);
  });

  test('كود الويب مافيهوش مشاركة لينك صامتة', () {
    final source = File('lib/features/chat/media_io_web.dart').readAsStringSync();
    // الـfallback القديم كان بيبني خريطة فيها 'url': url ويشاركها.
    expect(source.contains("'url': url,"), isFalse,
        reason: 'مشاركة اللينك الموقّع رجعت للكود');
  });
}

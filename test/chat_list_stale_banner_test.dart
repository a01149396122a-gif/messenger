import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ٤٠٣ على قراءة القايمة: الكاش يتعرض، **وبيقول إنه قديم**.
///
/// العيب: `_error` كان بيترسم بس لما مفيش قايمة خالص (`_error != null &&
/// chats == null`). مع كاش موجود كان الخطأ بيتخزن ومش بيظهر — قايمة ثابتة
/// مش بتتحدّث ومفيش أي إشارة.
///
/// **ليه فحص مصدر مش widget test:** شاشة القايمة بتسيب مؤقت معلّق في
/// الاختبارات (مسجّل في `manual_unread_cleared_test.dart` قبل أي تعديل
/// مني)، ومحاولة تشغيلها هنا علّقت التست ١٠٠ ثانية. فبنحرس اللي بيهم:
/// إن الشريط موجود ومتوصّل، وإن سبب ٤٠٣ مقروء.
void main() {
  final String src =
      File('lib/features/chats/chat_list_screen.dart').readAsStringSync();

  test('الخطأ بيترسم مع وجود كاش (شريط) مش بس لما القايمة فاضية', () {
    // الشريط بيتبني لما `_error != null` بغض النظر عن وجود قايمة.
    final int build = src.indexOf('Widget _buildBody(List<ChatSummary>? chats)');
    expect(build, greaterThan(0));
    final String body = src.substring(build, build + 3000);
    expect(body.contains('if (_error != null)'), isTrue,
        reason: 'الشريط لازم يترسم مع كاش موجود كمان');
    expect(body.contains('_staleBanner(context)'), isTrue);
  });

  test('سبب ٤٠٣ بيتقال بنفسه، مش «حصل خطأ»', () {
    expect(src.contains("raw.contains('permission denied')"), isTrue);
    expect(src.contains('مش مسموح بقراءة قايمة المحادثات'), isTrue);
  });

  test('سبب فشل boot_snapshot بيتسجل مش بيتبلع', () {
    expect(src.contains('[boot_snapshot] ERROR'), isTrue,
        reason: 'catch (_) كان بيخبّي سبب ٤٠٣');
  });

  test('الشريط فيه زر تحديث', () {
    final int banner = src.indexOf('Widget _staleBanner(BuildContext context)');
    expect(banner, greaterThan(0));
    final String block = src.substring(banner, banner + 1600);
    expect(block.contains("const Text('تحديث')"), isTrue);
  });
}

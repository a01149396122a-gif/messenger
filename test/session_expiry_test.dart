// test-quality: تصنيف «الجلسة ماتت» مقابل «لسه مش جاهز» — منطق حالة بحت.
//
// الفرق ده هو اللي كان بيفرق بين إعادة محاولة صح ولوب ٤٠١: التطبيق كان
// بيعيد `boot_snapshot`/`chat_list`/`my_chat_flags` كل شوية بتوكن مرفوض
// (١٥ طلب في ٤٥ ثانية)، والقايمة بتتعرض من الكاش مع بانر خطأ، ومفيش
// شاشة دخول.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/session_expiry.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(() {
    SessionExpiry.resetForTest();
    SessionExpiry.onExpired = null;
  });

  test('401 وتوكن مخزّن = جلسة ميتة', () {
    expect(
      SessionExpiry.isExpiredError(
        const PostgrestException(message: 'permission denied', code: '401'),
        hasSession: true,
      ),
      isTrue,
    );
  });

  test('توكن منتهي (PGRST301) = جلسة ميتة', () {
    expect(
      SessionExpiry.isExpiredError(
        const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
        hasSession: true,
      ),
      isTrue,
    );
  });

  test('401 من غير توكن مخزّن = لسه بيدخل، مش جلسة ميتة', () {
    expect(
      SessionExpiry.isExpiredError(
        const PostgrestException(message: 'permission denied', code: '401'),
        hasSession: false,
      ),
      isFalse,
    );
  });

  test('42501 (anon قبل تحميل التوكن) مش جلسة ميتة', () {
    expect(
      SessionExpiry.isExpiredError(
        const PostgrestException(message: 'permission denied', code: '42501'),
        hasSession: true,
      ),
      isFalse,
    );
  });

  test('مفيش نت مش جلسة ميتة', () {
    expect(
      SessionExpiry.isExpiredError(
        const SocketException('connection refused'),
        hasSession: true,
      ),
      isFalse,
    );
  });

  test('التبليغ مرة واحدة بس مهما كترت الطلبات الفاشلة', () {
    int calls = 0;
    SessionExpiry.onExpired = () => calls++;
    const PostgrestException expired =
        PostgrestException(message: 'JWT expired', code: '401');

    expect(SessionExpiry.reportIfExpired(expired, hasSession: true), isTrue);
    expect(SessionExpiry.reportIfExpired(expired, hasSession: true), isTrue);
    expect(SessionExpiry.reportIfExpired(expired, hasSession: true), isTrue);

    expect(calls, 1, reason: 'خروج واحد، مش واحد لكل طلب');
    expect(SessionExpiry.isDead, isTrue);
  });

  test('جلسة جديدة بترجّع العلم لأصله', () {
    SessionExpiry.reportIfExpired(
      const PostgrestException(message: 'JWT expired', code: '401'),
      hasSession: true,
    );
    expect(SessionExpiry.isDead, isTrue);
    SessionExpiry.reset();
    expect(SessionExpiry.isDead, isFalse);
  });
}

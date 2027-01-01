import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/read_cursor.dart';

/// last_read_seq بيتقدّم على أول جزء متصل من الرسايل اللي المستخدم بعتها
/// أو شافها. أول فتحة بتوقف العدّاد، وأي رسالة من المستخدم نفسه ما
/// تتحسبش «غير مقروءة» أبدًا.
void main() {
  test('إرسال أوفلاين ورسالة واردة في نفس اللحظة: الرقم بيقف عند رسالتي أنا', () {
    final cursor = ReadCursor(current: 5);
    // وصلت رسالة من الطرف التاني (٧) واتحمّلت، بس ما ظهرتش للمستخدم،
    // وأنا بعت رسالة أوفلاين واتأكدت برقم ٦.
    cursor.sentByMe(6);

    expect(cursor.target, 6);
    expect(cursor.target, isNot(7));
  });

  test('رسالة الطرف التاني نزلت قبل ما رسالتي تتقبل: الفتحة بتوقف الرقم', () {
    // الحالة اللي main طلبها: رسالة الطرف التاني رقم ٢ نزلت قبل ما رسالتي
    // تتقبل برقم ٣. الرقم ما بيعدّيهاش: ٢ ما اتقريتش.
    final cursor = ReadCursor(current: 1);
    cursor.sentByMe(3);

    expect(cursor.target, 1);
    expect(cursor.target, lessThan(2));
  });

  test('الفتحة بتوقف العدّاد لحد ما تتقفل', () {
    final cursor = ReadCursor(current: 1);
    cursor.sentByMe(3);
    cursor.saw(4);
    // ٢ لسه فتحة: الرقم واقف عند ١ حتى لو ٣ و٤ معروفين.
    expect(cursor.target, 1);

    // المستخدم شاف ٢ (بقى الجزء متصل ١→٤).
    cursor.saw(2);
    expect(cursor.target, 4);
  });

  test('رسالتي أنا ما تتحسبش غير مقروءة', () {
    final cursor = ReadCursor(current: 5);
    cursor.sentByMe(6);
    const chatSeq = 6; // آخر رسالة في الشات هي رسالتي أنا
    expect(chatSeq - cursor.target, 0);
  });

  test('لما المستخدم يشوف الرسالة الواردة، الرقم يتقدّم لها', () {
    final cursor = ReadCursor(current: 5);
    cursor.sentByMe(6);
    cursor.saw(7);
    expect(cursor.target, 7);
  });

  test('واقف في آخر الشات: كل اللي لحد آخر رسالة ظاهر', () {
    final cursor = ReadCursor(current: 3);
    cursor.sawUpTo(9);
    expect(cursor.target, 9);
  });

  test('الرقم ما بيرجعش لورا', () {
    final cursor = ReadCursor(current: 5);
    cursor.sentByMe(6);
    cursor.saw(3);
    expect(cursor.target, 6);
    cursor.sawUpTo(9);
    expect(cursor.target, 9);
    cursor.sentByMe(4);
    expect(cursor.target, 9);
  });

  test('الرقم اللي السيرفر قبله بيبقى الأساس وبيفضّي اللي تحته', () {
    final cursor = ReadCursor(current: 12);
    expect(cursor.target, 12);
    cursor.sawUpTo(15);
    cursor.committed(15);
    expect(cursor.target, 15);
    cursor.committed(14);
    expect(cursor.target, 15);
    expect(cursor.hasGap, isFalse);
  });

  test('رسالة واردة اتحمّلت بس ما ظهرتش: مش قراءة', () {
    // المستخدم سايب الشات أو واقف فوق: الرسايل الجديدة اتحمّلت بس عمرها
    // ما ظهرت، فمفيش saw() عليها.
    final cursor = ReadCursor(current: 20);
    expect(cursor.target, 20);
  });
}

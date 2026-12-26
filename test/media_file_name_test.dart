import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_file_name.dart';

/// اسم الملف اللي بيتحفظ/بيتشارك: اسم التخزين العشوائي كان هو اللي بيظهر
/// للمستخدم (`1798316838899_0_gnp1re2z44.png`).
void main() {
  const String serverPath = 'chat/1798316838899_0_gnp1re2z44.png';

  test('الاسم الأصلي اللي اتبعت مع الرسالة هو الأولوية', () {
    expect(
      mediaFileNameFor(
        path: serverPath,
        attachmentName: 'صورة الشغل.png',
      ),
      'صورة الشغل.png',
    );
  });

  test('من غير اسم: تعليق الصورة بيبقى الاسم', () {
    expect(
      mediaFileNameFor(path: serverPath, caption: 'غروب النيل'),
      'غروب النيل.png',
    );
  });

  test('ولا اسم ولا تعليق: اسم التخزين زي ما هو', () {
    expect(mediaFileNameFor(path: serverPath), '1798316838899_0_gnp1re2z44.png');
  });

  test('الامتداد بيتضاف لو الاسم من غير امتداد', () {
    expect(
      mediaFileNameFor(path: serverPath, attachmentName: 'تقرير'),
      'تقرير.png',
    );
  });

  test('المحارف الممنوعة في أسماء الملفات بتتشال', () {
    expect(
      mediaFileNameFor(path: serverPath, attachmentName: 'a/b:c*d?.png'),
      'a b c d .png',
    );
  });
}

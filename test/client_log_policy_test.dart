// سجلات الأخطاء: الأخطاء بس تطلع للسيرفر، وكل صف يقول نسخته ومستواه.
//
// الجدول كان بيتبعت فيه النجاح كمان (٥٤٠ سطر نجاح + ٢٤٦ سطر صفحات مقابل
// ٤١٤ خطأ حقيقي في ٢٤ ساعة)، و`app_build` كان دايمًا صفر فمفيش ربط بنسخة.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_version.dart';
import 'package:messenger/data/client_log_policy.dart';

void main() {
  test('أسطر النجاح ما بتطلعش للسيرفر، والأخطاء بتطلع', () {
    expect(ClientLogPolicy.shouldUpload(isError: false, releaseMode: false),
        isFalse,
        reason: 'سطر نجاح زي «chat_list rows=50» مش عطل');
    expect(ClientLogPolicy.shouldUpload(isError: true, releaseMode: false),
        isTrue);
  });

  test('في release الأخطاء بتطلع كمان', () {
    // كان `false` وده اللي خلّى الجدول ميّت: آخر صف ٢٧ ديسمبر من بيلد ٢٧٦.
    expect(ClientLogPolicy.shouldUpload(isError: true, releaseMode: true),
        isTrue,
        reason: 'النسخة اللي الناس بتستخدمها هي اللي محتاجين أخطاءها');
    expect(ClientLogPolicy.shouldUpload(isError: false, releaseMode: true),
        isFalse);
  });

  test('الصف فيه المستوى ورقم البناء والاسم الصح', () {
    final Map<String, dynamic> row = ClientLogPolicy.row(
      message: 'chat_list ERROR code=42703 display_name does not exist',
      screen: 'chat_list',
      build: 286,
      isError: true,
      userId: 'u1',
    );
    expect(row['level'], 'error');
    expect(row['app_build'], 286,
        reason: 'رقم البناء لازم يكون النسخة الحقيقية مش صفر');
    expect(row['screen_name'], 'chat_list',
        reason: 'التصنيف من العملية اللي فشلت، مش mark_read');
    expect(row['user_id'], 'u1');

    final Map<String, dynamic> info = ClientLogPolicy.row(
      message: 'x',
      screen: 'statuses_read',
      build: 286,
      isError: false,
    );
    expect(info['level'], 'info');
  });

  test('رقم البناء بيرجع قيمة معروفة حتى قبل القراءة من الحزمة', () {
    // في الاختبارات مفيش حزمة، فبيرجع اللي اتمرر وقت البناء (صفر) — المهم
    // إنه مش بيرمي وإنه int.
    expect(AppVersion.buildNumber, isA<int>());
  });
}

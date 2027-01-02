

/// سياسة الكتابة في `client_error_logs`.
///
/// الجدول ده اتعمله عشان يلقط الأعطال، وبقى بيتبعت فيه كل حاجة: في ٢٤ ساعة
/// كان فيه ١٢١٢ صف، منهم ٥٤٠ سطر نجاح (`statuses rows=…`،
/// `mark_read chat=…`) و٢٤٦ سطر صفحات (`chat_list rows=50 offset=0`) مقابل
/// ٤١٤ خطأ حقيقي. يعني العيب الحقيقي ضاع وسط ضوضاء ٧٨٦ صف.
///
/// القاعدة: **الأخطاء بس تطلع للسيرفر**، وكل صف بيقول مستواه (`level`) عشان
/// لو احتجنا لوج تفصيلي بعدين يبقى مفصول ومتفلتر. الأخطاء بتطلع في release
/// كمان — النسخة اللي الناس بتستخدمها هي اللي محتاجين نشوف أخطاءها.
class ClientLogPolicy {
  const ClientLogPolicy._();

  /// هل السطر ده يستاهل يطلع للسيرفر؟
  ///
  /// **الأخطاء بتطلع في release كمان.** الشرط القديم كان `isError &&
  /// !releaseMode`، ومعناه إن النسخة اللي الناس بتستخدمها مالهاش أي سطر
  /// في الجدول: آخر صف وصل ٢٧ ديسمبر من بيلد ٢٧٦. يعني «التطبيق بيقع» كان
  /// بيحصل من غير أي أثر نقدر نقراه.
  ///
  /// الضوضاء اللي خافت منها السياسة الأصلية كانت أسطر **نجاح**؛ منعها
  /// شغال زي ما هو (لازم `isError`). اللي اتشال هو منع الأخطاء نفسها.
  /// الحساب (نفس الرسالة مرتين في الجلسة، وسقف ٤٠ سطر) في `DbErrorSink`،
  /// عشان هنا الدالة ساكنة وما فيهاش حالة.
  static bool shouldUpload({required bool isError, bool? releaseMode}) =>
      isError;

  /// صف `client_error_logs` للسطر ده.
  static Map<String, dynamic> row({
    required String message,
    required String screen,
    required int build,
    required bool isError,
    String? userId,
  }) =>
      <String, dynamic>{
        'user_id': userId,
        // رقم البناء من الحزمة نفسها. كان `int.fromEnvironment('APP_BUILD')`
        // من غير `--dart-define`، فكل صف في الإنتاج كان بيقول `app_build: 0`
        // — يعني مفيش طريقة تربط خطأ بنسخة.
        'app_build': build,
        'screen_name': screen,
        'level': isError ? 'error' : 'info',
        'error_message': message.length > 3900
            ? message.substring(0, 3900)
            : message,
      };
}

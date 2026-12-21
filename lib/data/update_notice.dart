import 'package:flutter/foundation.dart';

import 'app_update.dart';

/// مكان مشترك بين بوابة التحديث وشاشة المحادثات.
///
/// البوابة بتحط النسخة المتاحة هنا، وقايمة المحادثات بتعرض شريط هادي لو
/// فيه حاجة. الإشعار مش نافذة بتقفل التطبيق: بيتقفل من نفسه ومنرجعش
/// نعرضه لنفس النسخة غير بعد ٣ أيام (لو المستخدم أجّل).
class UpdateNotice {
  UpdateNotice._();

  static final ValueNotifier<AppUpdate?> available =
      ValueNotifier<AppUpdate?>(null);

  static void set(AppUpdate? update) => available.value = update;

  static void clear() => available.value = null;
}

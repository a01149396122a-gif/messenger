import 'package:flutter/foundation.dart';

import '../core/settings/app_settings_store.dart';
import '../domain/models/privacy_settings.dart';

/// آخر إعداد «آخر ظهور» بتاعي، محفوظ محليًا.
///
/// **ليه؟** السيرفر بيفلتر آخر ظهور كل واحد حسب إعداده هو
/// (`can_see_profile_field` في patch_119)، يعني اللي مخبّي آخر ظهوره لسه
/// بيشوف آخر ظهور الناس التانية. واتساب بيعمل العكس: إخفاء آخر ظهورك
/// بيخفي آخر ظهور غيرك كمان (تبادل). الفلتر ده بيقفل الاتجاه التاني في
/// العميل، من غير ما نلمس سياسة السيرفر.
///
/// القيمة بتتحدّث كل مرة إعدادات الخصوصية بتتحمّل أو بتتحفظ، فبتفضل مطابقة
/// للي المستخدم شايفه في شاشة الخصوصية. قبل أول تحميل القيمة `null`
/// (مش معروف) وبنعرض زي الأول — السيرفر لسه بيفلتر اللي مش من حقي أشوفه.
class PrivacyPresenceCache {
  PrivacyPresenceCache._();

  static final PrivacyPresenceCache instance = PrivacyPresenceCache._();

  /// آخر ظهور بتاعي: everyone / contacts / nobody. `null` = لسه ما اتحمّلش.
  final ValueNotifier<PrivacyScope?> myLastSeen =
      ValueNotifier<PrivacyScope?>(null);

  /// بيتنادى من أي مكان بيحمّل أو بيحفظ إعدادات الخصوصية.
  ///
  /// **المصدر الوحيد للظهور:** بيحدّث [AppSettingsStore.presenceVisible]
  /// كمان، فاللي بيسأل «هل نعلن حضورنا؟» (زي `ChatPresenceChannel`) بياخد
  /// نفس قرار شاشة الخصوصية، مش إعداد تاني.
  void updateFrom(PrivacySettings settings) {
    myLastSeen.value = settings.lastSeen;
    AppSettingsStore.instance.presenceVisible.value =
        settings.lastSeen != PrivacyScope.nobody;
  }

  /// أنا مخبّي آخر ظهوري → مش من حقي أشوف آخر ظهور حد تاني.
  bool get hidesOthersPresence => myLastSeen.value == PrivacyScope.nobody;

  /// للاختبارات: ترجع للحالة «مش معروف» (والظهور بيرجع للافتراضي الآمن).
  void reset() {
    myLastSeen.value = null;
    AppSettingsStore.instance.presenceVisible.value =
        AppSettingsStore.defaultPresenceVisible;
  }
}

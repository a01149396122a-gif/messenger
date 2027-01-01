import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// أنواع الإشعارات اللي ليها شكل مستقل.
enum NotificationKind { message, group, call, status }

extension NotificationKindAlerts on NotificationKind {
  /// النوع ده ليه مسار تسليم إشعار حقيقي في البناء ده؟
  ///
  /// الرسايل والمجموعات بس هما اللي بيمشوا على مسار العرض
  /// (`NotificationService._show`). المكالمات بتظهر من CallKit، والحالات
  /// مالهاش مسار خالص — فمفيش حاجة «مقفول» يقفلها فيهم.
  bool get hasDeliveryPath =>
      this == NotificationKind.message || this == NotificationKind.group;

  /// الاختيارات المعروضة للنوع في صفحة الإشعارات.
  ///
  /// «مقفول» بيتعرض على الأنواع اللي ليها مسار تسليم بس: صف بيعرض اختيار
  /// مش بينفّذ حاجة بيوعد المستخدم بحاجة مش صحيحة، وده أسوأ من إن الاختيار
  /// مايكونش موجود.
  List<NotificationAlert> get alertOptions {
    if (hasDeliveryPath) return NotificationAlert.values;
    return NotificationAlert.values
        .where((NotificationAlert alert) => alert.delivers)
        .toList(growable: false);
  }
}

/// شكل التنبيه لنوع إشعار: بيحدد الصوت والاهتزاز والظهور.
enum NotificationAlert {
  /// صوت + اهتزاز + نافذة فوق الشاشة.
  loud,

  /// بيظهر زي أي إشعار، من غير صوت ولا اهتزاز.
  silent,

  /// باهت: بيوصل الدرج بس من غير نافذة فوق الشاشة.
  faded,

  /// مقفول: النوع ده مابيعملش إشعار خالص — لا صوت، ولا اهتزاز، ولا ظهور
  /// في الدرج.
  ///
  /// «صامت» كان لسه بيسلّم الإشعار، فمكانش ينفع تقفل نوع لوحده من غير ما
  /// تقفل الإشعارات كلها.
  off,
}

extension NotificationAlertText on NotificationAlert {
  String get label => switch (this) {
        NotificationAlert.loud => 'صوت واهتزاز',
        NotificationAlert.silent => 'صامت',
        NotificationAlert.faded => 'باهت',
        NotificationAlert.off => 'مقفول',
      };

  String get description => switch (this) {
        NotificationAlert.loud => 'صوت واهتزاز ونافذة فوق الشاشة',
        NotificationAlert.silent => 'بيظهر في الدرج من غير صوت ولا اهتزاز',
        NotificationAlert.faded => 'بيوصل الدرج بس، من غير نافذة فوق الشاشة',
        NotificationAlert.off => 'مفيش إشعار خالص من النوع ده',
      };

  bool get playsSound => this == NotificationAlert.loud;
  bool get vibrates => this == NotificationAlert.loud;

  /// النوع ده لسه بيسلّم إشعار؟ «مقفول» هو الوحيد اللي لأ.
  bool get delivers => this != NotificationAlert.off;

  /// القناة اللي بتفرض الشكل على أندرويد ٨+ (الصوت والاهتزاز من القناة).
  String? get androidChannel => switch (this) {
        NotificationAlert.loud => null, // بتتحدد من إعدادات النغمة/الاهتزاز
        NotificationAlert.silent => 'messages_silent_v1',
        NotificationAlert.faded => 'messages_quiet_v1',
        // مقفول: مفيش عرض أصلًا، فمفيش قناة محتاجة تتعمل.
        NotificationAlert.off => null,
      };
}

/// إعداد «شكل الإشعار» لكل نوع، محفوظ على الجهاز.
///
/// نفس نمط باقي الإعدادات: `ValueNotifier` للقراءة الفورية + `SharedPreferences`
/// للحفظ. لو الحفظ فشل، الاختيار بيسري على الجلسة دي بس (مش بيرمي استثناء
/// على الشاشة).
class NotificationAlertStore {
  NotificationAlertStore._();

  static final NotificationAlertStore instance = NotificationAlertStore._();

  static String keyFor(NotificationKind kind) => 'notif.alert.${kind.name}';

  /// كل نوع بيبدأ «صوت واهتزاز» — نفس سلوك التطبيق قبل الإعداد ده.
  final Map<NotificationKind, ValueNotifier<NotificationAlert>> alerts =
      <NotificationKind, ValueNotifier<NotificationAlert>>{
    for (final NotificationKind kind in NotificationKind.values)
      kind: ValueNotifier<NotificationAlert>(NotificationAlert.loud),
  };

  ValueNotifier<NotificationAlert> of(NotificationKind kind) => alerts[kind]!;

  NotificationAlert valueOf(NotificationKind kind) => of(kind).value;

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      for (final NotificationKind kind in NotificationKind.values) {
        of(kind).value = parse(prefs.getString(keyFor(kind)));
      }
    } catch (_) {
      // مفيش تخزين: كل نوع على الافتراضي.
    }
  }

  Future<void> set(NotificationKind kind, NotificationAlert alert) async {
    of(kind).value = alert;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(keyFor(kind), alert.name);
    } catch (_) {
      // الاختيار شغال في الجلسة دي بس.
    }
  }

  static NotificationAlert parse(String? raw) {
    for (final NotificationAlert alert in NotificationAlert.values) {
      if (alert.name == raw) return alert;
    }
    return NotificationAlert.loud;
  }

  @visibleForTesting
  void reset() {
    _loaded = false;
    for (final NotificationKind kind in NotificationKind.values) {
      of(kind).value = NotificationAlert.loud;
    }
  }
}

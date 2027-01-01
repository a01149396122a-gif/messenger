import 'package:flutter/foundation.dart';

import '../native_notification_bridge.dart';
import 'notification_presenter.dart';

/// بيختار الباك-إند مرة واحدة لكل عرض، ويضمن إن الرجوع للمكتبة بيحصل في
/// الحالة الوحيدة اللي مضمونة: إن الأصلي ماعرضش.
///
/// الراية بتتقرا من `SharedPreferences` الأصلية عن طريق الجسر، مش من
/// `shared_preferences` بتاعة الدارت: الواجهة والـisolate الخلفي بتاع FCM
/// عندهم ذاكرتين مختلفتين، والقيمة لازم تكون واحدة في الاتنين.
final class NotificationPresenterSelector {
  NotificationPresenterSelector({
    required this.native,
    required this.legacy,
    required this.bridge,
  });

  final NotificationPresenter native;
  final NotificationPresenter legacy;
  final NativeNotificationBridge bridge;

  /// فشلين ورا بعض من غير عرض = الجسر مش شغال على الجهاز ده.
  ///
  /// ليه ٢ مش ١: أول عرض بعد ما العملية تصحى ممكن يخسر سباق مع تسجيل
  /// القنوات، والفشل الواحد مش دليل. اتنين ورا بعض (ومفيش عرض ناجح بينهم)
  /// دليل كافي، وساعتها الأفضل نرجع للمكتبة بدل ما كل رسالة تتحاول وتفشل.
  static const int rollbackAfterFailures = 2;

  /// عدّاد الفشل المتتالي على المسار الأصلي (بيتصفّر بأي عرض ناجح).
  int _nativeFailures = 0;

  /// آخر باك-إند اتقرا في [readActiveBackend] — للمختبارات والتشخيص.
  @visibleForTesting
  NotificationBackend? lastRead;

  Future<NotificationBackend> readActiveBackend() async {
    try {
      final String raw = await bridge.getNotificationBackend();
      final NotificationBackend backend =
          raw == 'native' ? NotificationBackend.native : NotificationBackend.legacy;
      lastRead = backend;
      return backend;
    } catch (e) {
      // الجسر مش متاح: نفشل مقفولين على المسار القديم. الأصلي ماتناداش
      // أصلًا، فمفيش خطر تكرار.
      debugPrint('[NotifSelector] flag read failed, using legacy: $e');
      lastRead = NotificationBackend.legacy;
      return NotificationBackend.legacy;
    }
  }

  /// Changes the backend for future displays. Both paths use the same Android
  /// tags/IDs, so a new message replaces the previous backend's chat card.
  Future<void> setBackend(NotificationBackend next) async {
    final bool saved = await bridge.setNotificationBackend(
      next == NotificationBackend.native ? 'native' : 'legacy',
    );
    if (!saved) throw StateError('Could not save notification backend');
  }

  /// بيحوّل التنصيب ده للمسار الأصلي **مرة واحدة**.
  ///
  /// الشرط اللي بيخليها مرة واحدة: `hasBackendChoice()` بتسأل هل حد كتب
  /// الراية قبل كده — مش هل قيمتها إيه. من غير الفرق ده، كل فتحة للتطبيق
  /// كانت هترجّع جهاز اترجع للمكتبة (فشل على جهازه، أو اختيار مستخدم)
  /// للأصلي تاني، والرجوع يبقى بلا معنى.
  ///
  /// بترجّع true لو حوّلت في النداء ده.
  Future<bool> adoptNativeOnce() async {
    if (await bridge.hasBackendChoice()) return false;
    try {
      await setBackend(NotificationBackend.native);
      debugPrint('[NotifSelector] adopted native notification backend');
      return true;
    } catch (e) {
      // ماقدرناش نكتب الراية: نفضل على القديم، والمسار ده شغال.
      debugPrint('[NotifSelector] could not adopt native backend: $e');
      return false;
    }
  }

  /// [countFailures] بيتحط false للمعاينة: معاينة فاشلة مش دليل إن المسار
  /// الأصلي بايظ، ومش صح إنها ترجّع جهاز كامل للمكتبة.
  Future<PresentOutcome> presentMessage(
    MessageNotificationPayload payload, {
    bool countFailures = true,
  }) async {
    final NotificationBackend active = await readActiveBackend();
    if (active == NotificationBackend.legacy) {
      return legacy.showMessage(payload);
    }

    final PresentOutcome nativeOutcome = await native.showMessage(payload);
    if (nativeOutcome.canFallback) {
      // الحالة دي بس مضمونة: Kotlin قال إن notify ماتناداش.
      debugPrint(
        '[NotifSelector] native failedNoDisplay (${nativeOutcome.reason}); '
        'falling back to legacy',
      );
      if (countFailures) await _noteNativeFailure(nativeOutcome.reason);
      return legacy.showMessage(payload);
    }
    if (countFailures) {
      if (nativeOutcome.isSettled) {
        _nativeFailures = 0;
      } else if (nativeOutcome.kind == PresentOutcomeKind.failedAmbiguous) {
        // «مش عارفين إذا اتعرض» مش سبب للرجوع للمكتبة في الرسالة دي (تكرار)،
        // بس لو اتكرر يبقى الجسر عالق: بنرجع للمكتبة للرسايل الجاية.
        await _noteNativeFailure(nativeOutcome.reason);
      }
    }
    return nativeOutcome;
  }

  Future<void> _noteNativeFailure(String? reason) async {
    _nativeFailures++;
    if (_nativeFailures < rollbackAfterFailures) return;
    _nativeFailures = 0;
    debugPrint(
      '[NotifSelector] native failed $rollbackAfterFailures times in a row '
      '($reason); rolling back to legacy',
    );
    try {
      await setBackend(NotificationBackend.legacy);
    } catch (e) {
      // ماقدرناش نكتب الراية: كل عرض لسه بيجرّب الأصلي وبيرجع للمكتبة،
      // يعني المستخدم مش بيخسر إشعار، بس بنحاول تاني في العرض الجاي.
      debugPrint('[NotifSelector] rollback could not be saved: $e');
    }
  }

  Future<PresentOutcome> presentDigest(DigestSummaryPayload payload) async {
    final NotificationBackend active = await readActiveBackend();
    if (active == NotificationBackend.legacy) {
      return legacy.showDigest(payload);
    }
    // الملخّص على المسار الأصلي بيتعمل جوه Kotlin بعد كل عرض.
    return native.showDigest(payload);
  }
}

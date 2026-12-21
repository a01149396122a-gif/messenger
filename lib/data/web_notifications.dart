import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// إشعارات المتصفح من غير أي بلجن: Notification API + عنوان التبويب.
///
/// ليه مش FCM؟ FCM على الويب محتاج Web app في Firebase وVAPID key،
/// ومشروع Firebase الحالي فيه تطبيق أندرويد بس. الإشعار هنا بيطلع من
/// التطبيق نفسه وهو شغال — ولو التبويب في الخلفية — وبيفضل شغال من غير
/// أي إعدادات زيادة.

/// هل المتصفح فيه Notification API؟
bool get supported {
  try {
    return web.window.has('Notification');
  } catch (_) {
    return false;
  }
}

/// حالة الإذن: granted / denied / default (لسه ما اتسألش) / unsupported.
String get permission {
  if (!supported) return 'unsupported';
  try {
    final ctor = web.window.getProperty<JSObject>('Notification'.toJS);
    // JSString مش String: بنحوّل بنفسنا (نفس نمط platform_view_slot_web).
    return ctor.getProperty<JSString?>('permission'.toJS)?.toDart ?? 'default';
  } catch (_) {
    return 'default';
  }
}

/// طلب الإذن. بيرجّع الحالة اللي اتقررت — الرفض مش خطأ.
Future<String> requestPermission() async {
  if (!supported) return 'unsupported';
  try {
    final ctor = web.window.getProperty<JSFunction>('Notification'.toJS);
    final result = ctor.callMethod<JSAny?>('requestPermission'.toJS);
    if (result.isA<JSPromise>()) {
      await (result as JSPromise).toDart;
    }
  } catch (_) {
    // المتصفح رفض يعرض الحوار: بنقرا الحالة زي ما هي.
  }
  return permission;
}

/// إشعار نظام واحد. `tag` ثابت لكل محادثة عشان إشعارين لنفس المحادثة
/// يستبدلوا بعض بدل ما يتكدسوا (نفس سلوك أندرويد).
bool show({
  required String title,
  required String body,
  String? tag,
  void Function()? onClick,
}) {
  if (permission != 'granted') return false;
  try {
    final ctor = web.window.getProperty<JSFunction>('Notification'.toJS);
    final options = <String, Object?>{
      'body': body,
      'tag': tag ?? '',
      'dir': 'rtl',
      'lang': 'ar',
      'icon': 'icons/Icon-192.png',
    }.jsify();
    final notification = ctor.callAsConstructor<JSObject>(title.toJS, options);
    if (onClick != null) {
      notification.setProperty('onclick'.toJS, (() {
        onClick();
      }).toJS);
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// عنوان التبويب — عدّاد الرسايل اللي المستخدم ما قراهاش.
void setTitle(String title) {
  try {
    web.document.title = title;
  } catch (_) {
    // مفيش document (اختبار/بيئة غريبة): مفيش حاجة تتعمل.
  }
}

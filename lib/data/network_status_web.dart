import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// نسخة المتصفح: `navigator.onLine` + أحداث `online`/`offline`.
///
/// دي الحاجة الوحيدة اللي بتقول لنا فورًا إن النت رجع. من غيرها الرسالة
/// المستنية كانت بتفضل في الطابور لحد ما حد يفتح الشات تاني.
void start(void Function(bool online) onChange, void Function() onRecheck) {
  onChange(web.window.navigator.onLine);
  web.window.addEventListener(
    'online',
    ((web.Event _) => onChange(true)).toJS,
  );
  web.window.addEventListener(
    'offline',
    ((web.Event _) => onChange(false)).toJS,
  );
  // رجوع التاب للظهور: بنعيد قراءة الحالة بدل ما نفضل على حدث `offline`
  // قديم. كروم مش بيبعت `online` كل مرة النت يرجع (بروكسي، شبكة بتتقفل
  // وتفتح، تاب كان نايم)، وكان الشريط بيفضل «مفيش نت» والطابور واقف.
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) {
      if (web.document.visibilityState == 'visible') onRecheck();
    }).toJS,
  );
}

/// الحالة من المتصفح نفسه. على الويب مفيش داعي لطلب شبكة: `navigator.onLine`
/// هو المرجع، والفحص هنا إعادة قراءة (مش قيمة محفوظة).
Future<bool> probe() async => web.window.navigator.onLine;

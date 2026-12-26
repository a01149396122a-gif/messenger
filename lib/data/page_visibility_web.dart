import 'package:web/web.dart' as web;

/// الصفحة (التاب) مخفية دلوقتي؟
///
/// `document.visibilityState` هو الحقيقة في المتصفح. اعتمدنا قبل كده على
/// `AppLifecycleState` لوحده، واتقاس إن سؤال المكالمة الواردة فضل شغال
/// كل ٤ ثواني والتاب في الخلفية — يعني الإشارة دي مش مضمونة توصّل.
/// السؤال ده بيضرب `call_sessions` على السيرفر، فالتأكد من المتصفح نفسه
/// أرخص من الاعتماد على إشارة مش مضمونة.
bool get pageHidden => web.document.visibilityState == 'hidden';

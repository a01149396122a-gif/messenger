/// كاش المتصفح (Cache Storage) اللي الـservice worker بيملاه.
///
/// على الموبايل مفيش حاجة اسمها كاش متصفح — النسخة [browser_cache_stub]
/// بترجّع صفر وبتعمل لا حاجة، والكاش الحقيقي هناك هو [MediaCache] على
/// القرص. على الويب العكس: مفيش ملفات محلية، فالكاش كله جوه المتصفح.
library;

export 'browser_cache_stub.dart'
    if (dart.library.js_interop) 'browser_cache_web.dart';

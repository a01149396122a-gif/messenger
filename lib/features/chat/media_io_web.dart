import 'dart:async';

import 'share_service.dart';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:js_interop_unsafe';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../../data/media_cache.dart';
import '../../core/timeouts.dart';

/// الويب: تنزيل الصورة.
///
/// `a.download` بيتجاهله المتصفح للينكات اللي على أصل تاني (لينك Supabase
/// الموقّع)، والضغط كان بيعمل تنقّل والعارض بيتقفل من غير ما ينزل حاجة.
/// الحل: بنجيب البايتس ونعمل `blob:` URL على نفس الأصل — ده بيتحمّل فعلًا.
/// مهلة تنزيل على الويب. من غيرها طلب معلّق = العارض بيلف للأبد
/// والمستخدم مش عارف إذا كان بينزّل ولا لأ.
const Duration _downloadTimeout = Timeouts.download;

/// سقف حجم التنزيل: فيديو كبير كان بيتجمّع في رام التاب لحد ما المتصفح
/// يقع. ١٢٠ ميجا أكبر من أي ميديا في الشات.
const int _maxDownloadBytes = 120 * 1024 * 1024;

Future<Uint8List?> _fetchBytes(String url) async {
  try {
    final response =
        await http.get(Uri.parse(url)).timeout(_downloadTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    if (response.bodyBytes.length > _maxDownloadBytes) return null;
    return response.bodyBytes;
  } catch (_) {
    return null;
  }
}

/// فتح الميديا في تاب جديد — مسار بديل للتنزيل.
///
/// ليه: التنزيل على الويب بيعمل `fetch` للّينك الموقّع الأول عشان يبني
/// blob. لو الـfetch فشل (CORS، تحويل، ملف أكبر من السقف) مفيش أي محاولة
/// تنزيل خالص — والمستخدم كان بياخد توست بيقول «افتحها في تاب جديد»
/// ومفيش في الواجهة حاجة اسمها كده. ده بيفتحها فعلًا: المتصفح بيعرض
/// الملف في تاب جديد، والمستخدم يحفظه من هناك من غير ما نلمس البايتات.
Future<bool> openMediaInNewTab(String url) async {
  if (url.isEmpty) return false;
  try {
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..target = '_blank'
      ..rel = 'noopener noreferrer'
      ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> saveMediaToDevice({
  required String? url,
  required String? filePath,
  required String fileName,
}) async {
  if (url == null || url.isEmpty) return false;
  try {
    final bytes = await _fetchBytes(url);
    if (bytes == null) return false;
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/octet-stream'),
    );
    final objectUrl = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = objectUrl
      ..download = fileName
      ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    // مش فورًا: المتصفح بيمسك التنزيل بعد الـclick بمهلة، والإلغاء الفوري
    // كان بيلغيه في فايرفوكس وسفاري (التنزيل يبدأ ويفشل). دقيقة كفاية
    // والـURL بيتشال لوحده بعدها.
    unawaited(Future<void>.delayed(
      const Duration(seconds: 60), // design-lint: ok (مؤقت تنظيف، مش حركة)
      () => web.URL.revokeObjectURL(objectUrl),
    ));
    return true;
  } catch (_) {
    return false;
  }
}

/// الويب: `navigator.share` لو المتصفح بيدعمه، وإلا false عشان الزرار
/// يختفي بدل ما يبقى ميّت.
/// بايتات الملفات اللي اتجهّزت للمشاركة قبل اللمسة.
///
/// `navigator.share` لازم يتنادى **جوه نافذة اللمسة** (٥ ثواني في كروم
/// وأقل في سفاري). جلب البايتات بعد اللمسة بيخلي النافذة تقفل والمتصفح
/// يرفض، والمستخدم ياخد «المشاركة مش متاحة» وهو بيدعمها. فبنجهّزها وقت
/// ما العارض بيفتح، والمشاركة بتبقى فورية.
final Map<String, Uint8List> _shareBytes = <String, Uint8List>{};
int _shareBytesTotal = 0;

/// سقف بالبايتات مش بعدد الملفات: ٣ فيديوهات = مئات الميجا في الرام،
/// و٣ صور = أقل من ميجا. الحد ده بيمسك الحالتين.
const int _maxShareBytesTotal = 24 * 1024 * 1024;
bool _shareCacheRegistered = false;

/// الكاش ده كان مش مسجّل مع [MediaCache]، فما كانش بيتفضّى عند الخروج من
/// الحساب — بايتات حساب قديم تفضل في الرام لحساب تاني.
void _ensureShareCacheRegistered() {
  if (_shareCacheRegistered) return;
  _shareCacheRegistered = true;
  MediaCache.registerMemoryCache(() {
    _shareBytes.clear();
    _shareBytesTotal = 0;
  });
}

Future<void> prefetchShareBytes(String? url) async {
  if (url == null || url.isEmpty) return;
  _ensureShareCacheRegistered();
  if (_shareBytes.containsKey(url)) return;
  final bytes = await _fetchBytes(url);
  if (bytes == null) return;
  // الأقدم الأول لحد ما السقف يسمح.
  while (_shareBytes.isNotEmpty &&
      _shareBytesTotal + bytes.length > _maxShareBytesTotal) {
    final oldest = _shareBytes.keys.first;
    _shareBytesTotal -= _shareBytes.remove(oldest)?.length ?? 0;
  }
  if (bytes.length > _maxShareBytesTotal) return;
  _shareBytesTotal += bytes.length;
  _shareBytes[url] = bytes;
}

Future<bool> shareMedia({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
}) async {
  final navigator = web.window.navigator;
  if (!navigator.has('share')) return false;
  // **الملف نفسه مش اللينك.** لينك Supabase الموقّع عمره ١٥ دقيقة، فاللي
  // بيستقبله بيفتحه بعد شوية ويلاقيه ميت. بنجيب البايتس ونشاركها كـFile.
  if (url != null && url.isNotEmpty) {
    // من التجهيز المسبق لو موجود: المشاركة بتبقى في نفس اللمسة.
    final bytes = _shareBytes[url] ?? await _fetchBytes(url);
    if (bytes != null) {
      try {
        final file = web.File(
          <JSAny>[bytes.toJS].toJS,
          fileName,
          web.FilePropertyBag(type: 'application/octet-stream'),
        );
        final data = <String, Object>{
          'files': <JSAny>[file].toJS,
          if (text != null && text.isNotEmpty) 'text': text,
        }.jsify();
        final result = navigator.callMethod<JSAny?>('share'.toJS, data);
        if (result.isA<JSPromise>()) {
          await (result as JSPromise).toDart;
        }
        return true;
      } catch (error) {
        if (error.toString().contains('AbortError')) return true;
        // المتصفح رفض مشاركة الملفات.
      }
    }
  }
  // **مفيش مشاركة لينك بديلة.**
  //
  // كان هنا fallback بيشارك `{'url': url}` لما مشاركة الملفات تفشل. ده
  // كان بيبعت لينك موقّع عمره ١٥ دقيقة لملف **خاص** لطرف برّه التطبيق:
  // تسريب، مش عيب عرض — والمستخدم مش عارف إنه بعت لينك أصلًا.
  // الواجهة بتعرض عليه «انسخ الرابط» أو «نزّل الملف» صريح بدل ده.
  return false;
}

/// مشاركة أكتر من ملف على الويب: `navigator.share({files: [...]})`.
///
/// نفس قاعدة `shareMedia` بالحرف: الملف نفسه مش اللينك (لينك موقّع عمره
/// ١٥ دقيقة، واللي بيستقبله بيفتحه بعد شوية ويلاقيه ميت). بنجيب بايتس كل
/// عنصر، ولو واحد منهم ما جاش بترجّع `false` — واللي بينادي بيرجع للمسار
/// القديم ومعاه رسالة، مش بيشارك نص الطقم في السكوت.
Future<bool> shareMediaMultiple({
  required List<String> paths,
  required List<String> urls,
  required List<String> fileNames,
  String? text,
}) async {
  final navigator = web.window.navigator;
  if (!navigator.has('share')) return false;
  if (urls.length < 2) return false;
  final List<JSAny> files = <JSAny>[];
  for (int i = 0; i < urls.length; i++) {
    final String url = urls[i];
    final Uint8List? bytes = _shareBytes[url] ?? await _fetchBytes(url);
    if (bytes == null) return false;
    files.add(web.File(
      <JSAny>[bytes.toJS].toJS,
      i < fileNames.length ? fileNames[i] : 'file-$i',
      web.FilePropertyBag(type: 'application/octet-stream'),
    ));
  }
  try {
    final data = <String, Object>{
      'files': files.toJS,
      if (text != null && text.isNotEmpty) 'text': text,
    }.jsify();
    final result = navigator.callMethod<JSAny?>('share'.toJS, data);
    if (result.isA<JSPromise>()) {
      await (result as JSPromise).toDart;
    }
    return true;
  } catch (error) {
    if (error.toString().contains('AbortError')) return true;
    return false;
  }
}

/// الويب: مشاركة نص/لينك عبر `navigator.share`، بنفس قاعدة `shareMedia`.
Future<bool> shareText(String text) async {
  final navigator = web.window.navigator;
  if (!navigator.has('share')) return false;
  final body = text.trim();
  if (body.isEmpty) return false;
  try {
    final data = <String, String>{'text': body}.jsify();
    final result = navigator.callMethod<JSAny?>('share'.toJS, data);
    if (result.isA<JSPromise>()) {
      // سقف زمني: على ديسكتوب كروم `navigator.share` موجود بس الشيت مش
      // بيفتح والوعد ما بيتردّش — الضغطة كانت بتفضل معلّقة ٩٠ ثانية وبعدها
      // ترجّع **true**، فالواجهة تفكر إن المشاركة نجحت وما تعملش حاجة:
      // زرار ميّت. دلوقتي المهلة بترجّع false، فاللي بينادي بينسخ النص
      // ويوري توست بدل السكوت.
      try {
        await (result as JSPromise).toDart.timeout(
          const Duration(seconds: 10), // design-lint: ok (مهلة، مش حركة)
        );
      } on TimeoutException {
        return webShareSucceeded(settled: false, aborted: false);
      }
    }
    return webShareSucceeded(settled: true, aborted: false);
  } catch (error) {
    // AbortError = المستخدم قفل الشيت: مش فشل. أي خطأ تاني = فشل.
    return webShareSucceeded(
      settled: false,
      aborted: error.toString().contains('AbortError'),
    );
  }
}

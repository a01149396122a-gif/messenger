/// كاميرا الجهاز: على الموبايل منتقي النظام، وعلى الويب `getUserMedia`.
///
/// السبب: `image_picker` على الويب مالوش كاميرا (بيرجع null من غير أي
/// واجهة)، و`PermissionService.status` بيرجع null على الويب فمفيش طلب إذن
/// حصل أصلًا. الملف ده هو المسار الحقيقي: بيطلب الإذن من المتصفح، بيعرض
/// معاينة live، وبيرجّع [PickedMedia] جاهزة لنفس مسار الإرسال.
export 'camera_capture_stub.dart'
    if (dart.library.js_interop) 'camera_capture_web.dart';

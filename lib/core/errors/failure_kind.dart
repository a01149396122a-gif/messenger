import 'package:supabase_flutter/supabase_flutter.dart';

/// تصنيف مغلق لفشل «أفضل جهد» — للمسارات اللي الخطأ فيها ممكن يكون حاملًا
/// محتوى (نص بحث، معرّف، اسم).
///
/// **ليه ده موجود:** `recordOncePerSession` بياخد الاستثناء نفسه ويمرّره
/// للتشخيص، وده مطلوب في المسارات العادية. بس في المسارين دول الاستثناء
/// ممكن يكون `PostgrestException` بنص جاي من رد السيرفر، أو خطأ شايل قيمة
/// من الطلب. عشان كده اللي بيتبعت منهم هو نوع من قائمة مغلقة: مفيش نص
/// الاستثناء، مفيش تفاصيله، ومفيش stack.
///
/// اللي بيرجع دايمًا واحد من [kFailureKinds]، ومفيش فيه أي حرف من الخطأ.
String failureKindOf(Object error) {
  if (error is PostgrestException) {
    final String code = (error.code ?? '').toUpperCase();
    if (_permissionCodes.contains(code)) return 'permission';
    if (_schemaCodes.contains(code)) return 'schema';
    if (_transientCodes.contains(code)) return 'transient';
    return 'postgrest';
  }
  if (error is TypeError || error is StateError || error is NoSuchMethodError) {
    return 'type';
  }
  if (error is FormatException) return 'format';
  return 'other';
}

/// القيم الممكنة — قائمة مغلقة، والاختبار بيتأكد إن مفيش قيمة برّاها.
const Set<String> kFailureKinds = <String>{
  'permission',
  'schema',
  'transient',
  'postgrest',
  'type',
  'format',
  'other',
};

/// RLS / توكن مرفوض: المستخدم مش مسموح له يقرا الصف.
const Set<String> _permissionCodes = <String>{'42501', '401', '403', 'PGRST301'};

/// ترحيل لسه ما اتطبقش أو عمود/تابل مش موجود.
const Set<String> _schemaCodes = <String>{
  '42P01',
  '42703',
  'PGRST202',
  'PGRST205',
};

/// السيرفر نفسه تعبان (اتصال، deadlock، استعلام اتلغى) — مش عطل في العميل.
const Set<String> _transientCodes = <String>{
  '08000',
  '08003',
  '08006',
  '40001',
  '40P01',
  '57014',
  '53300',
  '57P01',
};

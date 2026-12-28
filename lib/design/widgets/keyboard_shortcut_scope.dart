import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// غلاف اختصارات لوحة المفاتيح: بيحوّل تركيبات المفاتيح لأفعال حقيقية.
///
/// الويب بس (`kIsWeb`): أندرويد مالوش كيبورد، والغلاف ده مالوش أي أثر
/// مطلوب هناك.
///
/// ليه Focus جوه؟ `CallbackShortcuts` بيسمع المفاتيح بس وهو على مسار
/// التركيز، فمن غير ما حاجة جواه تمسك التركيز أول ما الشاشة تفتح مفيش
/// مفتاح هيوصله. `autofocus` بيمسك التركيز مرة واحدة عند الفتح، وبعدها
/// أي حقل نص أو زر بياخده عادي (والاختصارات بتفضل شغالة لأنها بتسمع من
/// الأب في الشجرة).
class KeyboardShortcutScope extends StatelessWidget {
  const KeyboardShortcutScope({
    super.key,
    required this.bindings,
    required this.child,
  });

  final Map<ShortcutActivator, VoidCallback> bindings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // الويب بس: أندرويد مالوش كيبورد، والفوكس اللي الغلاف بيمسكه عند الفتح
    // مش مطلوب هناك — فمن غير الفحص ده إحنا بنزوّد احتمال مش محتاجينه على
    // المنصة الأساسية.
    if (!kIsWeb || bindings.isEmpty) return child;
    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(autofocus: true, child: child),
    );
  }
}

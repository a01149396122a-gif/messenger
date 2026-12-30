/// فلو استيراد حزمة تيليجرام من جوه شيت الملصقات.
///
/// الواجهة هنا بس: اللينك، وبعدين نتيجة واحدة مفهومة. التنزيل والحفظ
/// في [TelegramStickerImporter] عشان الاختبارات تشتغل من غير شبكة.
library;

import 'package:flutter/material.dart';

import '../../data/stickers/telegram_edge_source.dart';
import '../../data/stickers/telegram_sticker_service.dart';
import '../../design/app_motion.dart';

/// بيرجّع true لو اتضافت حزمة (عشان الشيت يعيد القراءة).
Future<bool> startTelegramImport(
  BuildContext context, {
  TelegramStickerImporter? importer,
}) async {
  // الشيت بيقفل نفسه قبل النداء ده، فالـcontext بتاعه بيموت في نص الفلو.
  // بنمسك context الـNavigator الجذري (عايش طول الفلو) وبنكلّم عليه.
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  final BuildContext rootContext = navigator.context;
  final controller = TextEditingController();
  final String? link = await showAppDialog<String>(
    context: rootContext,
    builder: (dialogContext) => AlertDialog(
      title: const Text('حزمة من تيليجرام'),
      content: TextField(
        key: const ValueKey<String>('telegram_pack_link_field'),
        controller: controller,
        autofocus: true,
        textDirection: TextDirection.ltr,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          hintText: 't.me/addstickers/...',
        ),
        onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          key: const ValueKey<String>('telegram_pack_link_confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: const Text('استيراد'),
        ),
      ],
    ),
  );
  controller.dispose();

  final text = link?.trim() ?? '';
  if (text.isEmpty) return false;

  final result = await (importer ??
          TelegramStickerImporter(source: EdgeTelegramPackSource()))
      .run(text);

  await showAppDialog<void>(
    context: rootContext,
    builder: (dialogContext) => AlertDialog(
      title: Text(result.imported ? 'اتضافت الحزمة' : 'مقدرناش نضيف الحزمة'),
      content: Text(_message(result)),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('تمام'),
        ),
      ],
    ),
  );
  return result.imported;
}

String _message(TelegramImportResult result) {
  if (result.imported) {
    final added = result.added ?? 0;
    return 'اتضاف $added ملصق من تيليجرام.';
  }
  switch (result.failure) {
    case TelegramImportFailure.badLink:
      return 'ده مش لينك حزمة تيليجرام. الصق لينك زي t.me/addstickers/name.';
    case TelegramImportFailure.notAvailable:
      return 'استيراد تيليجرام لسه مش متفعّل. محتاج تفعيل من إعدادات السيرفر.';
    case TelegramImportFailure.packNotFound:
      return 'مش لاقيين الحزمة دي. اتأكد إن اللينك صح وإنها مش مقفولة.';
    case TelegramImportFailure.animated:
      return 'الحزمة دي متحركة، وواتساب مش بيقبل المتحرك بصيغتها دي.';
    case TelegramImportFailure.empty:
      return 'مفيش ملصقات صالحة في الحزمة دي.';
    case TelegramImportFailure.network:
    case null:
      return 'الشبكة قطعت أو السيرفر رفض. جرّب تاني.';
  }
}

/// مكتبة مكوّنات التصميم: الشاشات بتستورد الملف ده، مش الملفات اللي جوّاه.
///
/// كل قيمة بصرية جاية من `lib/theme/design_tokens.dart` أو من الباليت
/// (`context.p`)، فمفيش رقم أو لون مكتوب في الشاشة.
///
/// القاعدة: أي ملف بره `lib/widgets/design/` بيعمل
/// `import '.../widgets/design/design.dart';` — مفيش استيراد لملف ودجت
/// بعينه من بره المجلد، عشان نقل ودجت ما يكسرش الشاشات.
library;

export './app_button.dart';
export './app_card.dart';
export './app_fab.dart';
export './app_field.dart';
export './app_header.dart';
export './bubble_enter.dart';
export './chat_row.dart';
export './collapse_away.dart';
export './collapsible_bar.dart';
export './empty_state.dart';
export './list_section.dart';
// MessageStatus هنا نسخة الفقاعة (فيها delivered/read) وبتتصادم مع
// MessageStatus بتاع الموديل (sending/sent/failed). الشاشات بتاخد بتاع
// الموديل، والفقاعة نفسها بتستورد نسختها من الملف جوه المجلد.
export './message_bubble.dart' hide MessageStatus;
export './notice_card.dart';
export './offline_strip.dart';
export './pressable.dart';
export './pulse_dot.dart';
export './rs_avatar.dart';
export './rs_bottom_sheet_frame.dart';
export './rs_chevron.dart';
export './rs_empty_state.dart';
export './rs_list_tile.dart';
export './rs_section.dart';
export './stagger_in.dart';
export './swipe_to_reply.dart';

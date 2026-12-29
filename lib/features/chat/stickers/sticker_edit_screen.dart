import 'package:flutter/material.dart';

import '../../../data/sticker_import_service.dart';
import '../../../data/sticker_store.dart';
import '../../../design/app_motion.dart';
import '../../../design/widgets/app_filled_button.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../cached_media_image.dart';

/// «تعديل» ملصق موجود: الإيموجي/الوسوم بس.
///
/// الصورة ما بتتغيّرش من هنا — المسار في `stickers` هو نفس مسار الملف في
/// التخزين، والرسايل اللي اتبعتت بالملصق بتقرا الملف من المسار ده. عشان كده
/// شاشة التعديل دي بتفتح على النص بس، من غير قص ولا رفع، وبتكتب عمود
/// `emojis` (صلاحية patch_140 على `emojis` و`position` بس).
///
/// بترجّع النص الجديد، أو null لو المستخدم قفل من غير حفظ.
Future<String?> showStickerEditScreen(
  BuildContext context, {
  required StickerItem sticker,
  String? scopeNote,
}) {
  return Navigator.of(context).push<String>(
    AppPageRoute<String>(
      builder: (_) => StickerEditScreen(sticker: sticker, scopeNote: scopeNote),
    ),
  );
}

class StickerEditScreen extends StatefulWidget {
  const StickerEditScreen({
    super.key,
    required this.sticker,
    this.scopeNote,
  });

  final StickerItem sticker;

  /// مدى التعديل زي ما السيرفر بيعمله فعلًا (صف واحد أو كل الحزم).
  final String? scopeNote;

  /// أقصى طول للنص. عمود `emojis` مش عليه قيد في السيرفر، بس الحقل ده
  /// للإيموجي/كلمة بحث مش لوصف.
  static const int maxEmojisLength = 60;

  /// الاقتراحات اللي بتظهر كـchips تحت الحقل.
  static const List<String> commonEmojis = <String>[
    '😀',
    '😂',
    '😍',
    '🥰',
    '😎',
    '😢',
    '😡',
    '👍',
    '🙏',
    '❤️',
    '🔥',
    '🎉',
  ];

  @override
  State<StickerEditScreen> createState() => _StickerEditScreenState();
}

class _StickerEditScreenState extends State<StickerEditScreen> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.sticker.emojis);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  /// إضافة إيموجي من الاقتراحات للحقل: بتضيف على الآخر، ومش بتكرّر إيموجي
  /// موجود خلاص. لو الحقل وصل السقف، الضغطة بتتساب من غير تغيير.
  void _appendEmoji(String emoji) {
    final String current = _controller.text;
    if (current.contains(emoji)) return;
    final String next = current.trim().isEmpty ? emoji : '$current $emoji';
    if (next.length > StickerEditScreen.maxEmojisLength) return;
    setState(() {
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.mediaCanvas,
      appBar: AppBar(
        backgroundColor: c.mediaCanvas,
        foregroundColor: c.onMedia,
        elevation: 0,
        title: const Text('تعديل الملصق'),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            const SizedBox(height: Space.u24),
            _preview(),
            const SizedBox(height: Space.u24),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
              ),
              child: TextField(
                key: const Key('sticker-edit-emojis'),
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.done,
                maxLength: StickerEditScreen.maxEmojisLength,
                onSubmitted: (_) => _save(),
                style: context.typography.body.copyWith(color: c.onMedia),
                decoration: InputDecoration(
                  labelText: 'الإيموجي أو الوسوم',
                  hintText: '😀 فرح',
                  labelStyle: context.typography.subtitle.copyWith(
                    color: c.onMediaDim,
                  ),
                  counterStyle: context.typography.subtitle.copyWith(
                    color: c.onMediaDim,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                Space.u8,
                Space.u16,
                0,
              ),
              child: Wrap(
                spacing: Space.u8,
                runSpacing: Space.u8,
                children: <Widget>[
                  for (final String emoji in StickerEditScreen.commonEmojis)
                    InkWell(
                      key: Key('sticker-emoji-chip-$emoji'),
                      borderRadius: BorderRadius.circular(Radii.r12),
                      onTap: () => _appendEmoji(emoji),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: Space.u8,
                          vertical: Space.u4,
                        ),
                        child: Text(
                          emoji,
                          style: context.typography.body.copyWith(
                            color: c.onMedia,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                Space.u8,
                Space.u16,
                0,
              ),
              child: Text(
                widget.scopeNote ?? 'الصورة نفسها ما بتتغيّرش من هنا.',
                key: const Key('sticker-edit-scope'),
                style: context.typography.subtitle.copyWith(
                  fontSize: TypeSizes.s14,
                  color: c.onMediaDim,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                Space.u4,
                Space.u16,
                0,
              ),
              child: Text(
                'الصورة نفسها ما بتتغيّرش من هنا.',
                style: context.typography.subtitle.copyWith(
                  fontSize: TypeSizes.s14,
                  color: c.onMediaDim,
                ),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                Space.u8,
                Space.u16,
                Space.u24,
              ),
              child: SizedBox(
                width: double.infinity,
                child: AppFilledButton(
                  key: const Key('sticker-edit-save'),
                  onPressed: _save,
                  child: const Text('حفظ'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview() {
    const double side = Sizes.stickerDisplaySide;
    return SizedBox(
      height: side,
      child: Center(
        child: widget.sticker.path.startsWith('assets/')
            ? Image.asset(
                widget.sticker.path,
                width: side,
                height: side,
                fit: BoxFit.contain,
                semanticLabel: 'ملصق',
              )
            : CachedMediaImage(
                path: widget.sticker.path,
                semanticLabel: 'ملصق',
                bucket: StickerImportService.bucket,
                width: side,
                height: side,
                fit: BoxFit.contain,
                alwaysLoad: true,
                errorWidget: Icon(
                  Icons.emoji_emotions_outlined,
                  color: context.colors.onMediaDim,
                ),
              ),
      ),
    );
  }
}

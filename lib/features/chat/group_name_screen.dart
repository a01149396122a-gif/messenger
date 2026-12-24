import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../theme/app_theme.dart';
import '../../design/numerals.dart';
import 'widgets/message_actions_overlay.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import '../../design/app_motion.dart';

/// تعديل اسم المجموعة — شاشة كاملة زي واتساب (فريم `g_074`)، مش حوار.
///
/// الفريم 360dp: العنوان «اسم المجموعة» في الهيدر، حقل بحد أخضر مستدير
/// ٦dp وارتفاع ٢٦dp، عدّاد الحروف على شماله، وفي الآخر صفين: «موافق»
/// أخضر و«إلغاء» رمادي، وفوقهم فاصل رفيع.
class GroupNameScreen extends StatefulWidget {
  const GroupNameScreen({
    super.key,
    required this.repository,
    required this.chatId,
    required this.currentName,
  });

  final ChatRepository repository;
  final String chatId;
  final String currentName;

  /// أقصى طول لاسم المجموعة عند واتساب = ١٠٠ حرف. العدّاد في الفريم
  /// (`g_074`) رقم واحد «٦٩» = **المتبقي** من ١٠٠، مش الطول. (٢٥ دي حد
  /// اسم البروفايل، مش اسم المجموعة.)
  static const int maxLength = 100;

  static Route<String?> route({
    required ChatRepository repository,
    required String chatId,
    required String currentName,
  }) =>
      AppPageRoute<String?>(
        builder: (_) => GroupNameScreen(
          repository: repository,
          chatId: chatId,
          currentName: currentName,
        ),
      );

  @override
  State<GroupNameScreen> createState() => _GroupNameScreenState();
}

class _GroupNameScreenState extends State<GroupNameScreen> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.currentName);
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _changed => _controller.text.trim() != widget.currentName.trim();

  /// اسم فاضي مش تعديل: الزرار بيتقفل بدل ما يدوس ويحصل ولا حاجة.
  bool get _empty => _controller.text.trim().isEmpty;

  bool get _tooLong => _controller.text.trim().length > GroupNameScreen.maxLength;

  /// المتبقي من ١٠٠ — اللي الفريم بيعرضه.
  int get _remaining => GroupNameScreen.maxLength - _controller.text.length;

  Future<void> _save() async {
    final name = _controller.text.trim();
    if (_busy) return;
    // الاسم الفاضي مش تعديل. الزرار بيتقفل في الحالة دي، بس زرار «تم» في
    // الكيبورد لسه بينادي _save — فالرجوع الصامت هنا كان بيخلّي المستخدم
    // يدوس وما يحصلش أي حاجة ولا يعرف ليه.
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اسم المجموعة مش ممكن يكون فاضي'),
        ),
      );
      return;
    }
    // أطول من ١٠٠: بنرفض ونقول السبب — مش بنقص الاسم من غير ما المستخدم يعرف.
    if (_tooLong) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اسم المجموعة أقصى حاجة ١٠٠ حرف'),
        ),
      );
      return;
    }
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.repository.renameChat(chatId: widget.chatId, title: name);
      if (!mounted) return;
      Navigator.of(context).pop(name);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    }
  }

  /// إيموجي في الاسم — من نفس منتقي الإيموجي اللي في التطبيق.
  Future<void> _pickEmoji() async {
    final emoji = await showReactionEmojiPicker(context);
    if (emoji == null || !mounted) return;
    final text = _controller.text;
    final selection = _controller.selection;
    final at = selection.isValid ? selection.start : text.length;
    final next = text.replaceRange(
      at < 0 ? text.length : at,
      selection.isValid ? selection.end : text.length,
      emoji,
    );
    if (next.length > GroupNameScreen.maxLength) return;
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: (at < 0 ? text.length : at) + emoji.length,
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('اسم المجموعة'),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.u16,
              end: Space.u16,
              top: Space.u16,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    maxLength: GroupNameScreen.maxLength,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                    onChanged: (_) => setState(() {}),
                    style: context.typography.body.copyWith(
                      fontSize: TypeSizes.s16,
                      color: context.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: Space.u12,
                        vertical: Space.u8,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.r6),
                        borderSide: BorderSide(color: context.colors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.r6),
                        borderSide: BorderSide(color: context.colors.primary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Space.u8),
                // العدّاد والإيموجي برة الحقل على الشمال، زي الفريم.
                Text(
                  Ar.number(_remaining),
                  style: context.typography.subtitle.copyWith(
                    fontSize: TypeSizes.s13,
                    color: context.colors.textSecondary,
                  ),
                ),
                const SizedBox(width: Space.u4),
                IconButton(
                  tooltip: 'إيموجي',
                  onPressed: _pickEmoji,
                  icon: Icon(
                    Icons.emoji_emotions_outlined,
                    size: Sizes.iconMd,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Divider(
            height: Sizes.hairlineDivider,
            thickness: Sizes.hairlineDivider,
            color: context.colors.border,
          ),
          SafeArea(
            top: false,
            child: Row(
              children: <Widget>[
                // «إلغاء» على اليمين و«موافق» على الشمال، زي الفريم.
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'إلغاء',
                      style: context.typography.listTitle.copyWith(
                        fontSize: TypeSizes.s15,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed:
                        _busy || _empty || !_changed || _tooLong ? null : _save,
                    child: Text(
                      'موافق',
                      style: context.typography.listTitle.copyWith(
                        fontSize: TypeSizes.s15,
                        color: _busy || _empty || !_changed || _tooLong
                            ? context.colors.textDisabled
                            : context.colors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

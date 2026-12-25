import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../domain/models/chat_summary.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';

/// اختيار محادثة أو أكتر للتحويل.
///
/// بيستخدم نفس شكل القوايم السفلية في التطبيق، وبيرجّع مجموعة ids
/// المحادثات المختارة، أو null لو المستخدم قفل من غير ما يختار.
///
/// التحويل لأكتر من محادثة في مرة واحدة هو الأصل: الرسالة اللي بتتحوّل
/// بتبقى واحدة، والمستخدم بيختار كل اللي عايز يبعتهالهم بضغطة واحدة.
Future<Set<String>?> showForwardPicker(
  BuildContext context, {
  required List<ChatSummary> chats,
  required String meId,
}) {
  return showAppSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ForwardPickerSheet(chats: chats, meId: meId),
  );
}

class _ForwardPickerSheet extends StatefulWidget {
  const _ForwardPickerSheet({required this.chats, required this.meId});

  final List<ChatSummary> chats;
  final String meId;

  @override
  State<_ForwardPickerSheet> createState() => _ForwardPickerSheetState();
}

class _ForwardPickerSheetState extends State<_ForwardPickerSheet> {
  final Set<String> _picked = <String>{};
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ChatSummary> get _visible {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return widget.chats;
    return widget.chats.where((chat) {
      // البحث بالعنوان **وبالأعضاء**: في المحادثة الفردية العنوان هو اسم
      // العرض، فالبحث بالـusername اللي المستخدم شايفه في البروفايل كان
      // بيرجع مفيش نتايج. الرقم مش متاح في [ChatMemberInfo] أصلًا.
      if (chat.titleFor(widget.meId).toLowerCase().contains(query)) {
        return true;
      }
      return chat.members.any(
        (ChatMemberInfo m) =>
            m.displayName.toLowerCase().contains(query) ||
            m.username.toLowerCase().contains(query),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final chats = _visible;
    return FractionallySizedBox(
      heightFactor: 0.86,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.u16, Space.u12, Space.u16, Space.u6),
            child: Row(
              children: <Widget>[
                Text('تحويل لـ', style: context.typography.dialogTitle),
                const Spacer(),
                Text(
                  _picked.isEmpty ? '' : '${Ar.number(_picked.length)} محادثة',
                  style: context.typography.meta,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.u16),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'دوّر على محادثة',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: Space.u6),
          Expanded(
            child: chats.isEmpty
                ? Center(
                    child: Text('مفيش محادثة بالاسم ده',
                        style: context.typography.meta),
                  )
                : ListView.builder(
                    itemCount: chats.length,
                    itemBuilder: (context, index) {
                      final chat = chats[index];
                      final checked = _picked.contains(chat.id);
                      return CheckboxListTile(
                        value: checked,
                        // المواصفة: صف 76، المحدد selectedRowBg.
                        selected: checked,
                        selectedTileColor: context.colors.selectedRowBg,
                        contentPadding:
                            const EdgeInsetsDirectional.fromSTEB(
                          Space.u16,
                          Space.u10,
                          Space.u16,
                          Space.u10,
                        ),
                        // ListTile مفيهاش constraints؛ minVerticalPadding
                        // بيوصل لنفس الحد الأدنى للارتفاع.
                        minVerticalPadding: Space.u12,
                        onChanged: (value) => setState(() {
                          if (value == true) {
                            _picked.add(chat.id);
                          } else {
                            _picked.remove(chat.id);
                          }
                        }),
                        secondary: CircleAvatar(
                          radius: Sizes.avatarMd / 2,
                          backgroundColor: context.colors.primary
                              .withValues(alpha: 0.12), // design-lint: ok — مؤقت، مش حركة
                          child: Icon(
                            chat.isGroup
                                ? Icons.groups_rounded
                                : Icons.person_rounded,
                            size: 20,
                            color: context.colors.primary,
                          ),
                        ),
                        title: Text(
                          chat.titleFor(widget.meId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.typography.body,
                        ),
                        subtitle: chat.lastMessageText.isEmpty
                            ? null
                            : Text(
                                chat.lastMessageText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.typography.meta,
                              ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            // المواصفة: شريط تأكيد سفلي 64، card، حد علوي ذهبي، ظل عائم.
            child: Container(
              constraints: const BoxConstraints(minHeight: Space.u64),
              decoration: BoxDecoration(
                color: context.colors.card,
                border: Border(
                  top: BorderSide(
                    color: context.colors.accentGoldBorder,
                    width: Sizes.dividerThickness,
                  ),
                ),
                boxShadow: context.shadows.floating,
              ),
              child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.u16, Space.u8, Space.u16, Space.u12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: context.colors.accentGold,
                        foregroundColor: context.colors.onAccentGold,
                        minimumSize: const Size.fromHeight(
                          Sizes.touchTargetMin,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(Radii.r12),
                        ),
                      ),
                      onPressed: _picked.isEmpty
                          ? null
                          : () => Navigator.of(context).pop(_picked.toSet()),
                      icon: const Icon(Icons.forward_rounded, size: 18,
                          textDirection: TextDirection.rtl),
                      label: Text(
                        _picked.isEmpty
                            ? 'اختار محادثة'
                            : 'حوّل (${Ar.number(_picked.length)})',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }
}

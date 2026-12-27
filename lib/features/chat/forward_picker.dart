import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/app_user.dart';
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
Future<ForwardSelection?> showForwardPicker(
  BuildContext context, {
  required List<ChatSummary> chats,
  List<AppUser> contacts = const <AppUser>[],
  required String meId,
}) {
  return showAppSheet<ForwardSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    scrollBody: false,
    builder: (_) => _ForwardPickerSheet(
      chats: chats,
      contacts: contacts,
      meId: meId,
    ),
  );
}

/// اللي المستخدم اختاره: محادثات موجودة، وشخص مالوش محادثة بعد.
///
/// الشيت كان بيرجّع محادثات بس، فجهة الاتصال المفردة (رقم في الدفتر أو
/// اسم محفوظ) ماكانتش بتظهر أصلًا. دلوقتي بترجع مجموعتين، والشاشة
/// بتفتح المحادثة للشخص الأول (`createDirectChat`) وبعدها بتحوّل.
class ForwardSelection {
  const ForwardSelection({
    this.chatIds = const <String>{},
    this.userIds = const <String>{},
  });

  final Set<String> chatIds;
  final Set<String> userIds;

  bool get isEmpty => chatIds.isEmpty && userIds.isEmpty;
  int get length => chatIds.length + userIds.length;
}

class _ForwardPickerSheet extends StatefulWidget {
  const _ForwardPickerSheet({
    required this.chats,
    this.contacts = const <AppUser>[],
    required this.meId,
  });

  final List<ChatSummary> chats;
  final List<AppUser> contacts;
  final String meId;

  @override
  State<_ForwardPickerSheet> createState() => _ForwardPickerSheetState();
}

class _ForwardPickerSheetState extends State<_ForwardPickerSheet> {
  final Set<String> _picked = <String>{};
  final Set<String> _pickedPeople = <String>{};
  final TextEditingController _search = TextEditingController();

  /// جهات الاتصال المطابقة للبحث.
  ///
  /// اللي عنده محادثة موجودة بيظهر في القسمين (ومحدش بيخفي حاجة)، واللي
  /// معندوش بيظهر في «جهات اتصال» بس.
  List<AppUser> get _visibleContacts {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return widget.contacts;
    return widget.contacts
        .where((AppUser person) =>
            person.displayName.toLowerCase().contains(query) ||
            person.username.toLowerCase().contains(query))
        .toList();
  }

  bool get _anyPicked => _picked.isNotEmpty || _pickedPeople.isNotEmpty;

  Widget _sectionHeader(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(
            Space.u16, Space.u10, Space.u16, Space.u4),
        child: Text(
          label,
          style: context.typography.meta.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      );

  Widget _contactTile(BuildContext context, AppUser person) {
    final checked = _pickedPeople.contains(person.id);
    return CheckboxListTile(
      value: checked,
      selected: checked,
      selectedTileColor: context.colors.selectedRowBg,
      contentPadding:
          const EdgeInsetsDirectional.fromSTEB(Space.u16, Space.u10, Space.u16, Space.u10),
      minVerticalPadding: Space.u12,
      onChanged: (value) => setState(() {
        if (value == true) {
          _pickedPeople.add(person.id);
        } else {
          _pickedPeople.remove(person.id);
        }
      }),
      secondary: CircleAvatar(
        radius: Sizes.avatarMd / 2,
        backgroundColor: context.colors.primary
            .withValues(alpha: 0.12), // design-lint: ok — مؤقت، مش حركة
        child: Text(
          person.initial,
          style: context.typography.body.copyWith(color: context.colors.primary),
        ),
      ),
      title: Text(
        person.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.typography.body,
      ),
      subtitle: Text(
        '@${person.username}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.typography.meta,
      ),
    );
  }

  Widget _chatTile(BuildContext context, ChatSummary chat) {
    final checked = _picked.contains(chat.id);
    return CheckboxListTile(
      value: checked,
      selected: checked,
      selectedTileColor: context.colors.selectedRowBg,
      contentPadding:
          const EdgeInsetsDirectional.fromSTEB(Space.u16, Space.u10, Space.u16, Space.u10),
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
          chat.isGroup ? Icons.groups_rounded : Icons.person_rounded,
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
  }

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
    final contacts = _visibleContacts;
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
                  _anyPicked
                      ? '${Ar.number(_picked.length + _pickedPeople.length)} مختار'
                      : '',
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
            child: (chats.isEmpty && contacts.isEmpty)
                ? Center(
                    child: Text(
                        widget.contacts.isEmpty
                            ? 'مفيش محادثة بالاسم ده'
                            : 'مفيش نتايج بالاسم ده',
                        style: context.typography.meta),
                  )
                : ListView(
                    children: <Widget>[
                      if (contacts.isNotEmpty) ...<Widget>[
                        _sectionHeader(context, 'جهات اتصال'),
                        for (final AppUser person in contacts)
                          _contactTile(context, person),
                      ],
                      if (chats.isNotEmpty) ...<Widget>[
                        _sectionHeader(context, 'محادثات'),
                        for (final ChatSummary chat in chats)
                          _chatTile(context, chat),
                      ],
                    ],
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
                    child: AppFilledButton.icon(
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
                      onPressed: _anyPicked
                          ? () => Navigator.of(context).pop(ForwardSelection(
                                chatIds: _picked.toSet(),
                                userIds: _pickedPeople.toSet(),
                              ))
                          : null,
                      icon: const Icon(Icons.forward_rounded, size: 18,
                          textDirection: TextDirection.rtl),
                      label: Text(
                        _anyPicked
                            ? 'حوّل (${Ar.number(_picked.length + _pickedPeople.length)})'
                            : 'اختار محادثة',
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

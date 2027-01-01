import 'package:flutter/material.dart';

import '../../domain/models/chat_summary.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';

/// اختيار محادثة واحدة لبعت حاجة جاية من تطبيق تاني.
///
/// نفس شكل قايمة التحويل، بس اختيار واحد: الحاجة الجاية من بره بتتبعت
/// لمحادثة واحدة، والمستخدم بيكمّل من شاشة المحادثة نفسها.
Future<ChatSummary?> showShareTargetPicker(
  BuildContext context, {
  required List<ChatSummary> chats,
  required String meId,
}) {
  return showAppSheet<ChatSummary>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    scrollBody: false,
    builder: (_) => _ShareTargetSheet(chats: chats, meId: meId),
  );
}

class _ShareTargetSheet extends StatefulWidget {
  const _ShareTargetSheet({required this.chats, required this.meId});

  final List<ChatSummary> chats;
  final String meId;

  @override
  State<_ShareTargetSheet> createState() => _ShareTargetSheetState();
}

class _ShareTargetSheetState extends State<_ShareTargetSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ChatSummary> get _visible {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return widget.chats;
    return widget.chats.where((ChatSummary chat) {
      return chat.titleFor(widget.meId).toLowerCase().contains(query);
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
                Text('ابعت لمين؟', style: context.typography.dialogTitle),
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
                prefixIcon: Icon(Icons.search, size: Sizes.iconMd),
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
                    itemBuilder: (BuildContext context, int index) {
                      final chat = chats[index];
                      return ListTile(
                        // المواصفة: صف 76 بحشوة H16 V10 وأفاتار 52.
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
                        leading: CircleAvatar(
                          radius: Sizes.avatarMd / 2,
                          backgroundColor: context.colors.primary
                              .withValues(alpha: 0.12), // design-lint: ok — مؤقت، مش حركة
                          child: Icon(
                            chat.isGroup
                                ? Icons.groups_rounded
                                : Icons.person_rounded,
                            size: Sizes.iconMd,
                            color: context.colors.primary,
                          ),
                        ),
                        title: Text(
                          chat.titleFor(widget.meId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.typography.body,
                        ),
                        onTap: () => Navigator.of(context).pop(chat),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

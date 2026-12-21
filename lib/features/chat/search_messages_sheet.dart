import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/ar_text.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/message.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_empty_state.dart';
import '../common/highlighted_text.dart';

/// ورقة البحث داخل المحادثة: تكتب، تشوف النتايج، تدوس على واحدة.
class SearchMessagesSheet extends StatefulWidget {
  const SearchMessagesSheet({
    super.key,
    required this.repository,
    required this.chatId,
    this.localMessages = const <ChatMessage>[],
  });

  final ChatRepository repository;
  final String chatId;

  /// الرسايل المحمّلة للمحادثة (اللي على الشاشة دلوقتي).
  ///
  /// البحث المحلي فيها بيرجّع نتايج في نفس اللحظة قبل ما السيرفر يرد،
  /// وبيعوّض أي مطابقة قديمة السيرفر ما رجّعهاش. من غيرها المستخدم بيستنى
  /// نداء شبكة كامل عشان يشوف حاجة هو شايفها أصلًا.
  final List<ChatMessage> localMessages;

  @override
  State<SearchMessagesSheet> createState() => _SearchMessagesSheetState();
}

class _SearchMessagesSheetState extends State<SearchMessagesSheet> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;

  /// آخر استعلام اتبعت — أي رد مش بتاعه بيترمي.
  String _activeQuery = '';
  List<ChatMessage> _results = const <ChatMessage>[];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(value)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
  }

  Future<void> _run(String value) async {
    final text = value.trim();
    if (text.isEmpty) {
      if (mounted) {
        setState(() {
          _results = const <ChatMessage>[];
          _error = null;
          _busy = false;
        });
      }
      return;
    }
    // كل نتيجة بترتبط بالاستعلام اللي جابها: لو المستخدم كتب حاجة تانية
    // قبل ما الرد يوصل، الرد القديم بيترمي. من غير كده نتيجة قديمة (فاضية
    // غالبًا) كانت بتكتب فوق نتيجة صح، والبحث كان بيقول «مفيش» وهو غلط.
    _activeQuery = text;
    // المحلي الأول: نفس اللحظة، من غير شبكة.
    final local = _searchLocal(text);
    setState(() {
      _results = local;
      _busy = true;
      _error = null;
    });
    try {
      final found = await widget.repository.searchMessages(
        chatId: widget.chatId,
        query: text,
      );
      if (!mounted || _activeQuery != text) return;
      setState(() {
        _results = _merge(local, found);
        _busy = false;
      });
    } catch (e) {
      if (!mounted || _activeQuery != text) return;
      setState(() {
        _busy = false;
        // لو عندنا نتايج محلية، الخطأ مش مهم للمستخدم — النتايج ظاهرة.
        _error = local.isEmpty ? AuthService.arabicError(e) : null;
      });
    }
  }

  /// بحث في الرسايل المحمّلة. المطابقة على النص المطبَّع، فـ«احمد» بيلاقي
  /// «أحمد»، و«2024» بيلاقي «٢٠٢٤».
  List<ChatMessage> _searchLocal(String text) {
    final found = <ChatMessage>[
      for (final m in widget.localMessages)
        if (!m.isDeleted && ArText.matches(m.content, text)) m,
    ];
    found.sort((a, b) => b.seq.compareTo(a.seq));
    return found.take(50).toList();
  }

  /// دمج المحلي مع السيرفر: الرسالة الواحدة تظهر مرة واحدة، والأحدث فوق.
  static List<ChatMessage> _merge(
    List<ChatMessage> local,
    List<ChatMessage> remote,
  ) {
    final byId = <String, ChatMessage>{};
    for (final m in remote) {
      byId[m.id] = m;
    }
    for (final m in local) {
      // النسخة المحلية هي أحدث حالة (بتتحدّث مع كل تعديل على الشاشة).
      byId.putIfAbsent(m.id, () => m);
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.seq.compareTo(a.seq));
    return merged.take(50).toList();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final texts = context.texts;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.7,
        child: Column(
          children: [
            // حقل بحث pill بارتفاع 40 زي شاشة البحث في مواصفات التصميم.
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.spacing.lg,
                context.spacing.md,
                context.spacing.lg,
                context.spacing.sm,
              ),
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: _onChanged,
                style: texts.bodyLarge,
                decoration: InputDecoration(
                  hintText: 'دوّر في الرسايل',
                  hintStyle: texts.bodyLarge?.copyWith(color: context.colors.textDisabled),
                  prefixIcon: Icon(Icons.search, color: context.colors.textSecondary),
                  filled: true,
                  fillColor: context.colors.card,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: context.spacing.md,
                    vertical: context.spacing.md,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.radii.pill),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.radii.pill),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.radii.pill),
                    borderSide: BorderSide(color: context.colors.primary),
                  ),
                ),
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            if (_error != null)
              Padding(
                padding: EdgeInsets.all(context.spacing.lg),
                child: Text(_error!, style: texts.bodySmall),
              ),
            Expanded(
              child: _results.isEmpty
                  ? AppEmptyState(
                      icon: _query.text.trim().isEmpty
                          ? Icons.search
                          : Icons.search_off_rounded,
                      title: _query.text.trim().isEmpty
                          ? 'دوّر في المحادثة'
                          : 'مفيش نتايج',
                      description: _query.text.trim().isEmpty
                          ? 'اكتب كلمة أو جزء من رسالة، وهتلاقي كل مكان '
                              'اتقالت فيه.'
                          : 'مفيش رسالة فيها «${_query.text.trim()}». جرّب '
                              'كلمة أقصر أو جزء منها.',
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (_, index) {
                        final m = _results[index];
                        final local = m.createdAt.toLocal();
                        final clock =
                            '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
                        return ListTile(
                          // الكلمة المطابقة بتتظلل: من غيرها المستخدم مش
                          // عارف ليه النتيجة دي ظهرت.
                          title: HighlightedText(
                            m.content,
                            query: _activeQuery,
                            style: texts.bodyLarge,
                          ),
                          subtitle: Text(
                            '${local.day}/${local.month} · $clock',
                            style: texts.labelSmall?.copyWith(
                              color: context.colors.textSecondary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(m),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

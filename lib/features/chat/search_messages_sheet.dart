import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/message.dart';
import '../../theme/app_theme.dart';

/// ورقة البحث داخل المحادثة: تكتب، تشوف النتايج، تدوس على واحدة.
class SearchMessagesSheet extends StatefulWidget {
  const SearchMessagesSheet({
    super.key,
    required this.repository,
    required this.chatId,
  });

  final ChatRepository repository;
  final String chatId;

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
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(value)); // design-lint: ok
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
    setState(() {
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
        _results = found;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || _activeQuery != text) return;
      setState(() {
        _busy = false;
        _error = AuthService.arabicError(e);
      });
    }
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
                  ? Center(
                      child: Text(
                        _query.text.trim().isEmpty
                            ? 'اكتب كلمة وانا أدوّر'
                            : 'مفيش رسايل فيها الكلمة دي',
                        style: texts.bodyMedium,
                      ),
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
                          title: _highlighted(
                            context,
                            m.content,
                            _activeQuery,
                            texts.bodyLarge,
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

/// نص الرسالة مع تظليل كل ظهور لكلمة البحث.
///
/// بنلفّ الجزء المطابق في `TextSpan` بخلفية خفيفة + وزن أعلى، والباقي
/// عادي. لو الكلمة مش موجودة (تطبيع عربي مختلف) بنرجع النص زي ما هو.
Widget _highlighted(
  BuildContext context,
  String text,
  String query,
  TextStyle? base,
) {
  final needle = query.trim();
  if (needle.isEmpty) return Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: base);
  final lower = text.toLowerCase();
  final target = needle.toLowerCase();
  final spans = <TextSpan>[];
  var start = 0;
  while (true) {
    final hit = lower.indexOf(target, start);
    if (hit < 0) break;
    if (hit > start) {
      spans.add(TextSpan(text: text.substring(start, hit)));
    }
    spans.add(TextSpan(
      text: text.substring(hit, hit + target.length),
      style: TextStyle(
        backgroundColor: context.colors.primary.withValues(alpha: 0.22),
        fontWeight: FontWeight.w700,
      ),
    ));
    start = hit + target.length;
  }
  if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
  if (spans.isEmpty) {
    return Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: base);
  }
  return RichText(
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    textDirection: Directionality.of(context),
    text: TextSpan(style: base, children: spans),
  );
}

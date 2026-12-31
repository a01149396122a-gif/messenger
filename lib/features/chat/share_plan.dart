import '../../domain/models/message.dart';

/// خطة مشاركة المحدد في المعرض: **عنصر واحد** يمشي على المسار القديم،
/// **أكتر من واحد** يمشي على `shareMediaMultiple`.
///
/// ليه ملف لوحده: القرار ده هو اللي العيب كان فيه (كان بيمسك أول عنصر
/// ويسكت)، ومحتاج تست من غير ما نبني شاشة كاملة.
class SharePlan {
  const SharePlan({required this.paths, required this.names});

  /// مسارات المرفقات (نفس ترتيب [names]).
  final List<String> paths;

  /// أسماء الملفات اللي بتتعرض للمشارك.
  final List<String> names;

  bool get isMultiple => paths.length > 1;

  /// `null` لو مفيش ولا عنصر عنده مرفق — الشاشة بتقول للمستخدم كده.
  static SharePlan? from(Iterable<ChatMessage> messages) {
    final List<String> paths = <String>[];
    final List<String> names = <String>[];
    for (final ChatMessage message in messages) {
      final String? path = message.attachmentPath;
      if (path == null || path.isEmpty) continue;
      paths.add(path);
      names.add(_nameFor(message, path));
    }
    if (paths.isEmpty) return null;
    return SharePlan(paths: paths, names: names);
  }

  static String _nameFor(ChatMessage message, String path) {
    final int slash = path.lastIndexOf('/');
    final String base = slash >= 0 ? path.substring(slash + 1) : path;
    if (base.isNotEmpty) return base;
    return '${message.id}.bin';
  }
}

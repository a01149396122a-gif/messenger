import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../design/numerals.dart';
import '../../theme/chat_colors.dart';
import '../../theme/design_tokens.dart';
import 'cached_media_image.dart';

/// بطاقة المستند جوه الفقاعة — زي واتساب ٢٠٢٦.
///
/// كل رقم هنا مقاس من لقطة المستخدم الحقيقية (1080×2400) ومنسوب بـ
/// `dp = px × 412 / 1080`، مش تخمين:
///
/// | العنصر                       | px    | dp   |
/// |------------------------------|-------|------|
/// | عرض المعاينة                  | 666   | 254  |
/// | ارتفاع المعاينة               | 221   | 84.3 (نسبة 3.01) |
/// | حشوة المعاينة عن حرف الفقاعة  | 10    | 3.8 → 4 |
/// | استدارة المعاينة              | ~42   | 16   |
/// | لوح الاسم والبيانات           | 666×147 | 254×56 |
/// | استدارة اللوح                 | ~20   | 8    |
/// | اسم الملف (ارتفاع الحروف)     | 38    | 14.5 → 15sp |
/// | سطر البيانات (عدد/حجم/صيغة)   | 28    | 10.7 → 12sp |
/// | الفاصل بين الاسم والبيانات    | 26    | 10   |
/// | حشوة اللوح فوق/تحت            | 32/25 | 12/9.5 |
/// | من اللوح لسطر الوقت           | 32    | 12   |
/// | من سطر الوقت لحرف الفقاعة     | 30    | 11.5 |
///
/// استدارة المعاينة 16 = استدارة الفقاعة 12 + الحشوة 4: الزوايا مركزية
/// (concentric)، فالمعاينة ما بتبانش مكسورة جوه حرف الفقاعة.
abstract final class DocCardMetrics {
  /// أوسع عرض للبطاقة (666px). البطاقة بتاخد الأصغر من ده ومن المتاح.
  static const double width = 254;

  /// نسبة المعاينة: 666 / 221.
  static const double previewAspect = 3.014;

  /// حشوة المعاينة واللوح عن حرف الفقاعة (10px).
  static const double inset = 4;

  static const double previewRadius = Corners.large;
  static const double panelRadius = Corners.small;

  /// المسافة بين المعاينة واللوح (2px).
  static const double previewGap = 1;

  static const double nameSize = 15;
  static const double metaSize = 12;
  static const double nameGap = 10;
  static const double panelPadTop = 12;
  static const double panelPadBottom = 10;
  static const double panelPadSide = 12;

  /// أيقونة نوع الملف جنب الاسم (18dp).
  static const double typeIcon = 18;

  /// مركز أيقونة النوع رأسياً جوه مساحة المعاينة (نص ارتفاعها).
  /// حلقة الرفع بتتحط عليه بالظبط، فما بتغطّيش اسم الملف ولا بياناته.
  static const double iconCenterY = (width / previewAspect) / 2;

  /// حشوة سطر الوقت جوه البطاقة لما الوقت يبقى تحتها.
  static const EdgeInsetsDirectional metaPad =
      EdgeInsetsDirectional.fromSTEB(
        Space.u8,
        Space.u12,
        Space.u8,
        Space.u10,
      );
}

/// بطاقة مستند: معاينة بيضاء فوق، وتحتها اسم الملف وسطر البيانات.
///
/// بتشتغل على أي ملف: الصورة بتتعرض نفسها، وغيرها بيتعرض كورقة بيضاء
/// بأيقونة نوعه. الفتح نفسه مسؤولية الشات ([onTap]).
class ChatDocumentCard extends StatelessWidget {
  const ChatDocumentCard({
    super.key,
    required this.name,
    required this.mine,
    required this.onTap,
    this.mime,
    this.sizeLabel = '',
    this.path,
    this.pageCount,
    this.meta,
    this.flush = false,
  });

  /// اسم الملف الخام من الميتاداتا — بيتنضّف في [displayName].
  final String name;

  final bool mine;

  /// فتح الملف — الشات هو اللي بيعرف يجيب اللينك الموقّع.
  final VoidCallback onTap;

  final String? mime;
  final String sizeLabel;

  /// مسار الملف في التخزين. منه بنقرا عدد الصفحات (PDF) والمعاينة (صورة).
  final String? path;

  /// عدد الصفحات لو معروف من برّه؛ غير كده البطاقة بتحاول تقراه من الملف.
  final int? pageCount;

  /// الوقت والتكات. لما تيجي بتتعرض جوه البطاقة تحت اللوح — زي اللقطة.
  final Widget? meta;

  /// الفقاعة من غير حشوة (ملف لوحده من غير نص): البطاقة بتحط حشوتها بنفسها.
  final bool flush;

  /// الاسم اللي بيتعرض فعلًا (بعد فك ترميز UTF-8 وتجريد U+FFFD).
  String get displayName => cleanFileName(name);

  /// الصيغة اللي بتتعرض في سطر البيانات: PDF / DOCX / PNG …
  String get formatLabel => fileFormatLabel(displayName, mime);

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    final double pad = flush ? DocCardMetrics.inset : 0;
    final Color panelColor = mine ? c.quoteOutBg : c.quoteInBg;
    final Color textColor = mine ? c.outgoingText : c.incomingText;
    final Color metaColor = mine ? c.outgoingTime : c.incomingTime;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: DocCardMetrics.width),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(pad, pad, pad, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(DocCardMetrics.previewRadius),
                // سقف صريح للارتفاع: مع AspectRatio لوحده، أي سياق بيدي
                // عرض غير محدود بيخلّي المعاينة تاخد ارتفاع الشاشة كلها
                // (المستطيل الرمادي ٢٥٤×٥٠٠ اللي المستخدم شافه). السقف ده
                // بيضمن إن البطاقة دايمًا بمقاسها مهما كانت القيود.
                // ارتفاع **ثابت** مش أقصى ارتفاع: ConstrainedBox جوه عمود
                // جوه قايمة بياخد أقصى ارتفاع متاح (لا نهائي في القايمة)،
                // وAspectRatio بيتوسّع معاه — فالفقاعة كانت توصل ٦٤٥px
                // والقايمة ٨٦٦ ألف px. SizedBox بارتفاع محسوب مستحيل يتمدد.
                child: SizedBox(
                  width: DocCardMetrics.width,
                  height: DocCardMetrics.width / DocCardMetrics.previewAspect,
                  child: _Preview(
                    path: path,
                    mime: mime,
                    format: formatLabel,
                    onTap: onTap,
                  ),
                ),
              ),
            ),
            const SizedBox(height: DocCardMetrics.previewGap),
            Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: pad),
              child: Container(
                decoration: BoxDecoration(
                  color: panelColor,
                  borderRadius: BorderRadius.circular(DocCardMetrics.panelRadius),
                ),
                padding: const EdgeInsetsDirectional.fromSTEB(
                  DocCardMetrics.panelPadSide,
                  DocCardMetrics.panelPadTop,
                  DocCardMetrics.panelPadSide,
                  DocCardMetrics.panelPadBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // الاسم عند بداية السطر (يمين في RTL) وأيقونة النوع على
                    // الحرف التاني — نفس ترتيب اللقطة.
                    Row(
                      // الاسم والأيقونة كتلة واحدة على حرف البداية، زي
                      // اللقطة — الأيقونة جنب الاسم مش على الطرف التاني.
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            displayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            // الاتجاه من اسم الملف نفسه: الاسم اللاتيني كان
                            // بيتعرض بترتيب RTL وبيتقصّ من أوله.
                            textDirection: _nameDirection(context, displayName),
                            style: TextStyle(
                              fontSize: DocCardMetrics.nameSize, // design-lint: ok (مقاس من اللقطة)
                              height: 1.15,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.u8),
                        Icon(
                          fileTypeIcon(formatLabel),
                          size: DocCardMetrics.typeIcon, // design-lint: ok (مقاس من اللقطة)
                          // لون النوع مش لون النص: اللقطة فيها أيقونة PDF
                          // حمرا جنب الاسم، مش رمادية زي باقي السطر.
                          color: fileTypeColor(formatLabel),
                        ),
                      ],
                    ),
                    const SizedBox(height: DocCardMetrics.nameGap),
                    _MetaLine(
                      pageCount: pageCount,
                      path: path,
                      format: formatLabel,
                      sizeLabel: sizeLabel,
                      color: metaColor,
                    ),
                  ],
                ),
              ),
            ),
            if (meta != null)
              Padding(
                padding: DocCardMetrics.metaPad,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  widthFactor: 1,
                  child: meta,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// المعاينة: الصورة نفسها لو الملف صورة، وإلا ورقة بيضاء بأيقونة النوع.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.path,
    required this.mime,
    required this.format,
    required this.onTap,
  });

  final String? path;
  final String? mime;
  final String format;
  final VoidCallback onTap;

  bool get _isImage {
    final String m = (mime ?? '').toLowerCase();
    if (m.startsWith('image/')) return true;
    const List<String> exts = <String>['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'];
    return exts.contains(format.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    final String? p = path;
    if (_isImage && p != null) {
      return GestureDetector(
        onTap: onTap,
        // `path` مسار تخزين جوه الباكت مش ملف على الجهاز، فـ`Image.file`
        // كان بيفشل دايمًا والبطاقة تطلع ورقة بيضاء. CachedMediaImage
        // بتحوّل المسار لملف محلي (وبتنزّله) زي فقاعة الصورة بالظبط.
        child: CachedMediaImage(
          path: p,
          alwaysLoad: true,
          decodeWidth: DocCardMetrics.width,
          fit: BoxFit.cover,
          // ملف مش موجود أو مش صورة: الورقة البيضاء بدل مربع أحمر.
          errorWidget: _sheet(c),
        ),
      );
    }
    return _sheet(c);
  }

  /// ورقة بيضاء: نفس مقاس معاينة واتساب، والمحتوى رمز النوع بدل صفحة PDF
  /// حقيقية (التطبيق مفيهوش راسم PDF — شوف التقرير).
  Widget _sheet(AppChatColors c) {
    return Container(
      color: const Color(0xFFFFFFFF), // design-lint: ok (المعاينة ورقة بيضاء زي واتساب)
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            fileTypeIcon(format),
            size: Space.u40,
            color: c.secondaryText,
          ),
          const SizedBox(height: Space.u6),
          Text(
            format,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: DocCardMetrics.metaSize, // design-lint: ok (مقاس من اللقطة)
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: c.secondaryText,
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر البيانات: «٣٦ صفحة • ٢٠٨ م.ب • PDF».
///
/// عدد الصفحات بيتقرا من الملف لو موجود (PDF)؛ لو مش معروف السطر بيتعرض
/// من غيره بدل ما يبان «؟ صفحة».
class _MetaLine extends StatefulWidget {
  const _MetaLine({
    required this.pageCount,
    required this.path,
    required this.format,
    required this.sizeLabel,
    required this.color,
  });

  final int? pageCount;
  final String? path;
  final String format;
  final String sizeLabel;
  final Color color;

  @override
  State<_MetaLine> createState() => _MetaLineState();
}

class _MetaLineState extends State<_MetaLine> {
  /// عدد الصفحات اللي اتحسب. بيبدأ من اللي جاهز (من برّه أو من الكاش)،
  /// وبيتحدّث لما القراءة تخلص — من غير ما الـbuild يستنى قرص.
  int? _pages;

  @override
  void initState() {
    super.initState();
    _pages = widget.pageCount ?? cachedDocumentPageCount(widget.path);
    unawaited(_loadPages());
  }

  @override
  void didUpdateWidget(_MetaLine old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path && old.pageCount == widget.pageCount) return;
    _pages = widget.pageCount ?? cachedDocumentPageCount(widget.path);
    unawaited(_loadPages());
  }

  /// قراءة عدد الصفحات في الخلفية مرة واحدة لكل مسار.
  ///
  /// قبل كده كان [documentPageCountAsync] بيتنادى من الـbuild وبيقرا لحد
  /// ٥١٢ ك.ب **متزامن**: أول رسم لفقاعة PDF كان بيقف على القرص، ومع كل
  /// rebuild بيتقرا تاني لو الكاش اتفضّى.
  Future<void> _loadPages() async {
    if (_pages != null || widget.pageCount != null) return;
    final int? n = await documentPageCountAsync(widget.path);
    if (!mounted || n == null || n == _pages) return;
    setState(() => _pages = n);
  }

  @override
  Widget build(BuildContext context) {
    final int? pages = _pages;
    final String format = widget.format;
    final String sizeLabel = widget.sizeLabel;
    final Color color = widget.color;
    final List<String> parts = <String>[
      if (pages != null && pages > 0) '${Ar.number(pages)} صفحة',
      if (sizeLabel.isNotEmpty) sizeLabel,
      format,
    ];
    return Text(
      parts.join(' • '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: DocCardMetrics.metaSize, // design-lint: ok (مقاس من اللقطة)
        height: 1.1,
        color: color,
      ),
    );
  }
}

/// لون أيقونة نوع الملف — من لقطة المستخدم: أيقونة PDF حمرا.
///
/// اللون بيخص النوع نفسه مش الفقاعة، فما بيتغيّرش بين الواردة والصادرة،
/// زي أيقونة المرفق في واتساب.
Color fileTypeColor(String format) {
  switch (format.toUpperCase()) {
    case 'PDF':
      return const Color(0xFFF15C6D); // design-lint: ok (لون نوع الملف من اللقطة)
    case 'DOC':
    case 'DOCX':
    case 'RTF':
    case 'TXT':
      return const Color(0xFF5AA9E6); // design-lint: ok (لون نوع الملف)
    case 'XLS':
    case 'XLSX':
    case 'CSV':
      return const Color(0xFF3FBF7F); // design-lint: ok (لون نوع الملف)
    case 'PPT':
    case 'PPTX':
      return const Color(0xFFE8833A); // design-lint: ok (لون نوع الملف)
    case 'ZIP':
    case 'RAR':
    case '7Z':
      return const Color(0xFFE0A63C); // design-lint: ok (لون نوع الملف)
    default:
      return const Color(0xFF8FAEA2); // design-lint: ok (لون النوع الافتراضي)
  }
}

/// أيقونة نوع الملف.
IconData fileTypeIcon(String format) {
  switch (format.toUpperCase()) {
    case 'PDF':
      return Icons.picture_as_pdf_outlined;
    case 'DOC':
    case 'DOCX':
    case 'RTF':
    case 'TXT':
      return Icons.description_outlined;
    case 'XLS':
    case 'XLSX':
    case 'CSV':
      return Icons.table_chart_outlined;
    case 'PPT':
    case 'PPTX':
      return Icons.slideshow_outlined;
    case 'ZIP':
    case 'RAR':
    case '7Z':
      return Icons.folder_zip_outlined;
    case 'PNG':
    case 'JPG':
    case 'JPEG':
    case 'WEBP':
    case 'GIF':
      return Icons.image_outlined;
    default:
      return Icons.insert_drive_file_outlined;
  }
}

/// اسم الملف اللي بيتعرض: بيفك ترميز UTF-8 اللي اتقرا كأنه Latin-1،
/// وبيشيل حروف الاستبدال U+FFFD اللي بتطلع مكان البايتات اللي فشلت.
///
/// العطل اللي اتصلح: أسماء عربية كانت بتوصل «Ù‚Ø¶Ø§ÙŠØ§» أو فيها «\uFFFD»،
/// فالمستخدم كان بيشوف اسم ملف مش بتاعه.
String cleanFileName(String raw) {
  String s = raw.replaceAll('\uFFFD', '').trim();
  if (s.isEmpty) return 'ملف';
  // فك الترميز ممكن يكون غلط في الاتجاه التاني، فبنجرّبه بس لما النص
  // ممكن يكون UTF-8 مقروء غلط: بايتات عادية (<=0xFF) أو الحروف اللي
  // cp1252 بيحطها مكان 0x80–0x9F.
  final List<int>? bytes = _asSingleBytes(s);
  if (bytes != null && bytes.any((int b) => b >= 0x80)) {
    try {
      final String fixed = utf8.decode(bytes);
      final bool looksFixed = !fixed.contains('\uFFFD') && fixed.trim().isNotEmpty;
      // لو النص الأصلي فيه حروف لاتينية مش من عائلة mojibake (زي «café»)،
      // الفك هيطلع رموز غريبة — فبنقبل النتيجة بس لو بقت أقرب للعربي.
      if (looksFixed && _arabicScore(fixed) >= _arabicScore(s)) {
        s = fixed.trim();
      }
    } on FormatException {
      // مش UTF-8 مغلوط: الاسم زي ما هو أحسن من اسم اتخرّب.
    }
  }
  return s;
}

/// بايت واحد لكل حرف، أو null لو النص فيه حروف مش من عائلة البايت الواحد.
///
/// لازم كده مش `latin1.encode`: أسماء الملفات اللي بتوصل مشوّهة بتبقى
/// متقرّبة بـcp1252 كمان (0x82 بيطلع «‚» U+201A مش U+0082)، و`latin1.encode`
/// بيرمي على أي حرف فوق 0xFF.
List<int>? _asSingleBytes(String s) {
  final List<int> out = <int>[];
  for (final int u in s.runes) {
    if (u <= 0xFF) {
      out.add(u);
      continue;
    }
    final int? b = _cp1252Reverse[u];
    if (b == null) return null;
    out.add(b);
  }
  return out;
}

/// حروف cp1252 في نطاق 0x80–0x9F → البايت الأصلي.
const Map<int, int> _cp1252Reverse = <int, int>{
  0x20AC: 0x80, 0x201A: 0x82, 0x0192: 0x83, 0x201E: 0x84,
  0x2026: 0x85, 0x2020: 0x86, 0x2021: 0x87, 0x02C6: 0x88,
  0x2030: 0x89, 0x0160: 0x8A, 0x2039: 0x8B, 0x0152: 0x8C,
  0x017D: 0x8E, 0x2018: 0x91, 0x2019: 0x92, 0x201C: 0x93,
  0x201D: 0x94, 0x2022: 0x95, 0x2013: 0x96, 0x2014: 0x97,
  0x02DC: 0x98, 0x2122: 0x99, 0x0161: 0x9A, 0x203A: 0x9B,
  0x0153: 0x9C, 0x017E: 0x9E, 0x0178: 0x9F,
};

int _arabicScore(String s) {
  int score = 0;
  for (final int u in s.codeUnits) {
    if (u >= 0x0600 && u <= 0x06FF) score += 2; // عربي
    if (u >= 0xFE70 && u <= 0xFEFF) score += 2; // أشكال عربية
    if (u >= 0x80 && u <= 0xFF) score -= 1; // بايتات mojibake
  }
  return score;
}

/// صيغة الملف من الاسم، وبعدها من الـmime لو الاسم من غير امتداد.
String fileFormatLabel(String name, String? mime) {
  final int dot = name.lastIndexOf('.');
  if (dot > 0 && dot < name.length - 1) {
    final String ext = name.substring(dot + 1).toUpperCase();
    if (ext.length <= 5 && RegExp(r'^[A-Z0-9]+$').hasMatch(ext)) return ext;
  }
  final String m = (mime ?? '').toLowerCase();
  if (m.contains('/')) {
    final String sub = m.split('/').last.toUpperCase();
    if (sub.isNotEmpty) return sub;
  }
  return 'FILE';
}

/// عدد صفحات PDF — قراءة مباشرة من الملف من غير مكتبة رسم.
///
/// بنقرا أول وآخر ٢٥٦ ك.ب (مش الملف كله: ملف ٢٠٨ م.ب كان هيتقرا في الرام
/// عشان رقم واحد) وبناخد أكبر `/Count` في شجرة الصفحات، وإلا بنعدّ
/// `/Type /Page`. تقديري بطبيعته: لو الرقم مش واضح بنرجّع null والسطر
/// بيتعرض من غيره بدل ما يعرض رقم غلط.
///
/// القراءة غير متزامنة: الكمية محدودة (٥١٢ ك.ب في أسوأ حالة) بس مش
/// المفروض تتقرا جوه الـbuild. قبل كده كانت `readSync` بتوقف أول رسم
/// لفقاعة PDF على القرص. دلوقتي [_MetaLine] بيقرا في الخلفية وبيتحدّث
/// لما الرقم يوصل، والكاش لكل مسار بيمنع أي قراءة تانية.
Future<int?> documentPageCountAsync(String? path, {int window = 256 << 10}) async {
  if (path == null || path.isEmpty) return null;
  if (_pageCountCache.containsKey(path)) return _pageCountCache[path];
  // `path` مسار تخزين جوه الباكت مش ملف على الجهاز، فـ`File(path)` كان
  // بيفشل دايمًا وعدد الصفحات ما كانش بيظهر أبدًا. بنقرا الملف المحلي من
  // الكاش لو اتنزّل، ولو لسه مش متنزّل مفيش رقم والسطر بيتعرض من غيره.
  File? local;
  try {
    local = await MediaCache.instance.lookup(path);
  } catch (_) {
    // على الويب مفيش ملفات على القرص: مفيش عدد صفحات يتقرا.
    local = null;
  }
  int? pages;
  try {
    if (local != null && await local.exists()) {
      final int len = await local.length();
      if (len > 0) {
        final RandomAccessFile raf = await local.open();
        try {
          final int head = len < window ? len : window;
          pages = _pdfPages(
              latin1.decode(await raf.read(head), allowInvalid: true));
          if (pages == null && len > head) {
            await raf.setPosition(len - window);
            pages = _pdfPages(
              latin1.decode(await raf.read(window), allowInvalid: true),
            );
          }
        } finally {
          await raf.close();
        }
      }
    }
  } on FileSystemException {
    // ملف مقفول أو اتشال في النص: مفيش رقم، والسطر بيتعرض من غيره.
    pages = null;
  }
  _pageCountCache[path] = pages;
  // سقف للكاش: كل ملف بيتفتح بيسيب مسار للأبد، والمسار بيشاور على ملف
  // ممكن يكون اتمسح من زمان. أول ما نعدّي السقف بنطرد أقدم مسار.
  while (_pageCountCache.length > _maxPageCountEntries) {
    _pageCountCache.remove(_pageCountCache.keys.first);
  }
  return pages;
}

/// اللي اتحسب خلاص بس — للـbuild. مش بيفتح أي ملف: قبل ما القراءة تخلص
/// بيرجع null والسطر بيتعرض من غير عدد الصفحات.
int? cachedDocumentPageCount(String? path) =>
    path == null ? null : _pageCountCache[path];

/// أقصى عدد ملفات محفوظة في كاش عدد الصفحات.
const int _maxPageCountEntries = 200;

final Map<String, int?> _pageCountCache = <String, int?>{};

// الأنماط مرة واحدة على مستوى الملف: بناء [RegExp] جوه الـbuild لكل فقاعة
// PDF كان بيكمّل النمط كل مرة.
final RegExp _pdfCountPattern = RegExp(r'/Count\s+(\d+)');
final RegExp _pdfPagePattern = RegExp(r'/Type\s*/Page[^s]');

int? _pdfPages(String text) {
  int? max;
  for (final RegExpMatch m in _pdfCountPattern.allMatches(text)) {
    final int? n = int.tryParse(m.group(1) ?? '');
    if (n != null && (max == null || n > max)) max = n;
  }
  if (max != null && max > 0) return max;
  // مفيش /Count: عدّ الصفحات نفسها (/Type /Page مش /Pages).
  final int n = _pdfPagePattern.allMatches(text).length;
  return n > 0 ? n : null;
}

/// اتجاه اسم الملف من أول حرف قوي فيه، مش من لغة الواجهة.
///
/// اسم لاتيني جوه واجهة عربية كان بيتعرض بترتيب RTL وبيتقصّ بـ«…» من أول
/// الاسم بدل آخره. الأرقام والإيموجي وعلامات الترقيم محايدة في خوارزمية
/// الـbidi، فلو مفيش حرف قوي بنرجع لاتجاه الواجهة.
TextDirection _nameDirection(BuildContext context, String name) {
  for (final int rune in name.runes) {
    if ((rune >= 0x0590 && rune <= 0x08FF) ||
        (rune >= 0xFB1D && rune <= 0xFDFF) ||
        (rune >= 0xFE70 && rune <= 0xFEFF)) {
      return TextDirection.rtl;
    }
    if ((rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        (rune >= 0x00C0 && rune <= 0x024F) ||
        (rune >= 0x0370 && rune <= 0x04FF)) {
      return TextDirection.ltr;
    }
  }
  return Directionality.of(context);
}

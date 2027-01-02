import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../data/image_compressor.dart';
import '../../data/status_media.dart';
import '../../data/video_meta.dart';
import '../../data/status_repository.dart';
import '../../domain/models/status.dart';
import '../../design/widgets/platform_view_slot.dart';
import '../../design/widgets/video_surface.dart';
import '../../theme/status_tokens.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';

/// نشر حالة: نص على خلفية لونية، أو صورة مع تعليق.
///
/// الشاشة بترجع `true` لما النشر ينجح، عشان الشريط يعيد القراءة فورًا.
/// أقصى طول لتعليق الحالة — نفس حد القاعدة (`statuses.caption_len` = ٣٠٠).
const int kStatusCaptionMaxLength = 300;

class StatusComposerScreen extends StatefulWidget {
  const StatusComposerScreen({
    super.key,
    required this.repository,
    this.pickMedia,
    this.maxTextLength = 700,
  });

  final StatusRepository repository;

  /// للاختبارات: بديل عن معرض الصور/الفيديو الحقيقي.
  final Future<StatusMediaBytes?> Function({bool video})? pickMedia;

  final int maxTextLength;

  @override
  State<StatusComposerScreen> createState() => _StatusComposerScreenState();
}

class _StatusComposerScreenState extends State<StatusComposerScreen> {
  final TextEditingController _text = TextEditingController();
  final TextEditingController _caption = TextEditingController();
  final FocusNode _textFocus = FocusNode();
  final FocusNode _captionFocus = FocusNode();

  int _colorIndex = 0;
  StatusMediaBytes? _picked;
  bool _publishing = false;
  bool _previewing = false;
  String? _error;

  /// مقبض إلغاء الرفع الجاري. لو المستخدم قفل الشاشة أو رجع، الرفع بيتقطع
  /// فعلًا ومفيش حالة بتتنشر بعدها.
  StatusUploadAbort? _uploadAbort;

  /// سطر «مين هيشوف الحالة» — null لحد ما نعرف الإعداد (أو لو مقدرناش).
  String? _audience;

  /// مدة الفيديو بالملي ثانية — بتتجاب من معاينة الفيديو وبتتحط في صف
  /// الحالة (`duration_ms`)، عشان العارض يعرف يشغّلها لآخرها.
  int? _videoDurationMs;
  int? _videoWidth;
  int? _videoHeight;

  bool get _isImage => _picked != null;
  bool get _isVideo => _picked?.isVideo ?? false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAudience());
  }

  /// الجمهور المتوقع: المستخدم لازم يعرف الحالة هتظهر لمين قبل ما ينشر، مش
  /// يكتشف بعدين إنها ظاهرة لناس مش قاصدهم (أو مش ظاهرة لحد خالص).
  Future<void> _loadAudience() async {
    final label = await widget.repository.audienceLabel();
    if (!mounted || label == null) return;
    setState(() => _audience = label);
  }

  @override
  void dispose() {
    // الرفع الجاري بيتقطع مع الشاشة: مفيش Future بيكمّل في الخلفية وينشر
    // حالة المستخدم لغاها.
    _uploadAbort?.abort();
    _uploadAbort = null;
    // أي طريق خروج (زرار، رجوع النظام، تغيير تابات) لازم يعدّي من هنا:
    // بنفصل الحقول عن المحرك قبل ما الكونترولر يتمسح، وإلا عقدة الإدخال
    // بتفضل في شجرة الوصول على شاشات تانية.
    _textFocus.unfocus();
    _captionFocus.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    _text.dispose();
    _caption.dispose();
    _textFocus.dispose();
    _captionFocus.dispose();
    super.dispose();
  }

  bool get _canPublish {
    if (_publishing) return false;
    if (_isImage) {
      // فيديو أطول من الحد مايتنشرش: القيد في الداتابيز بيرفضه، فبنمنعه
      // هنا برسالة مفهومة بدل رحلة رفع كاملة تنتهي بـ«النشر فشل».
      if (_isVideo && (_videoDurationMs ?? 0) > statusVideoMaxMs) return false;
      return true;
    }
    return _text.text.trim().isNotEmpty;
  }

  /// إغلاق الإدخال قبل الخروج من الشاشة.
  ///
  /// على الويب محرك فلاتر بيسيب عنصر input مخفي في الـDOM بيحمل آخر قيمة،
  /// وبيفضل يتقرا كـtextbox في شجرة الوصول حتى بعد ما الشاشة تقفل. الـunfocus
  /// لوحده مش كفاية — لازم نصّرح للمحرك إن الإدخال خلص.
  void _releaseTextInput({bool clear = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (clear) {
      _text.clear();
      _caption.clear();
    }
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  /// اختيار صورة أو فيديو.
  ///
  /// البايتات بتتقرأ من `XFile` — شغالة على الويب والموبايل بنفس الكود،
  /// من غير `dart:io` (اللي بيرمي على الويب).
  Future<StatusMediaBytes?> _defaultPicker({bool video = false}) async {
    final picker = ImagePicker();
    final file = video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(
            source: ImageSource.gallery,
            maxWidth: 1280,
            maxHeight: 1280,
            imageQuality: 80,
          );
    if (file == null) return null;
    // الحجم **قبل** القراءة: قبل كده كان الملف بيتقرا كله في الذاكرة وبعدها
    // الفحص يرفضه، ففيديو ٣٠٠ ميجا كان بيكسر التطبيق على جهاز بذاكرة صغيرة.
    // حد الصورة في الحالة ١٥ ميجا (نفس رقم السيرفر)، والفيديو زي ما هو.
    // الحد القديم (١٥٠) كان بيسمح بملف يترفع كله وينتهي بـ413/رفض تحقق.
    final bool looksVideo = video || isVideoFile(file.name, declared: file.mimeType);
    final int limit = looksVideo ? maxMediaBytes : statusImageMaxBytes;
    if (await file.length() > limit) {
      throw StatusMediaTooLarge(limit: limit);
    }
    final bytes = await file.readAsBytes();
    // النوع من الملف نفسه: ممكن يختار mp4 من مسار الصور.
    final isVideo = video || isVideoFile(file.name, declared: file.mimeType);
    final mime = mediaMimeFor(
      name: file.name,
      declared: file.mimeType,
      video: isVideo,
    );
    // الصور بتتصغّر وتتحول WebP هنا كمان: الحالات بتاخد أكبر الصور، ولو
    // سيبناها زي ما هي بنخسر أكتر توفير في التطبيق كله. الفيديو ليه
    // مساره (حد ٥٠ ميجا) ومش بيتضغط هنا.
    if (!isVideo) {
      final compressed = await _compressStatusImage(file, bytes, mime);
      if (compressed != null) {
        return StatusMediaBytes(
          bytes: compressed.bytes!,
          name: compressed.name,
          mime: compressed.mime,
          previewPath: file.path,
        );
      }
    }
    return StatusMediaBytes(
      bytes: bytes,
      name: file.name,
      mime: mime,
      isVideo: isVideo,
      previewPath: file.path,
    );
  }

  /// ضغط صورة الحالة — من الملف على الموبايل ومن البايتات على الويب.
  ///
  /// بيرجع null لو الضغط مش متاح أو مش مستاهل، واللي بينادي بيرفع الأصل.
  Future<CompressedImage?> _compressStatusImage(
    XFile file,
    Uint8List bytes,
    String mime,
  ) async {
    try {
      if (!kIsWeb && file.path.isNotEmpty) {
        final local = File(file.path);
        if (await local.exists()) {
          return await ImageCompressor.compressFile(
            file: local,
            name: file.name,
            mime: mime,
            size: bytes.length,
          );
        }
      }
      return await ImageCompressor.compressBytes(
        bytes: bytes,
        name: file.name,
        mime: mime,
      );
    } catch (_) {
      return null;
    }
  }

  /// رسالة الحجم: الرقم بيتحسب من الحد اللي اطبق فعلًا، مش نص ثابت — قبل
  /// كده كانت الرسالة بتقول «١٠ ميجا» والحد حاجة تانية خالص.
  /// [kind] هو نوع اللي المستخدم اختاره فعلًا (صورة/فيديو/ملف). قبل كده
  /// كان النوع بيتخمّن من مقارنة الحد بالحد الأقصى للصورة، فلما يختار صورة
  /// فوق الحد برسالة الحد العام كانت بتقول «الملف أكبر من الحد» — والمستخدم
  /// مش عارف أي ملف. النوع بييجي من المسار اللي نادى (`_pick(video:)`).
  static String _tooLargeMessage(int? limit, {String? kind}) {
    final int bytes = limit ?? maxMediaBytes;
    final int mb = bytes ~/ (1024 * 1024);
    final String what =
        kind ?? (bytes == statusImageMaxBytes ? 'الصورة' : 'الملف');
    return '$what أكبر من ${Ar.number(mb)} ميجا';
  }

  /// الحد الموحّد للميديا في التطبيق: ١٥٠ ميجا (قرار صاحب المشروع 2026-12-21).
  static const int maxMediaBytes = 150 * 1024 * 1024;

  /// المعاينة بتغيّر شجرة الواجهة (حقل النص بيتشال ويرجع)، ولازم نقفل
  /// الإدخال قبلها وإلا محرك الويب بيسيب نسخة قديمة من الـinput في الصفحة
  /// والكتابة بتروحلها بدل الحقل الظاهر.
  void _togglePreview() {
    _releaseTextInput();
    setState(() => _previewing = !_previewing);
  }

  Future<void> _pick({bool video = false}) async {
    _releaseTextInput();
    final picker = widget.pickMedia ?? _defaultPicker;
    try {
      StatusMediaBytes? media;
      try {
        media = await picker(video: video);
      } on StatusMediaTooLarge catch (e) {
        if (!mounted) return;
        setState(() => _error =
            _tooLargeMessage(e.limit, kind: video ? 'الفيديو' : 'الصورة'));
        return;
      }
      if (media == null || !mounted) return;
      // أي منتقي (حتى لو رجّع النوع غلط) بنعيد تصنيفه من اسم الملف ونوعه.
      if (!media.isVideo && isVideoFile(media.name, declared: media.mime)) {
        media = StatusMediaBytes(
          bytes: media.bytes,
          name: media.name,
          mime:
              mediaMimeFor(name: media.name, declared: media.mime, video: true),
          isVideo: true,
          previewPath: media.previewPath,
        );
      }
      final int limit =
          media.isVideo ? maxMediaBytes : statusImageMaxBytes;
      if (media.size > limit) {
        setState(() => _error = _tooLargeMessage(limit,
            kind: limit == maxMediaBytes ? 'الفيديو' : 'الصورة'));
        return;
      }
      // الميتاداتا من الملف نفسه قبل أي رفع: لو المشغل فشل أو النشر حصل
      // بسرعة، `duration_ms` و`media_width`/`media_height` لازم يكونوا أرقام.
      final meta = media.isVideo ? readVideoMeta(media.bytes) : null;
      final pickedMs = meta?.durationMs;
      if (media.isVideo && pickedMs != null && pickedMs > statusVideoMaxMs) {
        setState(() {
          _error = statusVideoTooLongMessage;
        });
        return;
      }
      setState(() {
        _picked = media;
        _error = null;
        final ms = meta?.durationMs;
        if (ms != null && ms > 0) _videoDurationMs = ms;
        _videoWidth = meta?.width;
        _videoHeight = meta?.height;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أفتح الملف، جرّب تاني');
    }
  }

  void _removeImage() => setState(() {
        _picked = null;
        _videoDurationMs = null;
        _videoWidth = null;
        _videoHeight = null;
      });

  /// بيقطع الرفع الجاري (زرار الإغلاق أو رجوع النظام).
  void _cancelPublishing() {
    final abort = _uploadAbort;
    if (abort == null) return;
    abort.abort();
    _uploadAbort = null;
  }

  /// هل الحالة الجديدة ظاهرة في القايمة فعلًا بعد الحفظ؟
  ///
  /// `true` لو التحقق نفسه فشل (شبكة/قراءة): الصف رجع من السيرفر فالحفظ
  /// نجح، ومش صح نمنع الخروج بسبب فشل التحقق. `false` بس لما القراءة
  /// نجحت وبرضه مش لاقيين الحالة — ساعتها لازم المستخدم يعرف.
  Future<bool> _isVisibleAfterPublish(String id) async {
    try {
      final feed =
          await widget.repository.loadFeed().timeout(statusPublishTimeout);
      return feed.items.any((item) => item.id == id);
    } catch (_) {
      return true;
    }
  }

  /// كود الخطأ من نصه: SQLSTATE (٥ رموز: رقمين + ٣) أو PostgREST (PGRSTxxx).
  String? _errorCode(Object error) {
    final match = RegExp(r'\b[0-9]{2}[0-9A-Z]{3}\b|PGRST[0-9]{3}')
        .firstMatch(error.toString());
    return match?.group(0);
  }

  Future<void> _publish() async {
    if (!_canPublish) return;
    // حد الداتابيز بيتقاس بعدّ نقاط الكود (char_length)، وعدّاد الواجهة
    // بيعد الحروف المرسومة: إيموجي مركّب واحد ممكن يبقى ٧ نقاط. لو سبناها
    // للداتابيز، الصف بيترفض (23514) والمستخدم يشوف «النشر فشل» من غير
    // ما يعرف السبب.
    if (!_isImage && _text.text.runes.length > widget.maxTextLength) {
      setState(() => _error = 'الحالة أطول من الحد المسموح — قصّرها شوية');
      return;
    }
    final abort = StatusUploadAbort();
    setState(() {
      _publishing = true;
      _error = null;
      _uploadAbort = abort;
    });
    try {
      final media = _picked;
      // الرفع بيتولى مهلته بنفسه من حجم الملف (statusUploadTimeoutFor)،
      // ومفيش سقف ثابت حواليه: ٤٥ ثانية للكل كانت بتخلّي أي فيديو يفشل
      // عند المستخدم بينما الرفع بيكمّل وينشر الحالة في الخلفية.
      final created = media != null
          ? await widget.repository.publishMedia(
              media: media,
              caption: _caption.text,
              durationMs: media.isVideo ? _videoDurationMs : null,
              width: media.isVideo ? _videoWidth : null,
              height: media.isVideo ? _videoHeight : null,
              abort: abort,
            )
          : await widget.repository
              .publishText(
                text: _text.text,
                backgroundColor: statusBackgroundColors[_colorIndex],
              )
              .timeout(statusPublishTimeout);
      if (!mounted) return;
      // تأكيد قبل الخروج: رجوع الصف من السيرفر معناه إن الحفظ نجح، بس مش
      // معناه إن القايمة هتشوفه. لو الحفظ نجح والقراءة مش شايفاه، الشاشة
      // كانت بتقفل والمستخدم يفتكر إن الحالة اتنشرت وهي مش ظاهرة عنده —
      // وده اللي كان بيحصل على الويب: «حالتي» تفضل من غير حلقة.
      final visible = await _isVisibleAfterPublish(created.id);
      if (!mounted) return;
      _uploadAbort = null;
      if (!visible) {
        setState(() {
          _publishing = false;
          _error = 'الحالة اتحفظت بس مش ظاهرة في قائمتك — '
              'اضغط تحديث القايمة أو جرّب تنشر تاني';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_error!)),
        );
        return;
      }
      // نقفل الكيبورد ووصلة الإدخال قبل الخروج، وإلا حقل النص بيفضل معلّق
      // في شجرة الوصول (textbox بنص الحالة) وهو مش ظاهر.
      _releaseTextInput(clear: true);
      // بنرجّع الحالة اللي اتنشرت مش `true` بس: الشاشة اللي فتحت النشر
      // محتاجة تعرف الحالة عشان «حالتي» تفتح عارضها في نفس اللحظة، حتى لو
      // قراءة القايمة من السيرفر اتأخرت لحظة بعد النشر.
      Navigator.of(context).pop<StatusItem>(created);
    } catch (error) {
      final cancelled = abort.isAborted ||
          (error is StatusMediaUploadException && error.isCancelled);
      if (!mounted) return;
      _uploadAbort = null;
      if (cancelled) {
        // المستخدم لغى بنفسه: مفيش رسالة فشل ولا SnackBar.
        setState(() => _publishing = false);
        return;
      }
      // فشل الرفع مش زي فشل الحفظ: لازم رسالة تقول للمستخدم إن الملف نفسه
      // ما اترفعش، وإن مفيش حالة اتنشرت.
      final String message;
      if (error is StatusMediaUnsupported) {
        // رسالة النوع المرفوض موجودة بالفعل — كانت بتتبلع وتتحول لـ«النشر
        // فشل، جرّب تاني»، فالمستخدم ما كانش يعرف إن المشكلة في نوع الملف.
        message = error.message;
      } else if (error is StatusMediaTooLarge) {
        message = _tooLargeMessage(error.limit);
      } else if (error is StatusMediaUploadException) {
        message = error.step == 'put-timeout'
            ? 'الرفع خد وقت أطول من المتوقع، جرّب على شبكة أسرع'
            : 'مقدرتش أرفع الملف، جرّب تاني';
      } else {
        // الكود بيبان للمستخدم عشان أي حد يقدر يقول سبب الفشل بالظبط
        // (42501 صلاحيات، 23514 قيد، 42703 عمود ناقص) بدل «فشل» مبهمة.
        final code = _errorCode(error);
        message = code == null
            ? 'النشر فشل، جرّب تاني'
            : 'النشر فشل ($code)، جرّب تاني';
      }
      setState(() {
        _publishing = false;
        _error = message;
      });
      // الرسالة السطرية تحت الحقل ممكن تطلع برة الشاشة مع الكيبورد مفتوح،
      // فبنقولها كمان في SnackBar يبان في أي حالة.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final background = Color(statusBackgroundColors[_colorIndex]);
    // شاشة مش في المقدمة = مفيش داعي تقرا منها أي حاجة. من غير ده حقل نص
    // الحالة بيفضل في شجرة الوصول ويقراه قارئ الشاشة وهو مش ظاهر.
    final route = ModalRoute.of(context);

    return ExcludeSemantics(
      excluding: route != null && !route.isCurrent,
      child: _buildScaffold(context, t, background),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    StatusTokens t,
    Color background,
  ) {
    // رجوع النظام وسط الرفع = إلغاء صريح: الشاشة بتقفل والرفع بيتقطع،
    // مش صف بيتكتب بعد ما المستخدم خرج.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cancelPublishing();
      },
      child: Scaffold(
        backgroundColor: statusInkFF111815,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Column(
            children: <Widget>[
              _Header(
                onClose: () {
                  _cancelPublishing();
                  _releaseTextInput(clear: true);
                  Navigator.of(context).maybePop();
                },
                onPreview: _togglePreview,
                onPublish: _canPublish ? _publish : null,
                publishing: _publishing,
                previewing: _previewing,
                tokens: t,
              ),
              if (_audience != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16,
                    0,
                    Space.u16,
                    Space.u4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const Icon(
                        Icons.visibility_outlined,
                        size: Sizes.iconSm,
                        color: statusMatWhite70,
                      ),
                      const SizedBox(width: Space.u6),
                      Flexible(
                        child: Text(
                          _audience!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: statusFont12,
                            color: statusMatWhite70,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: _isImage
                    ? _buildImageMode(t)
                    : _buildTextMode(t, background),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.u16, vertical: Space.u4),
                  child: Text(
                    _error!,
                    style: TextStyle(
                        fontSize: statusFont12, color: t.dangerAccent),
                  ),
                ),
              if (!_previewing && !_isImage)
                _BottomBar(
                  selected: _colorIndex,
                  onSelect: (index) => setState(() => _colorIndex = index),
                  onPickImage: () => _pick(),
                  onPickVideo: () => _pick(video: true),
                  tokens: t,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextMode(StatusTokens t, Color background) {
    final length = _text.text.characters.length;
    final style = statusTextStyleFor(length);
    return Stack(
      children: <Widget>[
        Positioned.fill(
          // لون الكانفس بينتقل بسلاسة لما المستخدم يختار لون (صف ٤٦).
          child: AnimatedContainer(
            duration: context.motion.slow,
            curve: context.motion.standardCurve,
            decoration:
                BoxDecoration(gradient: statusBackgroundGradient(background)),
            child: Center(
              child: ConstrainedBox(
                // سقف عرض صريح للحقل: عرض غير محدود بيخلي النص يتقاس بطوله
                // الكامل فيوسّع سكرول الصفحة على الويب.
                constraints: BoxConstraints(maxWidth: statusWrapCap(context)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.u28, vertical: Space.u24),
                  child: TextField(
                    controller: _text,
                    focusNode: _textFocus,
                    autofocus: true,
                    // Enter = سطر جديد. من غيرها الويب بيسيب مفتاح الإدخال
                    // على سلوك المتصفح الافتراضي (submit) اللي بيطلع
                    // إنجليزي للكيبورد وقارئ الشاشة.
                    textInputAction: TextInputAction.newline,
                    maxLines: null,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    maxLength: widget.maxTextLength,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    textCapitalization: TextCapitalization.sentences,
                    cursorColor: statusMatWhite,
                    style: style.copyWith(color: statusMatWhite),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      // filled:false خلاص، فمفيش داعي لـfillColor (كانت سطر ميت).
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      counterText: '',
                      hintText: 'اكتب حالتك هنا…',
                      hintStyle: style.copyWith(color: statusInkB3FFFFFF),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          // العداد في ركن الكانفس (تحت، ناحية بداية السطر) زي واتساب، وبعيد
          // عن شريط الألوان تحته عشان ما يتغطّاش.
          bottom: 16,
          start: 16,
          // سقف لتكبير النص: العداد سطر واحد بأرقام؛ على تكبير 1.3+ كان
          // بيتزحلق بره حدّه.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: _CounterCapsule(
              length: length,
              max: widget.maxTextLength,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImageMode(StatusTokens t) {
    final media = _picked;
    return Column(
      children: <Widget>[
        Expanded(
          child: ColoredBox(
            color: t.viewerCanvas,
            child: Center(
              child: media!.isVideo
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: _VideoFramePreview(
                            path: media.previewPath,
                            fallbackDurationMs: _videoDurationMs,
                            onDuration: (duration) {
                              final ms = duration.inMilliseconds;
                              if (ms > 0 && mounted) {
                                setState(() {
                                  _videoDurationMs = ms;
                                  if (_isVideo && ms > statusVideoMaxMs) {
                                    _error = statusVideoTooLongMessage;
                                  }
                                });
                              }
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(Space.u8),
                          child: Text(
                            'فيديو جاهز للنشر (${Ar.number((media.size / 1024).round())} ك.ب)',
                            style: const TextStyle(
                              color: statusMatWhite70,
                              fontSize: statusFont13,
                            ),
                          ),
                        ),
                      ],
                    )
                  : InteractiveViewer(
                      // الحجم الأصلي مش المساحة: `Center` بيدي مساحة مرنة
                      // فالصورة كانت بترسم بحجم بكسلها (٢٠٠×١٥٠) في نص
                      // شاشة فاضية. `SizedBox.expand` بياخد الشاشة كلها
                      // و`contain` بيكبّرها لأكبر حجم بنفس النسبة.
                      child: SizedBox.expand(
                        child: Image.memory(
                          media.bytes,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (context, error, stack) => const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: statusMatWhite54,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        // **المعاينة في وضع الصورة كانت زرار ميّت**: `_previewing` بيتقلّب
        // بس الشجرة في وضع الصورة مكانتش بتقراه، فالزرار مبيعملش أي حاجة
        // ظاهرة. المعاينة = الميديا لوحدها من غير أدوات التحرير.
        if (!_previewing)
          Padding(
          padding: const EdgeInsets.fromLTRB(
              Space.u12, Space.u8, Space.u12, Space.u12),
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: 'استبدال الملف',
                onPressed: () => _pick(video: _isVideo),
                icon: const Icon(Icons.sync_rounded, color: statusMatWhite),
              ),
              IconButton(
                tooltip: _isVideo ? 'شيل الفيديو' : 'شيل الصورة',
                onPressed: _removeImage,
                icon: const Icon(Icons.close_rounded, color: statusMatWhite),
              ),
              Expanded(
                child: TextField(
                  controller: _caption,
                  focusNode: _captionFocus,
                  // حد واحد مع القاعدة: عمود التعليق بيسمح ٣٠٠، والتطبيق
                  // كان بيقصّ عند ١٤٠ — نص المستخدم كان بيتقصّ في مكان
                  // مش المفروض يقصّ فيه.
                  maxLength: kStatusCaptionMaxLength,
                  textInputAction: TextInputAction.newline,
                  minLines: 1,
                  maxLines: 3,
                  style: const TextStyle(
                      color: statusMatWhite, fontSize: statusFont14),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    hintText: 'تعليق (اختياري)',
                    hintStyle: const TextStyle(color: statusInkB3FFFFFF),
                    filled: true,
                    fillColor: statusInk33FFFFFF,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.r22),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.u8),
              GestureDetector(
                onTap: _canPublish ? _publish : null,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: t.brandPrimary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.send_rounded,
                    semanticLabel: 'نشر الحالة',
                    size: 20,
                    color: t.onBrandPrimary,
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.onClose,
    required this.onPreview,
    required this.onPublish,
    required this.publishing,
    required this.previewing,
    required this.tokens,
  });

  final VoidCallback onClose;
  final VoidCallback onPreview;
  final VoidCallback? onPublish;
  final bool publishing;
  final bool previewing;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final enabled = onPublish != null;
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.u4),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton(
                tooltip: 'إغلاق',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, color: statusMatWhite),
              ),
            ),
            const SizedBox(width: Space.u4),
            const Expanded(
              child: Text(
                'حالة جديدة',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: statusMatWhite,
                  fontSize: statusFont16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            // عرض ثابت لكل زرار في المجموعة الشمال: لو العرض جه من نص
            // (أو من IntrinsicWidth) الخط الاحتياطي بيقيسه بعرض مختلف عن
            // المرسوم، فتتداس من مكان غلط. 48 للمعاينة و72 للنشر ثابتين.
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton(
                tooltip: 'معاينة',
                onPressed: onPreview,
                icon: Icon(
                  previewing ? Icons.edit_outlined : Icons.visibility_outlined,
                  size: 22,
                  color: statusInkFFE5ECE8,
                ),
              ),
            ),
            const SizedBox(width: Space.u4),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Space.u4),
              child: SizedBox(
                width: 72,
                height: 48,
                child: Center(
                  child: Container(
                    height: 48,
                    width: 72,
                    decoration: BoxDecoration(
                      color: enabled ? t.brandPrimary : t.surfaceSubtle,
                      // نفس زاوية كل أزرار التطبيق (١٢). كانت ٢٠، فزر
                      // «نشر» كان الزرار الوحيد بشكل تالت.
                      borderRadius: BorderRadius.circular(Corners.medium),
                    ),
                    child: TextButton(
                      onPressed: onPublish,
                      style: TextButton.styleFrom(
                        foregroundColor:
                            enabled ? t.onBrandPrimary : t.textSecondary,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(72, 48),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(Corners.medium),
                        ),
                      ),
                      child: publishing
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: t.onBrandPrimary,
                              ),
                            )
                          : const Text(
                              'نشر',
                              style: TextStyle(
                                fontSize: statusFont14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CounterCapsule extends StatelessWidget {
  const _CounterCapsule({required this.length, required this.max});

  final int length;
  final int max;

  @override
  Widget build(BuildContext context) {
    final warnFrom = (max * 0.9).round();
    final Color background;
    final Color textColor;
    if (length >= max) {
      background = statusInkFFFF7B7B;
      textColor = statusInkFF1A0707;
    } else if (length >= warnFrom) {
      background = statusInkFFFFD166;
      textColor = statusInkFF1A1200;
    } else {
      background = statusInk80000000;
      textColor = statusMatWhite;
    }
    // عداد أفقي بسطر واحد: ارتفاع ثابت 26 كان بيقصّ النص على تكبير 1.3،
    // والقيمة اللي جوه الحد الأدنى بقت تتوسّع مع الخط بدل ما تتداخل.
    return Container(
      constraints: const BoxConstraints(minHeight: Space.u28),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.u12,
        vertical: Space.u4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(Radii.r13),
      ),
      alignment: Alignment.center,
      child: Text(
        // عزل LTR: الأرقام والشرطة بيتقروا «الحالي/الأقصى» مهما كان اتجاه
        // السطر حواليهم.
        '\u2066${Ar.number(length)}/${Ar.number(max)}\u2069',
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: statusFont13,
          fontWeight: FontWeight.w600,
          color: textColor,
          height: 1.2,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.selected,
    required this.onSelect,
    required this.onPickImage,
    required this.onPickVideo,
    required this.tokens,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onPickImage;
  final VoidCallback onPickVideo;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // على الشاشات الضيقة (320) بنصغّر الأزرار والدايرات عشان الثمانية
        // ألوان تبان كلها من غير ما تتقص، ولو لسه مفيش مساحة بيفضل السكرول.
        final compact = constraints.maxWidth < 360;
        // مساحة اللمس على التوكن في كل المقاسات؛ الأيقونة نفسها بتفضل
        // صغيرة في المقاس الضيق فالشكل مش بيتغير.
        final buttonSize = Sizes.touchTargetMin.toDouble();
        final iconSize = compact ? 20.0 : 24.0;
        final dividerSpace = compact ? 9.0 : 13.0;
        final edge = compact ? 4.0 : 12.0;
        // عرض الخانة محسوب عشان الثمانية ألوان يفضلوا ظاهرين كلهم على
        // 320؛ مساحة اللمس الحقيقية بتتوسّع فوق/تحت (height: 48) لكن مش
        // عرضًا لأن ده بيقصّ آخر لون بره الشاشة.
        final available =
            constraints.maxWidth - edge - (buttonSize * 2) - dividerSpace;
        final slot = (available / statusBackgroundColors.length)
            .clamp(20.0, 34.0)
            .toDouble();
        final circle = (slot - 6).clamp(16.0, 28.0).toDouble();
        return Container(
          height: 60,
          color: statusInkFF111815,
          padding: EdgeInsetsDirectional.only(start: Space.u4, end: edge),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: buttonSize,
                height: buttonSize,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: 'إضافة صورة',
                  onPressed: onPickImage,
                  iconSize: iconSize,
                  icon: const Icon(
                    Icons.add_photo_alternate_outlined,
                    color: statusMatWhite,
                  ),
                ),
              ),
              SizedBox(
                width: buttonSize,
                height: buttonSize,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: 'إضافة فيديو',
                  onPressed: onPickVideo,
                  iconSize: iconSize,
                  icon: const Icon(
                    Icons.videocam_outlined,
                    color: statusMatWhite,
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 24,
                margin: EdgeInsetsDirectional.only(
                  start: compact ? Space.u2 : Space.u4,
                  end: compact ? Space.u6 : Space.u8,
                ),
                color: statusInkFF3D4F47,
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (var i = 0; i < statusBackgroundColors.length; i++)
                        _ColorSwatch(
                          index: i,
                          value: statusBackgroundColors[i],
                          selected: i == selected,
                          onTap: () => onSelect(i),
                          slot: slot,
                          circle: circle,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.index,
    required this.value,
    required this.selected,
    required this.onTap,
    this.slot = 34,
    this.circle = 28,
  });

  final int index;
  final int value;
  final bool selected;
  final VoidCallback onTap;
  final double slot;
  final double circle;

  @override
  Widget build(BuildContext context) {
    final color = Color(value);
    final needsBorder = statusDarkBackgrounds.contains(value);
    return GestureDetector(
      key: ValueKey<String>('status-color-$index'),
      onTap: onTap,
      child: SizedBox(
        width: slot,
        height: 48,
        child: Center(
          // حلقة الاختيار بتكبر من 0.85 لـ1 لما الدائرة تتختار.
          child: TweenAnimationBuilder<double>(
            key: ValueKey<bool>(selected),
            tween: Tween<double>(begin: selected ? 0.85 : 1, end: 1),
            duration: context.motion.normal,
            curve: context.motion.emphasizedCurve,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: selected
                    ? null
                    : needsBorder
                        ? Border.all(color: statusInkFF6E7D76)
                        : null,
                boxShadow: selected
                    ? const <BoxShadow>[
                        BoxShadow(
                            color: statusMatWhite,
                            spreadRadius: Sizes.ringSpread),
                      ]
                    : null,
              ),
              child: selected
                  ? const Icon(Icons.check_rounded,
                      size: 16, color: statusMatWhite)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// معاينة الفيديو قبل النشر: فريم حقيقي من الفيديو، مش أيقونة كاميرا.
///
/// على الويب بنستخدم الـblob URL اللي المنتقي رجّعه، وعلى الموبايل الملف
/// المؤقت — الاتنين بيتفتحوا في مشغل، بنسحب أول فريم وبنوقّف، فالمستخدم
/// بيشوف اللي هينشره فعلًا. وبنرجّع المدة للمحرر عشان تتحط في `duration_ms`
/// في صف الحالة.

class _VideoFramePreview extends StatefulWidget {
  const _VideoFramePreview({
    required this.path,
    this.onDuration,
    this.fallbackDurationMs,
  });

  final String? path;
  final ValueChanged<Duration>? onDuration;

  /// مدة معروفة من بايتات الملف — بتتعرض مع أيقونة التشغيل لو المشغل فشل.
  final int? fallbackDurationMs;

  @override
  State<_VideoFramePreview> createState() => _VideoFramePreviewState();
}

class _VideoFramePreviewState extends State<_VideoFramePreview> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final path = widget.path;
    if (path == null || path.isEmpty) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    try {
      final controller = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(path))
          : VideoPlayerController.file(File(path));
      await controller.initialize();
      // فريم مش صفر بالظبط: بعض الملفات أول فريم فيها أسود.
      // مش حركة: نقطة سحب عشان الفريم يترسم مش يطلع أسود.
      await controller.seekTo(const Duration(
          milliseconds: 1)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
      await controller.pause();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      // على الويب: تثبيت مكان عنصر الفيديو بعد ما يترسم (شوف platform_view_slot).
      WidgetsBinding.instance
          .addPostFrameCallback((_) => pinPlatformViewSlot());
      final duration = controller.value.duration;
      if (duration.inMilliseconds > 0) widget.onDuration?.call(duration);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      // لسه بيحمّل، أو فشل. لو فشل: أيقونة تشغيل كبيرة والمدة مكتوبة تحتها،
      // مش كاميرا صغيرة في نص مساحة فاضية.
      if (!_failed) {
        return const Center(
          child: Icon(
            Icons.hourglass_empty_rounded,
            size: 40,
            color: statusMatWhite54,
          ),
        );
      }
      final ms = widget.fallbackDurationMs;
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(
              Icons.play_circle_outline_rounded,
              size: 72,
              color: statusMatWhite70,
            ),
            if (ms != null && ms > 0)
              Padding(
                padding: const EdgeInsets.only(top: Space.u6),
                child: Text(
                  statusDurationLabel(ms),
                  style: const TextStyle(
                    color: statusMatWhite70,
                    fontSize: statusFont15,
                  ),
                ),
              ),
          ],
        ),
      );
    }
    final ratio = controller.value.aspectRatio;
    return LayoutBuilder(
      builder: (context, constraints) {
        var width = constraints.maxWidth;
        var height = width / ratio;
        if (constraints.maxHeight.isFinite && height > constraints.maxHeight) {
          height = constraints.maxHeight;
          width = height * ratio;
        }
        return Center(
          child: VideoSurface(
            controller: controller,
            width: width,
            height: height,
          ),
        );
      },
    );
  }
}

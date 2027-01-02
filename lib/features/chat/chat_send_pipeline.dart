// مسار الإرسال: النص، والصورة، والفيديو، والصوت، وإعادة المحاولة.
//
// الملف ده `part` من `chat_screen.dart` مش مكتبة مستقلة، والسبب مش ذوق:
// الأجسام دي بتلمس ٤٧ عضو خاص في `_ChatScreenState` (`_input`، `_outgoing`،
// `_bySeq`، `_toast`، `_pendingImages`…)، و`_` في Dart خصوصية على مستوى
// المكتبة. أي ملف بره المكتبة مش بيشوفهم، وإعادة تسميتهم = ٤٥٠+ مرجع في
// الشات، وده تغيير في أخطر منطقة في التطبيق.
//
// ليه `mixin` مش `extension`: الـextension شغّال فعلاً وبيشوف الحقول، بس
// `setState` عليه `invalid_use_of_protected_member` (١٨ تحذير) — ممنوع تنادي
// protected من بره كلاس. الـmixin `on State<ChatScreen>` مسموح له.
//
// الـmixin بيشوف نوعه هو (`State<ChatScreen>`) ومش شايف أعضاء الكلاس اللي
// بياخده، فالأعضاء الـ٤٧ معرّفة تحت **مجرّدة** بنفس الأسماء الخاصة — والـpart
// هو اللي بيخلّي الأسماء الخاصة دي قانونية، والكلاس بيوفّرها زي ما هي.
// يعني: صفر إعادة تسمية في `chat_screen.dart`، وصفر تغيير في الأجسام.
//
// اللي الـLead بيعمله في `chat_screen.dart`:
//   ١) سطر `part 'chat_send_pipeline.dart';` بعد آخر import.
//   ٢) `with WidgetsBindingObserver, RouteAware, _ChatSendPipeline`.
//   ٣) شيل الدوال الستة والثابتين [_punctuationOnly] و[_sendTimeout] من الكلاس.
// مفيش أي تغيير في المنطق.
part of 'chat_screen.dart';

/// الدوال الستة اللي بتبعتها: من ضغطة الإرسال لحد الطابور وإعادة المحاولة.
///
/// كل جسم هنا هو نفس الجسم اللي كان في `_ChatScreenState` بالحرف، بنفس
/// الترتيب. الثابتين اللي الدوال دي بس بتستخدمهم اتنقلوا معاها لأن الـmixin
/// مش بيوصل لـstatic في الكلاس.
mixin _ChatSendPipeline on State<ChatScreen> {
  // ===== أعضاء `_ChatScreenState` اللي الدوال دي بتلمسها =====
  // تعريفات مجرّدة بنفس الأسماء: الكلاس هو اللي بيوفّرها.
  bool get _adminsOnlyForMe;
  void _beginUpload(String label, Future<void> Function() retry);
  SplayTreeMap<int, ChatMessage> get _bySeq;
  void _clearPendingImage(String clientMsgId, {bool rebuild = true});
  Future<CompressedVideo?> _compressVideo(PickedMedia media);
  Set<String> get _directSends;
  Future<void> _discardTempAfterSend(File? file);
  void _dismissUpload();
  DraftStore get _drafts;
  void _endUpload();
  void _failUpload(String message);
  Future<void> _flushOutbox();
  Map<String, Duration> get _fresh;
  TextEditingController get _input;
  Future<ChatMessage?> _insertVideoMessage({
    required PickedMedia media,
    required String path,
    required String? thumbPath,
    required String? replyTo,
    required String clientId,
    Duration? duration,
    String? caption,
  });
  set _lastSavedDraft(String value);
  int _localSeq();
  void _markOutgoing(String clientMsgId, MessageStatus status);
  void _onUploadProgress(double value);
  int get _outboxCount;
  set _outboxCount(int value);
  /// clientMsgId → سبب الرفض الدائم (الشريط والفقاعة بيقروا منه).
  Map<String, String> get _permanentRejections;
  Future<void> _clearStalePermanentRejections();
  List<ChatMessage> get _outgoing;
  Map<String, _PendingImage> get _pendingImages;
  Future<void> _persistFailedSend(
    String clientId,
    String text,
    ChatMessage optimistic,
    String? replyTo,
    Map<String, dynamic>? replyMeta, {
    String? permanentReason,
  });
  Future<void> _queueMedia({
    required File file,
    required String name,
    required String mime,
    required int size,
    required bool isImage,
    required String text,
    required String type,
    String? replyTo,
    Map<String, dynamic>? extra,
    String? clientMsgId,
  });
  Future<void> _queueOffline(
    String clientId,
    String text,
    ChatMessage optimistic,
    String? replyTo,
    Map<String, dynamic>? replyMeta,
  );
  Future<void> _queueVideo({
    required PickedMedia media,
    required File? thumb,
    String? replyTo,
    Duration? duration,
    String? clientMsgId,
  });
  ReadCursor get _read;
  Map<String, dynamic>? _replyMetadata(String? replyTo);
  ChatMessage? get _replyingTo;
  set _replyingTo(ChatMessage? value);
  /// رسالة لسه اتبعتت مني: مفيش ردود فعل عليها، فمش بنسأل عنها.
  ///
  /// من غيرها كل رسالة بتتبعت كانت بتفتح طلب `message_reactions` (شغل ما
  /// بعد الإرسال + صدى البث) والرد بيرجع فاضي دايمًا.
  void _markReactionsLoaded(String id);
  void _schedulePostSendHousekeeping({
    bool includeRead = true,
    bool includeReactions = true,
  });
  void _scrollToLatest();
  bool get _sendingMedia;
  bool get _sendingVoice;
  set _sendingVoice(bool value);
  void _showPendingUpload(
      PickedMedia media, String clientMsgId, String? caption);
  String _sizeLabel(int bytes);
  Future<String?> _stashThumb(Future<CompressedImage?> work);
  void _syncOutboxRetryTimer();
  void _toast(String message);
  String _tooLongMessage(CompressedVideo result);
  String _typedOrName(String? caption, PickedMedia media);
  void _uploadFinished();
  Future<String?> _uploadImageThumb(Future<CompressedImage?> work);
  void _uploadStarted();
  Future<String?> _uploadThumb(File? thumb);
  Future<String?> _uploadThumbBytes(Uint8List bytes);
  PickedMedia _videoMediaFrom(CompressedVideo result);



  /// فقاعة مؤقتة للصوت والفيديو **قبل** الرفع، زي الصور بالظبط.
  ///
  /// الرسالة بتتحط في `_outgoing` في نفس اللحظة، والملف المحلي بيتسجّل في
  /// `_pendingImages` عشان الفقاعة تعرضه ونسبة رفعه. لما الرفع يخلص،
  /// الرسالة الحقيقية بتحل مكانها بنفس `clientMsgId` (نفس مسار الصور).
  ///
  /// الميتاداتا هنا هي **نفس** اللي هتروح للسيرفر بعد الرفع: المدة
  /// والموجة والنوع والحجم، فالمقاسات ما بتقفزش لما الفقاعة تتبدّل.
  void _showPendingMedia({
    required String clientMsgId,
    required String type,
    required Map<String, dynamic> metadata,
    String content = '',
    String? path,
    Uint8List? bytes,
    PickedMedia? media,
    String? remotePreview,
  }) {
    final ChatMessage optimistic = ChatMessage(
      id: 'local-$clientMsgId',
      chatId: widget.chat.id,
      seq: _localSeq(),
      senderId: widget.me.id,
      content: content,
      type: type,
      createdAt: DateTime.now(),
      metadata: metadata,
      clientMsgId: clientMsgId,
      localStatus: MessageStatus.sending,
    );
    _pendingImages[optimistic.id] = _PendingImage(
      bytes: bytes,
      path: path,
      media: media,
      remotePreviewUrl: remotePreview,
    );
    setState(() => _outgoing.insert(0, optimistic));
    _scrollToLatest();
  }

  // ===== الثابتين اللي الدوال دي بس بتستخدمهم =====

  /// علامات لوحدها مش محتوى: «.» أو «…» أو سطور فاضية. نفس فلتر المعاينة
  /// في قايمة المحادثات، عشان الفقاعة الفاضية ما تتبعتش أصلاً.
  static final RegExp _punctuationOnly =
      RegExp(r'[\s.!?…،,؛;:\-–—_*#~^|\\/•·∙]+');

  /// أقصى وقت بنستناه لرد السيرفر قبل ما نعتبر الرسالة مستنية النت.
  ///
  /// من غيره لو الطلب علّق (شبكة بتقطع في النص، fetch معلّق في المتصفح)
  /// الحارس بيفضل مقفول للأبد، وكل ضغطة بعده بترجع في صمت: لا فقاعة ولا
  /// رسالة خطأ، والنص فاضل في الكومبوزر.
  static const Duration _sendTimeout =
      Duration(seconds: 20); // design-lint: ok (شبكة)

  Future<void> _sendNow(int? tapAtMs) async {
    // نص الـIME لسه بيتكوّن: بنثبّت التركيب الأول وبعدين نبعت النص الكامل.
    //
    // قبل كده كان `return` صامت: المستخدم يدوس إرسال ومايحصلش أي حاجة —
    // لا فقاعة ولا خطأ ولا حتى مسح للنص. الحرف الواحد اللي كان بيتبعت بدل
    // الجملة الكاملة هو اللي خلّى الحارس ده يتولد؛ تثبيت التركيب بيحل
    // الاتنين: النص كامل، والضغطة بتعمل حاجة.
    if (_input.value.composing.isValid) {
      final String composed = _input.text;
      _input.value = TextEditingValue(
        text: composed,
        selection: TextSelection.collapsed(offset: composed.length),
      );
    }
    final text = _input.text.trim();
    if (text.isEmpty) return;
    // رسالة من علامات بس («.» أو «…») مش رسالة: كانت بتتبعت كفقاعة خضرا
    // فاضية فيها نقطة والوقت. نفس فلتر المعاينة في القايمة.
    if (text.replaceAll(_punctuationOnly, '').isEmpty) {
      _input.clear();
      return;
    }

    // السيرفر بيرفض أي محتوى أطول من `kMaxMessageChars` بخطأ قيد (23514)
    // من غير رسالة مفهومة، والفقاعة كانت بتتحول فاشلة بسبب مش واضح.
    // بنمنعها هنا وبنقول السبب، والنص بيفضل في الحقل عشان المستخدم
    // يقصّره بدل ما يضيع.
    if (text.length > kMaxMessageChars) {
      _toast(
        'الرسالة طويلة أوي — ${Ar.number(kMaxMessageChars)} حرف هو الحد الأقصى',
      );
      return;
    }

    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }

    if (_adminsOnlyForMe) {
      _toast('المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.');
      return;
    }

    final replyTo = _replyingTo?.id;
    // مفيش `private_to` هنا: «رد خاص» بقى بيفتح محادثة فردية من الشاشة،
    // والميتاداتا دي كانت بتتبعت مع رسالة في الجروب والسيرفر مكانش
    // بيعرفها — يعني اللي بعتها فاكرها خاصة وهي وصلت للكل.
    final Map<String, dynamic>? replyMeta = _replyMetadata(replyTo);
    final clientId = newClientMessageId();

    // 1) تظهر على الشاشة في نفس اللحظة، من غير ما نستنى السيرفر.
    final optimistic = ChatMessage(
      id: 'local-$clientId',
      chatId: widget.chat.id,
      seq: _localSeq(),
      senderId: widget.me.id,
      content: text,
      createdAt: DateTime.now(),
      replyTo: replyTo,
      metadata: replyMeta,
      clientMsgId: clientId,
      localStatus: MessageStatus.sending,
    );
    setState(() {
      _fresh[optimistic.id] = Duration.zero;
      _outgoing.insert(0, optimistic);
      _input.clear();
      _replyingTo = null;
    });
    // الرقم ده هو الفقاعة نفسها: كل اللي قبله في المسار متزامن، والشبكة
    // بتبدأ بعده. أي تأخير هنا يعني فريم تقيل، مش طلب.
    if (tapAtMs != null) {
      unawaited(PerfLog.record(
        'bubble',
        DateTime.now().millisecondsSinceEpoch - tapAtMs,
      ));
      // `bubble` بيتقاس **قبل** الرسم: بيقيس تغيير الحالة بس. الفقاعة
      // ممكن تبان بعد فريم تقيل والرقم ده يفضل صغير. `bubble_painted`
      // بيتسجل بعد أول فريم، فبيمسك أي شغل على الـUI thread بينهم.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(PerfLog.record(
          'bubble_painted',
          DateTime.now().millisecondsSinceEpoch - tapAtMs,
        ));
      });
    }
    _lastSavedDraft = '';
    unawaited(_drafts.clear(widget.chat.id));
    // التمرير لآخر رسالة بعد الإرسال — بنفس المسار الآمن اللي بيحترم
    // «تقليل الحركة» بدل animateTo اللي بيرفض مدة صفر.
    _scrollToLatest();

    try {
      // مفيش نت من وجهة نظر المتصفح: مش بنستنى محاولة شبكة معروفة النتيجة،
      // الرسالة بتروح الطابور على طول.
      if (!NetworkStatus.instance.isOnline) {
        await _queueOffline(clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      _directSends.add(clientId);
      final sent = await widget.repository
          .sendMessage(
            chatId: widget.chat.id,
            senderId: widget.me.id,
            text: text,
            clientMsgId: clientId,
            metadata: replyMeta,
            replyTo: replyTo,
          )
          .timeout(_sendTimeout);
      if (!mounted) return;
      if (sent == null) {
        // السيرفر رد من غير صف (رد مش 2xx اتلغى في الطريق، أو رفض مش
        // متصنّف): الرسالة **مش** اتبعتت. قبل كده الفقاعة كانت بتتشال هنا
        // على أي حال — يعني رسالة تختفي من الشات ومن غير صف في الطابور
        // ولا أي خطأ. دلوقتي بترجع الطابور كمستحقة وتتعاد لوحدها.
        await _queueOffline(clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        _bySeq[sent.seq] = sent;
      });
      // رسالة جديدة مالهاش ردود فعل: بنعلّمها مقروءة الطلب من غير نداء.
      _markReactionsLoaded(sent.id);
      // `sent` مش nullable هنا (لو كان null كنا رجعنا فوق)، فمفيش شرط.
      unawaited(PerfLog.record(
        'send_ack',
        DateTime.now().difference(optimistic.createdAt).inMilliseconds,
      ));
      // بعت رسالة ⟹ قريت لحد رسالتي أنا بس. «لحد آخر رقم في الشات»
      // كانت بتعلّم رسالة الطرف التاني اللي نزلت في نفس اللحظة (وصلت
      // وانت أوفلاين) مقروءة وانت ما شفتهاش.
      _read.sentByMe(sent.seq);
      // قراءة السقف وردود الفعل تتأجل وتتجمع بدل ما تزاحم الإرسال التالي.
      _schedulePostSendHousekeeping();
    } catch (e) {
      // **الحفظ قبل أي شرط على الشاشة.** كان هنا `if (!mounted) return;`
      // قبل ما الرسالة تدخل الطابور: لو المستخدم خرج من المحادثة والطلب
      // فشل بعدها، الرسالة كانت تضيع — لا وصلت السيرفر ولا اتحفظت في
      // الطابور (١٢ رسالة من ٦٠ في اختبار الضغط، في تلات دفعات).
      if (e is TimeoutException || isOfflineError(e)) {
        // مفيش نت (أو الطلب علّق): بتدخل الطابور وبتتبعت لوحدها. الحالة
        // بتفضل "بتتبعت" مش "فشلت" — الفشل معناه إن حد لازم يتصرف.
        await _queueOffline(clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      if (!mounted) {
        // خطأ حقيقي والشاشة اتقفلت: بنحفظها فاشلة في الطابور عشان تظهر
        // لصاحبها لما يرجع، بدل ما تضيع.
        await _persistFailedSend(
            clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      // حد سرعة الإرسال: الرسالة مش فاشلة، بتستنى في الطابور وتتعاد
      // لوحدها بعد المدة اللي السيرفر حددها.
      final rateLimit = SendRateLimit.from(e);
      if (rateLimit != null) {
        final queued = await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: text,
          createdAt: optimistic.createdAt,
          type: optimistic.type,
          replyTo: replyTo,
          // **السياق لازم يمشي مع الصف.** من غير `replyMeta` الرسالة اللي
          // بتضرب حد السرعة بتتبعت بعدين كرسالة عادية: لقطة الرد بتضيع
          // (فالرد يبان مش رد).
          metadata: replyMeta,
        ));
        if (!mounted) return;
        if (queued) {
          await Outbox.instance.postpone(
            clientId,
            attempts: 0,
            nextAttemptAt: widget.clock.now().add(rateLimit.retryAfter),
          );
          if (!mounted) return;
          setState(() => _outboxCount = _outboxCount + 1);
          _syncOutboxRetryTimer();
          _toast(rateLimit.message);
          return;
        }
      }
      // خطأ حقيقي (صلاحيات، محادثة اتشالت): الرسالة بتفضل ظاهرة بزر
      // إعادة محاولة بدل ما تختفي.
      //
      // وبتتحفظ في الطابور كـfailed كمان: الفقاعة لوحدها في الذاكرة كانت
      // بتختفي مع أول قفل للتطبيق، والمستخدم فاكر إنه بعت أو إن كلامه ضاع.
      // الفقاعة بتتعلّم فاشلة على طول (الشاشة مش بتستنى القرص)، والحفظ
      // في الطابور بيكمّل في الخلفية.
      //
      // الرفض الدائم (42501/403) بيتحفظ بسبب مفهوم ومفيش معاه «حاول
      // تاني»: إعادة المحاولة هتترفض بنفس السبب كل مرة.
      final permanent = PermanentSendRejection.from(e);
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(permanent?.reason ?? AuthService.arabicError(e));
      unawaited(
        _persistFailedSend(
          clientId,
          text,
          optimistic,
          replyTo,
          replyMeta,
          permanentReason: permanent?.reason,
        ),
      );
    } finally {
      _directSends.remove(clientId);
    }
  }

  /// إعادة محاولة رسالة فشلت — بنفس الـ client_msg_id عشان ما تتكررش.
  Future<void> _retryOutgoing(ChatMessage message) async {
    final clientId = message.clientMsgId;
    if (clientId == null) return;
    if (message.id.startsWith('lost-')) {
      // مفيش ملف نبعته: الدوس معناه "شيلها من قدامي".
      unawaited(Outbox.instance.remove(clientId).catchError((Object _) {}));
      setState(() => _outgoing.removeWhere((m) => m.id == message.id));
      return;
    }
    // رفض دائم: الدوس مابيعيدش المحاولة (هتترفض بنفس السبب)، بيعرض
    // السبب. قبل كده كان بيدوس للأبد على «حاول تاني» ومفيش أمل.
    // الخريطة متزامنة عن قصد: قراءة الطابور هنا كانت بتضيف استنيا لكل
    // دوسة على فقاعة فاشلة.
    final permanent = _permanentRejections[clientId];
    if (permanent != null) {
      _toast(permanent);
      return;
    }
    // ميديا: الملف ممكن ما يكونش اترفع أصلًا، فالإرسال المباشر بالـmetadata
    // القديمة بيبعت رسالة بلا مسار والطرف التاني يشوف «تعذّر التحميل» للأبد.
    // الرجوع للطابور هو المسار اللي بيرفع الملف الأول.
    if (message.type != 'text') {
      final queued = await Outbox.instance
          .retryOne(clientId)
          .catchError((Object _) => false);
      if (!mounted) return;
      if (queued) {
        setState(() => _markOutgoing(clientId, MessageStatus.sending));
        unawaited(_flushOutbox());
        return;
      }
    }
    setState(() => _markOutgoing(clientId, MessageStatus.sending));
    // بنشيلها من الطابور قبل المحاولة عشان لو رجعت للطابور تبقى نسخة
    // نضيفة (مش `failed` — العنصر المرفوض مش بيتحاول لوحده).
    unawaited(Outbox.instance.remove(clientId).catchError((Object _) {}));
    _directSends.add(clientId);

    try {
      // مهلة: من غيرها الطلب على سوكت نص مفتوح بيفضل معلّق، والرسالة
      // بتفضل "بتتبعت" للأبد.
      final sent = await widget.repository
          .sendMessage(
            chatId: widget.chat.id,
            senderId: widget.me.id,
            text: message.content,
            clientMsgId: clientId,
            type: message.type,
            metadata: message.metadata,
            replyTo: message.replyTo,
          )
          .timeout(_sendTimeout);
      if (!mounted) return;
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        if (sent != null) _bySeq[sent.seq] = sent;
      });
      // **إرسال نجح = الرفض الدائم القديم بقى كلام قديم.** عناصر الرفض
      // الدائم بتفضل في الطابور للأبد (مش بتتحاول، ومفيش ليها «حاول
      // تاني»)، فشريط «مش هينفع تبعتها» كان بيفضل فوق الشات حتى بعد ما
      // الدور اتغيّر والإرسال بقى شغال.
      unawaited(_clearStalePermanentRejections());
    } catch (e) {
      if (!mounted) return;
      if (e is TimeoutException || isOfflineError(e)) {
        // الشبكة قطعت في نص المحاولة: ترجع للطابور زي أي رسالة مستنية،
        // مش "فشلت" — الفشل معناه إن حد لازم يتصرف.
        await _queueOffline(
          clientId,
          message.content,
          message,
          message.replyTo,
          message.metadata,
        );
        return;
      }
      final rateLimit = SendRateLimit.from(e);
      if (rateLimit != null) {
        // بترجع للطابور بتأجيل، مش "فشلت".
        final queued = await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: message.content,
          createdAt: message.createdAt,
          type: message.type,
          replyTo: message.replyTo,
          metadata: message.metadata,
        ));
        if (!mounted) return;
        if (!queued) {
          // الطابور مليان: الرسالة اتشالت منه فوق قبل المحاولة، فلو سيبناها
          // كده بتضيع من غير أي إشارة. بنرجّعها «فشلت» بزر إعادة محاولة.
          setState(() => _markOutgoing(clientId, MessageStatus.failed));
          _toast('الطابور مليان — الرسالة ما اتبعتتش، جرّب تاني');
          return;
        }
        await Outbox.instance.postpone(
          clientId,
          attempts: 0,
          nextAttemptAt: widget.clock.now().add(rateLimit.retryAfter),
        );
        if (!mounted) return;
        setState(() {
          _markOutgoing(clientId, MessageStatus.sending);
          _outboxCount = _outboxCount + 1;
        });
        _toast(rateLimit.message);
        return;
      }
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      final permanent = PermanentSendRejection.from(e);
      _toast(permanent?.reason ?? AuthService.arabicError(e));
      // نفس اللي بيحصل في الإرسال الأول: الفشل بيتحفظ عشان ما يضيعش
      // مع قفل التطبيق. الرفض الدائم بيتحفظ بسبب مفهوم وبدون «حاول تاني».
      unawaited(_persistFailedSend(
        clientId,
        message.content,
        message,
        message.replyTo,
        message.metadata,
        permanentReason: permanent?.reason,
      ));
    } finally {
      _directSends.remove(clientId);
    }
  }

  /// اختيار الفيديو: الحجم قبل وبعد، والضغط في الخلفية.
  ///
  /// الفيديو الصغير (أقل من ٣ ميجا) بيعدي زي ما هو — إعادة ترميزه وقت
  /// وبطارية من غير توفير محسوس. واللي أكبر من الحد بيتضغط لحد ما يدخل
  /// تحت الحد (مفيش اختيار «الأصلي» ساعتها لأنه هيترفض من الباكت).
  Future<_VideoSendChoice?> _chooseVideoSend(
    PickedMedia original, {
    bool ask = true,
  }) async {
    final native = original.localFile != null;
    if (!native || original.size <= VideoService.compressFloor) {
      return _VideoSendChoice(media: original);
    }
    if (original.size > VideoMedia.maxBytes) {
      final result = await _compressVideo(original);
      if (!mounted) {
        await VideoService.instance.discard(result?.file);
        return null;
      }
      if (result == null) {
        _toast('مش قادر أضغط الفيديو ده — جرّب فيديو أصغر.');
        return null;
      }
      if (!result.fits) {
        await VideoService.instance.discard(result.file);
        if (!mounted) return null;
        _toast(_tooLongMessage(result));
        return null;
      }
      return _VideoSendChoice(
        media: _videoMediaFrom(result),
        duration: result.duration,
        compressed: result.file,
      );
    }

    final progress = ValueNotifier<MediaSendProgress>(
      MediaSendProgress(originalBytes: original.size, busy: true, progress: 0),
    );
    var cancelled = false;
    final job = VideoService.instance
        .compressTo720p(
      video: original.file,
      onProgress: (value) {
        if (cancelled) return;
        progress.value = MediaSendProgress(
          originalBytes: original.size,
          progress: value,
          busy: true,
        );
      },
    )
        .then((value) {
      if (!cancelled) {
        final smaller =
            value != null && value.size > 0 && value.size < original.size;
        progress.value = MediaSendProgress(
          originalBytes: original.size,
          compressedBytes: smaller ? value.size : null,
          busy: false,
          failed: !smaller,
        );
      }
      return value;
    });
    if (!ask) {
      // دفعة: مفيش شيت لكل فيديو — بناخد الافتراضي (المضغوط لو أصغر).
      final value = await job;
      progress.dispose();
      final usable =
          value != null && value.size > 0 && value.size < original.size;
      if (!usable) {
        await VideoService.instance.discard(value?.file);
        return _VideoSendChoice(media: original);
      }
      return _VideoSendChoice(
        media: _videoMediaFrom(value),
        duration: value.duration,
        compressed: value.file,
      );
    }
    final choice = await showMediaSendSheet(
      context: context,
      kind: MediaSendKind.video,
      progress: progress,
      preferOriginal: AppSettings.instance.videoOriginalQuality.value,
    );
    cancelled = true;
    progress.dispose();
    final value = await job;
    final usable =
        value != null && value.size > 0 && value.size < original.size;
    if (choice == null) {
      await VideoService.instance.discard(value?.file);
      return null;
    }
    if (choice == MediaSendChoice.original || !usable) {
      await VideoService.instance.discard(value?.file);
      return _VideoSendChoice(media: original);
    }
    return _VideoSendChoice(
      media: _videoMediaFrom(value),
      duration: value.duration,
      compressed: value.file,
    );
  }

  /// بيبعت فيديو: مصغرة أولاً (لو ممكن)، وبعدين الفيديو، وبعدين الرسالة.
  ///
  /// نوع الرسالة 'file' (أنواع الرسايل المسموحة مفيهاش 'video')، والفرق
  /// في الـ mime: أي فيديو مسجّل كـ video/* بيتعرض بمشغل جوه الشات.
  Future<void> _sendVideo(
    PickedMedia media, {
    File? original,
    File? compressed,
    Duration? duration,
    String? caption,
    String? clientMsgId,
  }) async {
    if (_sendingMedia) {
      // قبل كده كان بيرجع بسكوت: المستخدم يدوس تاني ويفتكر إن الزرار
      // ميت وهو مستني رفع شغّال.
      _toast('في حاجة بتتبعت دلوقتي — استنى تخلص');
      return;
    }
    final replyTo = _replyingTo?.id;
    _uploadStarted();
    // الـid بيتعمل مرة واحدة قبل `_beginUpload` ويتقفل عليه في إعادة
    // المحاولة: كل محاولة كانت بتولّد id جديد، والسيرفر ماعندهوش حاجة
    // يمنع بيها تكرار الرسالة لو المحاولة الأولى وصلت والرد ضاع.
    final String clientId = clientMsgId ?? newClientMessageId();
    _beginUpload(
      'الفيديو',
      () => _sendVideo(
        media,
        original: original,
        compressed: compressed,
        duration: duration,
        caption: caption,
        clientMsgId: clientId,
      ),
    );
    // الفقاعة قبل الرفع: كانت بتظهر بعد رفع الفيديو كله (ومعه المصغرة)،
    // والمستخدم يقعد يتفرج على شريط فوق الكومبوزر.
    _showPendingMedia(
      clientMsgId: clientId,
      type: 'file',
      metadata: <String, dynamic>{
        ...media.toMetadata(''),
        if (duration != null) ...<String, dynamic>{
          'duration': duration.inMilliseconds / 1000,
          'duration_ms': duration.inMilliseconds,
        },
      },
      path: (original ?? compressed)?.path,
      bytes: media.bytes,
      media: media,
    );
    // المصغرة من الفيديو الأصلي (جودة أعلى)، والضغط بيأثر على المرفوع بس.
    //
    // الموبايل: المصغرة والمدة من بلجن الفيديو. الويب: البلجن مش موجود
    // (dart:io)، فبناخد أول فريم من عنصر <video> في المتصفح نفسه ونرسمه على
    // canvas، والمدة من loadedmetadata — نفس الحاجة اللي بتشوفها على الموبايل.
    File? thumb;
    Uint8List? thumbBytes;
    if (original != null) {
      thumb = await VideoService.instance.thumbnailFor(original);
      duration ??= await VideoService.instance.durationOf(original);
    } else if (kIsWeb && media.bytes != null) {
      // المدة من بايتات الملف نفسها (مفيش dart:io ولا بلجن على الويب).
      final meta = readVideoMeta(media.bytes!);
      final metaMs = meta.durationMs ?? 0;
      if (metaMs > 0) duration = Duration(milliseconds: metaMs);
      // المصغرة محتاجة المتصفح: أول فريم عند 0.5 ثانية على canvas.
      var probe = await probeVideoBytes(media.bytes!, mime: media.mime);
      thumbBytes = probe?.thumbnail;
      duration ??= probe?.duration;
      if (thumbBytes == null) {
        // محاولة تانية من أول فريم: فيديو قصير أو بِت ريت غريب ممكن ما
        // يدّيش فريم عند نص ثانية.
        probe = await probeVideoBytes(
          media.bytes!,
          mime: media.mime,
          seekSeconds: 0,
        );
        thumbBytes = probe?.thumbnail;
        duration ??= probe?.duration;
      }
      if (thumbBytes == null) {
        // مهم يتسجل: من غير كده الفيديو بيتبعت بلا مصغرة والفشل بيعدي صامت.
        if (kDebugMode) {
          debugPrint('video thumb: المتصفح ما رجّعش فريم — هيتبعت بلا مصغرة');
        }
      }
    }
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        onProgress: _onUploadProgress,
      );
      // المصغرة مش حرجة: لو فشلت، الفيديو بيتبعت وبيتعرض ببديل بسيط.
      final thumbPath = thumbBytes != null
          ? await _uploadThumbBytes(thumbBytes)
          : await _uploadThumb(thumb);
      if (thumbPath == null && (thumbBytes != null || thumb != null)) {
        // المصغرة اتولدت بس الرفع فشل: الرسالة هتتحفظ من غيرها — بنسجّل
        // السبب بدل ما يبان كأن التوليد ما اشتغلش.
        if (kDebugMode) {
          debugPrint('video thumb: رفع المصغرة فشل — الرسالة هتتحفظ بلا مصغرة');
        }
      }
      final sent = await _insertVideoMessage(
        media: media,
        path: path,
        thumbPath: thumbPath,
        replyTo: replyTo,
        clientId: clientId,
        duration: duration,
        caption: caption,
      );
      if (!mounted) return;
      _endUpload();
      setState(() {
        _clearPendingImage(clientId, rebuild: false);
        if (sent != null) _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        _replyingTo = null;
      });
    } catch (e) {
      if (!mounted) return;
      // الفقاعة المؤقتة بتتشال مع أي فشل، وشريط الرفع بيعرض السبب
      // وزرار إعادة المحاولة — مفيش فقاعة تفضل معلّقة.
      _clearPendingImage(clientId);
      // فشل دائم: نفس الملف هيفشل بنفس الشكل كل مرة.
      if (MediaService.isTooLargeError(e)) {
        _dismissUpload();
        _toast('الفيديو أكبر من ١٥٠ ميجا — مش هينفع يتبعت. اختار فيديو أصغر.');
        return;
      }
      if (isOfflineError(e) && media.localFile == null) {
        // على الويب مفيش طابور ملفات على القرص.
        _dismissUpload();
        _toast('مفيش نت — جرّب تبعت الفيديو تاني لما الشبكة ترجع.');
      } else if (isOfflineError(e)) {
        _dismissUpload();
        await _queueVideo(
          media: media,
          thumb: thumb,
          replyTo: replyTo,
          duration: duration,
          clientMsgId: clientId,
        );
      } else {
        _failUpload('فشل رفع الفيديو — ${AuthService.arabicError(e)}');
      }
    } finally {
      // المؤقتات (المصغرة وناتج الضغط) خلص دورها في كل الحالات: الطابور
      // بياخد نسخة دائمة من الملف قبل ما نوصل هنا.
      await VideoService.instance.discard(thumb);
      await VideoService.instance.discard(compressed);
      _uploadFinished();
    }
  }

  Future<void> _sendMedia(
    PickedMedia media, {
    String? caption,
    String? clientMsgId,
  }) async {
    // مفيش قفل هنا: أكتر من ملف بيترفعوا مع بعض، وكل واحد ليه فقاعته
    // ونسبته (زي واتساب). القفل القديم كان بيخلي المستخدم يستنى الملف
    // الأول يخلص قبل ما يقدر يبعت أي حاجة تانية.
    //
    // سقف الحجم قبل الرفع: قبل كده المستخدم كان بيستنى الرفع كله وبعدين
    // يشوف «فشل» من غير سبب مفهوم.
    final int limit =
        MediaService.limitFor(mime: media.mime, isVideo: media.isVideo);
    if (media.size > limit) {
      _toast('الملف ${_sizeLabel(media.size)} — الحد ${_sizeLabel(limit)}. '
          'مش هينفع يتبعت.');
      return;
    }
    final replyTo = _replyingTo?.id;
    final label = media.isImage ? 'الصورة' : 'الملف';
    _uploadStarted();
    // نفس الـclientMsgId للفقاعة المؤقتة وللرسالة الحقيقية، فالاستبدال
    // بيمشي على نفس مسار التطابق الموجود (clientMsgId).
    final String clientId = clientMsgId ?? newClientMessageId();
    // فقاعة فورية لكل ملف، مش للصور بس: قبل كده الملف كان بيختفي من
    // الشات لحد ما الرفع يخلص، والمستخدم مش شايف أي حاجة غير شريط فوق
    // الكومبوزر — فبيحس إن الإرسال واقف.
    _showPendingUpload(media, clientId, caption);
    // إعادة المحاولة بتعيد نفس الملف بنفس التعليق **وبنفس الـclientMsgId**:
    // الشبكة تقطع في النص فالمستخدم ما يبقاش مضطر يختار الملف ويكتب
    // التعليق من الأول، والسيرفر بيمنع تكرار الرسالة بنفس الـid.
    _beginUpload(
      label,
      () => _sendMedia(media, caption: caption, clientMsgId: clientId),
    );
    // المصغّرة بتتولد وتترفع بالتوازي مع الأصل. فشلها تحسين مفقود بس،
    // مش فشل إرسال للصورة.
    final Future<CompressedImage?> thumbWork = media.isImage
        ? ImageThumbnail.generate(
            file: media.localFile,
            bytes: media.bytes,
            name: media.name,
            mime: media.mime,
            originalSize: media.size,
          )
        : Future<CompressedImage?>.value();
    final Future<String?> thumbUploadWork =
        media.isImage ? _uploadImageThumb(thumbWork) : Future<String?>.value();
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        // النسبة بتتكتب على فقاعة الملف نفسه، وبرضه على الشريط العام
        // (التوافق مع مسارات تانية).
        onProgress: (double value) {
          _pendingImages['local-$clientId']?.progress.value = value;
          _onUploadProgress(value);
        },
        cancel: _pendingImages['local-$clientId']?.cancel,
      );
      final String? thumbPath = await thumbUploadWork;
      final typed = caption?.trim() ?? '';
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: typed.isNotEmpty ? typed : (media.isImage ? 'صورة' : media.name),
        clientMsgId: clientId,
        type: media.isImage ? 'image' : 'file',
        metadata: <String, dynamic>{
          ...media.toMetadata(path),
          // المصغّرة: المعرض والقايمة بيعرضوا دي من غير ما ينزّلوا الأصل.
          if (thumbPath != null) 'thumb': thumbPath,
          ...?_replyMetadata(replyTo),
        },
        replyTo: replyTo,
      );
      if (!mounted) return;
      _endUpload();
      setState(() {
        // الفقاعة المؤقتة بتتشال في نفس اللحظة اللي الرسالة الحقيقية بتحل
        // فيها، فمفيش فقاعة صورة من غير مسار تفضل في القايمة.
        _clearPendingImage(clientId, rebuild: false);
        if (sent != null) _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        _replyingTo = null;
      });
      if (sent != null) {
        _markReactionsLoaded(sent.id);
        _schedulePostSendHousekeeping(
          includeRead: false,
          includeReactions: false,
        );
        await _discardTempAfterSend(media.localFile);
      }
    } catch (e) {
      // لو الأصل فشل، المصغّرة ما تفضلش يتيمة في التخزين. التنضيف
      // بيكمل في الخلفية عشان ما يزودش وقت إظهار فشل الرفع الأساسي.
      unawaited(thumbUploadWork.then((String? thumbPath) async {
        if (thumbPath == null) return;
        try {
          await MediaService.instance.deleteUploaded(thumbPath);
        } catch (_) {
          // فشل التنضيف ما يغيّرش نتيجة رفع الأصل.
        }
      }));
      if (!mounted) return;
      // المستخدم لغى بنفسه: الفقاعة بتتشال بهدوء، ومفيش رسالة فشل ولا
      // «إعادة محاولة» — الإلغاء قرار مش عطل.
      if (e is UploadCancelled) {
        _clearPendingImage(clientId);
        _dismissUpload();
        return;
      }
      // الفقاعة المؤقتة بتتشال مع أي فشل: شريط الرفع فوق الكومبوزر هو
      // اللي بيقول للمستخدم إيه حصل، وإعادة المحاولة بتحط الفقاعة تاني.
      _clearPendingImage(clientId);
      // فشل دائم: نفس الملف هيفشل بنفس الشكل كل مرة، فمش بيدخل الطابور.
      if (MediaService.isPermanentUploadError(e)) {
        _dismissUpload();
        // الرسالة بتطبع الحد الحقيقي اللي اتطبّق (كانت بتطبع ١٥٠ ميجا
        // ثابتة لأي ملف، و١٠ ميجا في مسار تاني — الاتنين كلام مش من
        // القيمة اللي رفضت الملف).
        final String limitText = MediaService.permanentUploadMessage(e);
        // «اختار ملف أصغر» بتتقال بس لو المشكلة حجم فعلًا. النوع المرفوض
        // أو ملف تالف مش هيتحل بملف أصغر.
        final bool sizeProblem =
            e is MediaTooLarge || MediaService.isTooLargeError(e);
        _toast(sizeProblem
            ? (media.isVideo
                ? '$limitText. اختار فيديو أصغر.'
                : '$limitText. اختار ملف أصغر.')
            : limitText);
        return;
      }
      if (isOfflineError(e) && media.localFile == null) {
        _dismissUpload();
        _toast('مفيش نت — جرّب تبعت الملف تاني لما الشبكة ترجع.');
      } else if (isOfflineError(e)) {
        _dismissUpload();
        final String? thumbLocal = await _stashThumb(thumbWork);
        await _queueMedia(
          file: media.localFile!,
          name: media.name,
          mime: media.mime,
          size: media.size,
          isImage: media.isImage,
          text: _typedOrName(caption, media),
          type: media.isImage ? 'image' : 'file',
          replyTo: replyTo,
          clientMsgId: clientId,
          extra: <String, dynamic>{
            ...?_replyMetadata(replyTo),
            // الطابور بيرفع المصغّرة مع الأصل لما النت يرجع (نفس مسار
            // الفيديو: thumb_local → thumb).
            if (thumbLocal != null) 'thumb_local': thumbLocal,
          },
        );
      } else if (e is MediaVerifyFailed) {
        // الملف اترفع فعلًا بس السيرفر ما أكّدش: رسالة محددة، مش «فشل
        // رفع الملف» العامة.
        _failUpload(e.userMessage);
      } else {
        // فشل عابر (سيرفر/شبكة): الشريط بيفضل بزرار إعادة المحاولة بدل
        // ما الملف يضيع والمستخدم يبدأ من الأول.
        _failUpload('فشل رفع $label — ${AuthService.arabicError(e)}');
      }
    } finally {
      _uploadFinished();
    }
  }

  Future<void> _sendVoice(RecordedVoice clip, {String? clientMsgId}) async {
    // الماكينة بتنده من `onReadyToSend`، وممكن تبلّغ بعد ما الشات يتقفل.
    if (!mounted || _sendingVoice) return;
    setState(() => _sendingVoice = true);
    // الـid بيتعمل مرة واحدة ويتقفل عليه في إعادة المحاولة: السيرفر بيمنع
    // التكرار على العمود ده، فلو المحاولة الأولى وصلت والرد ضاع، الإعادة
    // بترجّع نفس الصف بدل ما تطلع رسالة صوتية تانية.
    final String clientId = clientMsgId ?? newClientMessageId();
    _beginUpload(
      'الرسالة الصوتية',
      () => _sendVoice(clip, clientMsgId: clientId),
    );
    // على الويب التسجيل بيبقى بايتس في الذاكرة (مفيش ملف)، وعلى الموبايل
    // ملف في الكاش. الاتنين بيروحوا لنفس مسار الرفع.
    final bytes = clip.bytes;
    final file = clip.file;
    final media = bytes != null
        ? PickedMedia.fromBytes(
            bytes: bytes,
            name: clip.name,
            mime: clip.mime,
          )
        : PickedMedia(
            file: file!,
            name: clip.name,
            mime: clip.mime,
            size: clip.size,
          );
    final Map<String, dynamic> pendingMeta = <String, dynamic>{
      ...media.toMetadata(''),
      // المدة بكسر عشري + بالملي، زي الرسالة الحقيقية بالحرف.
      'duration': clip.duration.inMilliseconds / 1000,
      'duration_ms': clip.duration.inMilliseconds,
      if (clip.waveform != null) 'waveform': clip.waveform,
    };
    // الفقاعة قبل الرفع: قبل كده كان المستخدم يسجّل فويس ويستنى الرفع
    // كله (ثواني على شبكة ضعيفة) قبل ما يشوف أي حاجة في الشات.
    _showPendingMedia(
      clientMsgId: clientId,
      type: 'voice',
      metadata: pendingMeta,
      path: file?.path,
      bytes: bytes,
      media: media,
    );
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        onProgress: _onUploadProgress,
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: '',
        clientMsgId: clientId,
        type: 'voice',
        metadata: {
          ...media.toMetadata(path),
          // المدة بكسر عشري + بالملي: الثواني الصحيحة كانت بتقص 0.78 ث من
          // مقطع 5.78، والعداد كان بيوقف عندها.
          'duration': clip.duration.inMilliseconds / 1000,
          'duration_ms': clip.duration.inMilliseconds,
          if (clip.waveform != null) 'waveform': clip.waveform,
        },
        replyTo: _replyingTo?.id,
      );
      if (!mounted) return;
      _endUpload();
      setState(() {
        // الفقاعة المؤقتة بتتشال في نفس اللحظة اللي الرسالة الحقيقية بتحل
        // فيها، فمفيش فقاعة من غير مسار تفضل في القايمة.
        _clearPendingImage(clientId, rebuild: false);
        if (sent != null) _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        _replyingTo = null;
      });
      if (sent != null) {
        _markReactionsLoaded(sent.id);
        _schedulePostSendHousekeeping(
          includeRead: false,
          includeReactions: false,
        );
        await _discardTempAfterSend(file);
      }
    } catch (e) {
      if (!mounted) return;
      // الفقاعة المؤقتة بتتشال مع أي فشل: شريط الرفع فوق الكومبوزر هو
      // اللي بيقول إيه حصل، وفيه زرار إعادة محاولة — مش فقاعة معلّقة.
      _clearPendingImage(clientId);
      if (MediaService.isPermanentUploadError(e)) {
        _dismissUpload();
        _toast(MediaService.permanentUploadMessage(e));
        return;
      }
      if (isOfflineError(e) && file != null) {
        _dismissUpload();
        await _queueMedia(
          file: file,
          name: clip.name,
          mime: clip.mime,
          size: clip.size,
          isImage: false,
          text: '',
          type: 'voice',
          replyTo: _replyingTo?.id,
          extra: <String, dynamic>{
            'duration': clip.duration.inSeconds,
            if (clip.waveform != null) 'waveform': clip.waveform,
          },
        );
      } else {
        // على الويب مفيش ملف يتحفظ في الطابور، فبنعرض إعادة المحاولة.
        _failUpload('فشل رفع الرسالة الصوتية — ${AuthService.arabicError(e)}');
      }
    } finally {
      // الرد ما يفضلش معلّق بعد إرسال الصوت: كان بيسبق إنه يفضل متسجّل
      // فالرسالة الجديدة تطلع وفيها اقتباس مش مقصود.
      if (mounted) {
        setState(() {
          _sendingVoice = false;
          _replyingTo = null;
        });
      } else {
        _replyingTo = null;
      }
    }
  }
}

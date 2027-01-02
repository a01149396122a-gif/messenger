part of 'chat_screen.dart';

// ─────────────────────────────────────────────────────────────────────────
// قلب الفقاعة — `_bubbleCore`
//
// استخراج ميكانيكي من `chat_screen.dart`: نفس الأجساد حرفيًا، ونفس أسماء
// الحقول والدوال، ومن غير أي تغيير في المنطق.
//
// الملف `part` من نفس مكتبة `chat_screen.dart` عن قصد: الدالة بتقرا ١٣ عضو
// خاص من `_ChatScreenState` وبتنادي ٢٠ دالة خاصة فيه. مكتبة منفصلة كانت
// هتحتاج إعادة تسمية كل دول (وبالتالي لمس كل نداء في الشات)، و`part` بتخلي
// الـprivate شغّال زي ما هو — صفر إعادة تسمية وصفر نسخة تانية من الحالة.
//
// اللي بيتغيّر في `chat_screen.dart` عشان ده يشتغل (كلها في تقرير التسليم):
//   ١. `part 'chat_bubble_core.dart';`
//   ٢. `class _ChatScreenState extends _ChatBubbleCoreBase`
//      `    with WidgetsBindingObserver, RouteAware, _ChatBubbleCore`
//   ٣. حذف `_bubbleCore` القديمة من الشات.
//   ٤. `@override` على كل عضو في `_ChatBubbleCoreBase` بيقابله في الشات
//      (لينت `annotate_overrides` في flutter_lints).
// ─────────────────────────────────────────────────────────────────────────

/// العقد بين [_ChatBubbleCore] و[_ChatScreenState]: كل عضو في الشات الفقاعة
/// بتقراه أو بتناديه، **بنفس الاسم الخاص**.
///
/// إعلانات بس، والأجساد الحقيقية في [_ChatScreenState]. الوراثة من [State]
/// هي اللي بتخلي `context` و`setState` و`widget` متاحين للـmixin من غير أي
/// لف أو نسخة.
abstract class _ChatBubbleCoreBase extends _ChatBootBase {
  // ── حالة الشاشة اللي الفقاعة بتقراها ────────────────────────────────────

  /// الرسايل المختارة في وضع التحديد المتعدد.
  Set<String> get _selection;

  /// التفاعلات لكل رسالة (الشيب اللي على حرف الفقاعة).
  Map<String, ReactionSummary> get _reactions;

  /// الرسايل اللي بتنطوي (بعد ما تتبعت/تتشال).
  Set<String> get _collapsing;

  /// وضع التحديد المتعدد شغّال.
  bool get _selecting;

  /// مفاتيح الفقاعات (قياس/انتقال/سكرول لرسالة معيّنة).
  Map<String, GlobalKey> get _bubbleKeys;

  /// الصور المحلية اللي لسه بتترفع.
  Map<String, _PendingImage> get _pendingImages;

  /// الاستطلاعات المعروضة في الشات.
  Map<String, Poll> get _polls;

  /// استطلاعات فيها تصويت في الطريق.
  Set<String> get _pollBusy;

  /// رسايل فشل «حذف للجميع».
  Set<String> get _deleteFailed;

  /// موضع آخر لمسة — قائمة الرسالة بتطلع منه.
  set _pressAt(Offset? value);

  /// الرسالة اللي بنرد عليها.
  set _replyingTo(ChatMessage? value);

  // ── دوال الشات اللي الفقاعة بتناديها ────────────────────────────────────

  /// كبسولة رسالة النظام (تغيير مدة الاختفاء مثلًا).
  Widget _systemBubble(ChatMessage message);

  /// الملصق: من غير فقاعة، بس بغلاف اللمس (ضغط مطوّل/سحب/تحديد).
  Widget _stickerWithGestures(ChatMessage message);

  /// فتح أفعال الرسالة (قائمة الضغط المطوّل) من أي مسار.
  VoidCallback _openActionsFor(ChatMessage message);

  /// الرسالة معاها نص من المستخدم (تعليق على ميديا)؟
  bool _hasUserCaption(ChatMessage message);

  /// صندوق الاقتباس (الرد على رسالة).
  Widget _replyQuote(ChatMessage message);

  /// رسم الملصق نفسه.
  Widget _stickerBubble(ChatMessage message);

  /// فقاعة الصورة + حراس المحتوى.
  Widget _imageBubble(ChatMessage message, {Widget? overlay});

  /// الوقت والتك فوق الصورة العريانة.
  Widget _photoMeta(ChatMessage message, {required bool mine});

  /// تحديد/إلغاء تحديد رسالة.
  void _toggleSelection(ChatMessage message);

  /// بطاقة الملف اللي لسه بيترفع.
  Widget _pendingFileBubble(ChatMessage message);

  /// فقاعة الملف.
  ///
  /// ليها جسم هنا مش إعلان: `flush` ليها قيمة افتراضية، والقيم الافتراضية
  /// ممنوعة في الإعلانات الـabstract. الجسم بيرمي استثناء وبيتغطّى في
  /// [_ChatScreenState]، فمفيش أي سلوك بيتغيّر.
  Widget _fileBubble(
    ChatMessage message, {
    Widget? meta,
    bool flush = false,
  }) =>
      throw UnimplementedError(
        '_ChatScreenState لازم تعمل override لـ_fileBubble',
      );

  /// الوقت وحالة التسليم/القراءة.
  ///
  /// `overlayOn` **بيتمرر فعلًا** من `chat_screen.dart:5853`
  /// (`_meta(message, mine: mine, overlayOn: context.p.scrim)`). المحلّل
  /// بيشتكي على الإعلان المجرّد لوحده (unused_element_parameter) لأنه مش
  /// شايف النداء من هنا — تحذير كاذب، والـignore ضيّق عليه بس.
  // ignore: unused_element_parameter
  Widget _meta(ChatMessage message, {required bool mine, Color? overlayOn});

  /// فقاعة الصوت.
  Widget _voiceBubble(ChatMessage message, {required bool mine});

  /// تصويت على استطلاع.
  Future<void> _votePoll(ChatMessage message, String optionId);

  /// فتح قائمة المصوّتين.
  Future<void> _openPollVoters(ChatMessage message);

  /// فقاعة النص (بترسم كارت المعاينة جواها).
  Widget _messageText(ChatMessage message, {required bool mine});

  /// الفيديو اللي من غير تعليق: اسم الملف مش بيتعرض.
  bool _isVideoNameOnly(ChatMessage message);

  /// علامة فشل «حذف للجميع».
  Widget _deleteFailedMark(ChatMessage message);

  /// إعادة إرسال رسالة فشلت.
  Future<void> _retryOutgoing(ChatMessage message);

  /// لون اسم المرسل في الجروبات.
  Color _senderColor(AppChatColors c, String uid);
}

/// قلب الفقاعة: بيركّب الرسالة كاملة (الاقتباس، الميديا، النص، الوقت،
/// علامة فشل الحذف) جوّا غلاف اللمس والسحب والحركة.
///
/// الجسم منقول حرفيًا من [_ChatScreenState._bubbleCore] — الفرق الوحيد
/// `_ChatScreenState._reactionHang` (الـstatic مش بيتورّث في الـmixin).
mixin _ChatBubbleCore on _ChatBubbleCoreBase {
  /// مدة المقطع اللي لسه بيترفع: من الميتاداتا نفسها اللي هتروح للسيرفر.
  ///
  /// `duration_ms` أولًا لأن الثواني الصحيحة كانت بتقص الكسر (٥.٧٨ ث من
  /// مقطع ٥.٧٨ كانت بتتعرض ٥)، وبعدها `duration` بالثواني.
  int _pendingSeconds(ChatMessage message) {
    final Object? ms = message.metadata?['duration_ms'];
    if (ms is num && ms > 0) return (ms / 1000).round();
    final Object? seconds = message.metadata?['duration'];
    if (seconds is num && seconds > 0) return seconds.round();
    return 0;
  }

  Widget _bubbleCore(
    ChatMessage message, {
    bool firstInGroup = true,
    bool lastInGroup = true,
    bool sameSenderGap = false,
  }) {
    final c = AppChatColors.of(context);
    // رسالة نظامية (تغيير مدة الاختفاء مثلًا): مش رسالة حد، فمالهاش فقاعة
    // ولا تكات ولا قائمة — كبسولة رمادية في نص المحادثة، زي واتساب.
    if (message.type == 'system') return _systemBubble(message);
    // الملصق: مالوش فقاعة خالص في واتساب — الملصق بحجمه المربع وبس،
    // والوقت والتك بيقعدوا في شريط صغير تحته. بنرجّعه من هنا بدري عشان
    // ما يعديش على صف الفقاعة اللي بيوسّع نفسه ويوسّط الملصق في الشاشة.
    // الرجوع المبكر ده كان بيتخطى غلاف اللمس كمان، فبنلفّ الملصق في
    // [_stickerWithGestures]: نفس الشكل، وبضغط مطوّل وسحب وتحديد.
    // نفس شرط الرسم اللي تحت: أي صف معاه pack_id ملصق، حتى لو نوعه في
    // الداتابيز مش 'sticker' (صفوف قديمة/خربانة). من غير الشرط ده الصف
    // كان بيعدّي على مسار الفقاعة ويطلع فقاعة صادرة فاضية.
    if (message.looksLikeSticker && !message.isDeleted) {
      return _stickerWithGestures(message);
    }
    final mine = message.senderId == widget.me.id;
    // مختارة في وضع التحديد المتعدد؟ الفقاعة بتاخد حلقة وصبغة، عشان
    // المستخدم يشوف اللي اختاره مش العدّاد في الهيدر بس.
    final bool selected = _selection.contains(message.id);
    // ناحية الذيل = ناحية الفقاعة نفسها: الصادر عند end (شمال في RTL)
    // والوارد عند start. نفس التعبير اللي الـAlign بيستخدم تحت.
    final showName = widget.chat.isGroup && !mine;
    final hasReactions = _reactions[message.id]?.counts.isNotEmpty ?? false;
    // من غير ذيل: كل الحواف بنفس الاستدارة (زي تيليجرام).
    // المحذوفة بتتعرض كنص بس: مفيش ميديا ولا ملصق لمحتوى اتشال.
    final isMedia = !message.isDeleted &&
        (message.isImage ||
            message.isFile ||
            message.isVoice ||
            message.isSticker);

    // صورة لوحدها من غير نص ولا رد ولا تفاعلات: الفقاعة بتختفي واللي
    // بيبان هو الصورة نفسها، والوقت والتكات بيقعدوا فوقها في كبسولة
    // غامقة — نفس اللي واتساب بيعمله. أي حاجة زيادة (نص، رد، تفاعل،
    // اسم مرسل) بترجّع الفقاعة العادية عشان تفضل مقروءة.
    // ملف من غير نص ولا رد: الوقت بيقعد في آخر الصف مع الاسم والحجم،
    // فما بندورش عليه تحت الفقاعة في سطر لوحده.
    // ملف لوحده من غير نص ولا رد: الفقاعة من غير حشوة والبطاقة بتحط
    // حشوتها بنفسها (4dp زي اللقطة)، والوقت بيقعد جوه البطاقة تحت اللوح.
    final bool bareDoc = message.isFile &&
        !message.isVideo &&
        !message.isDeleted &&
        !_hasUserCaption(message) &&
        message.replyTo == null &&
        !message.isForwarded &&
        !hasReactions &&
        !showName;
    // صورة من غير نص ولا رد: واتساب مابيرسمش فقاعة خلفها — الصورة نفسها
    // هي الفقاعة. التفاعل مش سبب لرسم الفقاعة (في واتساب الشيب بيقعد على
    // حرف الصورة)، عشان كده `hasReactions` مش شرط هنا.
    final bool barePhoto = message.isImage &&
        !message.isDeleted &&
        !_hasUserCaption(message) &&
        message.replyTo == null &&
        !message.isForwarded;
    // الملصق مالهوش فقاعة خالص في واتساب: لا خلفية ولا حشوة ولا ذيل.
    final bool bareSticker = message.isSticker &&
        !message.isDeleted &&
        message.content.trim().isEmpty &&
        message.replyTo == null;

    // سحب على الرسالة = رد عليها، زي واتساب: الفقاعة بتتحرك مع الصباع
    // وأيقونة الرد بتكبر، واللمسي الخفيف عند الحد (SwipeToReply).
    // كل مسارات فتح أفعال الرسالة (ضغط مطوّل، كليك يمين، وزرار ⋮ على
    // الـhover) بتمشي من هنا، عشان ما يبقاش كل مسار بيعمل حاجة لوحده.
    // لو الحذف للجميع فشل، الضغطة المطوّلة على الرسالة بتحاول تاني على طول
    // (النداء idempotent: نفس العملية، ونفس النتيجة لو فشلت تاني). القائمة
    // العادية بترجع أول ما المستخدم يشيل العلامة.
    final VoidCallback openActions = _openActionsFor(message);

    return Align(
      // جهة الفقاعة: الصادر عند end (شمال في RTL) والوارد عند start (يمين
      // في RTL). التحكم في _ChatBubbleSide.outgoingAtStart.
      alignment: (mine == _ChatBubbleSide.outgoingAtStart)
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      // widthFactor: 1 = الـAlign بيتقلّص لعرض الفقاعة نفسها بدل ما ياخد
      // عرض الصف كله (الشيب وزر التحويل بيتثبتوا على حرف الفقاعة).
      widthFactor: 1,
      // widthFactor: 1 = الـAlign بيتقلّص لعرض الفقاعة نفسها بدل ما ياخد
      // عرض الصف كله. ده اللي بيثبّت زر التحويل والشيب على حرف الفقاعة:
      // قبل كده الـAlign كان بياخد العرض كله فالسهم كان بيطير على حرف
      // الشاشة (وبيبان عايم في الفراغ على 1280) — والمحاذاة على حرف الشات
      // بقت شغل الـAlign اللي برّه في [_bubble].
      child: BubbleEnter(
        key: ValueKey<String>('enter-${message.id}'),
        fresh: _fresh.containsKey(message.id),
        // الحركة خلصت: الرسالة مش «جديدة» بعد كده، فمن غير ما نفضل
        // شايلينها في القائمة للأبد. الودجت بيفضل بنفس طبقات الرسم
        // (BubbleEnter بيفتكر إنها كانت جديدة) فالرسم ما بيتغيّرش.
        onEntered: () => _fresh.remove(message.id),
        outgoing: mine,
        delay: _fresh[message.id] ?? Duration.zero,
        child: Listener(
            // الـListener مش بيدخل الـgesture arena خالص، فمفيش حاجة تقدر
            // تسبقه: كليك يمين بيوصل هنا حتى لو مستمع السحب اللي جوه الفقاعة
            // كسب الـarena الأول. ده المسار المضمون على الويب.
            behavior: HitTestBehavior.translucent,
            onPointerDown: (PointerDownEvent event) {
              // موضع اللمسة لكل ضغطة: قائمة الرسالة بتطلع من هنا.
              _pressAt = event.position;
              if ((event.buttons & kSecondaryMouseButton) == 0) return;
              if (kDebugMode) {
                debugPrint('chat bubble right-click: ${message.id}');
              }
              openActions();
            },
            child: GestureDetector(
                // نفس الكليك كمان على GestureDetector (احتياطي): القفل الزمني
                // بيمنع إنه يفتح القائمة مرتين.
                behavior: HitTestBehavior.translucent,
                // Down وUp الاتنين مربوطين: بعض المتصفحات بتبعت Down بس،
                // والقفل الزمني (_actionsTooSoon) بيمنع الفتح مرتين.
                onSecondaryTapDown: (_) => openActions(),
                onSecondaryTap: openActions,
                child: SwipeToReply(
                  // مفيش سحب وقت التحديد المتعدد: الصف كله بيتحدد، والسحب كان
                  // بيفتح رد فوق وضع التحديد. ورسالة النظام مالهاش رد أصلًا.
                  enabled: !message.isLocal &&
                      !_collapsing.contains(message.id) &&
                      _selection.isEmpty &&
                      message.type != 'system',
                  onReply: () => setState(() => _replyingTo = message),
                  child: MaybeCollapseAway(
                    collapsing: _collapsing.contains(message.id),
                    child: _BubbleHoverMenu(
                        enabled: kIsWeb && message.type != 'system',
                        background: mine ? c.outgoingBubble : c.incomingBubble,
                        onPressed: openActions,
                        child: GestureDetector(
                          // الضغط المطول بيفتح القائمة زي الأول (رد/تفاعل/نسخ سريع)،
                          // والتحديد المتعدد من أول عنصر فيها — عشان ما نخسّرش الأفعال
                          // السريعة اللي بتتعمل كل يوم.
                          // الضغط المطوّل شغّال بالماوس كمان على الويب (Flutter بيبعت
                          // long-press للماوس)، ومش متعطّل بأي شرط kIsWeb.
                          // السلوك opaque: من غيره المساحة الفاضية جوه الفقاعة (جنب نص
                          // قصير، أو حشوة الفقاعة) مش بتتحسب لمس، والضغط المطول عليها كان
                          // بيروح للخلفية وما بيفتحش القايمة. النص هو اللي كان بيمسك اللمس.
                          behavior: HitTestBehavior.opaque,
                          onLongPress: openActions,
                          onTap: message.localStatus == MessageStatus.failed
                              ? () => _retryOutgoing(message)
                              : !_selecting
                                  ? null
                                  : () => _toggleSelection(message),
                          child: ValueListenableBuilder<String?>(
                            valueListenable: _highlightedMessageId,
                            // التمييز بيتغيّر لحظة الانتقال لنتيجة بحث بس، والفقاعة هي
                            // اللي بتتبني تاني مش الشاشة كلها.
                            builder: (context, highlightedId, _) => Container(
                              key: _bubbleKeys.putIfAbsent(
                                  message.id, () => GlobalKey()),
                              // هوامش الفقاعة من الـAPK: الوارد 19 بداية / 12 نهاية، والصادر
                              // 12 / 15. والصف 8 فوق و4 تحت — الـ8 بتيجي فوق مع فجوة المجموعة
                              // (12 بين مرسلين مختلفين)، والـ4 تحت بتفصل الرسالة عن اللي بعدها.
                              // ignore: lines_longer_than_80_chars
                              margin: EdgeInsetsDirectional.only(
                                  start: mine
                                      ? BubbleMetrics.outgoingStart
                                      : BubbleMetrics.incomingStart,
                                  end: mine
                                      ? BubbleMetrics.outgoingEnd
                                      : BubbleMetrics.incomingEnd,
                                  top: sameSenderGap
                                      ? BubbleMetrics.sameSenderGap
                                      : BubbleMetrics.otherSenderGap,
                                  bottom: hasReactions
                                      ? _ChatScreenState._reactionHang
                                      : BubbleMetrics.innerPad),
                              // حشوة الفقاعة 4، وناحية الذيل بتاخد 8 كمان عشان الذيل جزء من
                              // مسار الفقاعة نفسه (شوف _WhatsAppBubblePainter) والنص ما يقعدش
                              // تحته. النص جوه بياخد 5 كمان، فالمجموع 9 زي المواصفة.
                              constraints: BoxConstraints(
                                // نسبة من العرض بسقف مطلق: على 1280 كانت النسبة بتطلع فقاعة
                                // 1010px لصورة 220px، يعني ~780px فراغ أخضر.
                                // المواصفة: نسبة 0.80 وبسقف bubbleMaxWidthWide 520 على الويب.
                                maxWidth: (MediaQuery.sizeOf(context).width *
                                        Sizes.messageMaxWidthFraction)
                                    .clamp(0.0, Layout.bubbleMaxWidthWide),
                              ),
                              decoration: BoxDecoration(
                                // الخلفية والزوايا والذيل بقوا مسار واحد في الرسّام تحت؛
                                // الـdecoration مش محتاج لون ولا حد. واتساب: صفر حدود.
                                // التحديد بعد البحث: حلقة لونية بدل حد بيغيّر مقاس الفقاعة.
                                // وفي وضع التحديد: حلقة بلون العلامة. قبل كده الرسالة
                                // المختارة كانت بتتشال وتتضاف من غير أي علامة على الشاشة.
                                boxShadow: selected
                                    ? <BoxShadow>[
                                        BoxShadow(
                                          color: context.colors.primary,
                                          spreadRadius: Sizes.ringSpread * 2,
                                        ),
                                      ]
                                    : highlightedId == message.id
                                        ? <BoxShadow>[
                                            BoxShadow(
                                                color: c.statusRead,
                                                spreadRadius: Sizes.ringSpread),
                                          ]
                                        : null,
                              ),
                              // صبغة فوق الفقاعة نفسها: علامة تلوين واضحة من غير ما يتغيّر
                              // مقاس الفقاعة ولا يتزحزح نصها.
                              foregroundDecoration: selected
                                  ? BoxDecoration(
                                      color: context.colors.primary
                                          .withValues(alpha: Opacities.a16),
                                      borderRadius:
                                          BorderRadiusDirectional.circular(
                                              Corners.medium),
                                    )
                                  : null,
                              child: CustomPaint(
                                // الذيل لأول فقاعة بالمجموعة بس، زي واتساب.
                                painter: (barePhoto || bareSticker)
                                    ? null
                                    : _WhatsAppBubblePainter(
                                        // الوارد **مصمت** #1F272A — أكده قياس مستقل على لقطة
                                        // واتساب رسمية (والـAPK: #20272B). الشفافية 90/96%
                                        // كانت بتخليه #1E2629.
                                        color: mine
                                            ? c.outgoingBubble
                                            : c.incomingBubble,
                                        // الذيل على أول فقاعة في المجموعة بس، وعلى ناحية
                                        // المرسل: الصادر عند النهاية (شمال في RTL) والوارد
                                        // عند البداية.
                                        tailSide:
                                            !firstInGroup ? 0 : (mine ? 1 : -1),
                                      ),
                                // الحشوة جوه الرسّام مش جوه الـContainer: الرسّام بيرسم
                                // في صندوقه هو، فلو الحشوة كانت برّاه الفقاعة كانت بتترسم
                                // على قد النص بالظبط (24px) والنص كان بيلزق في الحرف.
                                child: Padding(
                                  // فقاعة الصوت بس: حشوة أضيق (4 بدل 8/6.35) عشان صورة
                                  // المرسل تقعد على 3-4dp من حرف الفقاعة زي واتساب. أي فقاعة
                                  // تانية بتاخد الحشوة القديمة بالظبط.
                                  padding: (barePhoto || bareDoc || bareSticker)
                                      ? EdgeInsets.zero
                                      : message.isVoice
                                          ? const EdgeInsetsDirectional.only(
                                              start: Space.u4,
                                              end: Space.u4,
                                              top: Space.u4,
                                              bottom: Space.u4,
                                            )
                                          : EdgeInsetsDirectional.only(
                                              // design-lint: ok (حشوة النص من الـAPK)
                                              // من layout الرسالة في الـAPK: النص 8 بداية، 5 تحت،
                                              // و0/4 نهاية (الوارد 0 والصادر 4). مفيش مساحة
                                              // محجوزة للذيل — بيترسم بره الصندوق.
                                              start:
                                                  8, // design-lint: ok (padding_start من الـAPK)
                                              end: mine
                                                  ? 4
                                                  : 0, // design-lint: ok (padding_end من الـAPK)
                                              // الحشوة الرأسية من لقطة ٢٠٢٦: (37.7 − 27.7) / 2 = 5dp.
                                              top:
                                                  6.35, // design-lint: ok (P/2 من معادلة H(n)=nL+P)
                                              bottom:
                                                  6.35, // design-lint: ok (P/2 من معادلة H(n)=nL+P)
                                            ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (showName)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              bottom: Space.u3),
                                          child: Text.rich(
                                            // اللاتيني في الاسم بخط الواجهة (Cairo) والعربي بخط
                                            // الشات: الاسم بيورّث Naskh من ثيم الشاشة، وNaskh
                                            // عنده جليفات لاتيني فالاسم الإنجليزي بيطلع سيريف.
                                            chatTextSpan(
                                              widget.chat
                                                  .nameOf(message.senderId),
                                              TextStyle(
                                                fontSize: ChatTypography
                                                    .senderSize, // design-lint: ok
                                                fontWeight: FontWeight.w600,
                                                color: _senderColor(
                                                    c, message.senderId),
                                              ),
                                            ),
                                          ),
                                        ),
                                      // فقاعة الصوت مالهاش اقتباس: الصف اللي كان بيطلع جواها
                                      // («عبدالله — رسالة صوتية») كان بيبان كأن الصوت بيرد على
                                      // نفسه. الصوت بيتعرّف بصوته وموجته ووقته، خلاص.
                                      // الرسالة المتمسوحة مالهاش اقتباس: واتساب بيشيل صندوق
                                      // الرد مع المحتوى. من غير الشرط ده الفقاعة كانت بتفضل
                                      // بتوري اسم صاحب الرسالة الأصلية ونوعها («صورة») فوق
                                      // «تم حذف هذه الرسالة» — يعني المستخدم بيعرف إن اللي
                                      // اتمسح صورة، والاسم بيفضل ظاهر.
                                      if (message.replyTo != null &&
                                          !message.isVoice &&
                                          !message.isDeleted)
                                        _replyQuote(message),
                                      if (message.isForwarded)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              bottom: Space.u3),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Icon(
                                                Icons.forward_rounded,
                                                textDirection:
                                                    TextDirection.rtl,
                                                size: Sizes.iconMicro,
                                                color: context
                                                    .colors.textSecondary,
                                              ),
                                              const SizedBox(width: Space.u4),
                                              Text(
                                                'تم التحويل',
                                                style: TextStyle(
                                                  fontSize:
                                                      11, // design-lint: ok — حجم شارة صغيرة مش من مقياس النص
                                                  fontStyle: FontStyle.italic,
                                                  color: context
                                                      .colors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      Padding(
                                        padding: (barePhoto || bareDoc)
                                            ? EdgeInsets.zero
                                            : const EdgeInsetsDirectional
                                                .symmetric(
                                                horizontal:
                                                    5), // design-lint: ok (حشوة النص 5 + 4 = 9)
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            // التصنيف الحقيقي: أي صف معاه pack_id هو ملصق، حتى لو نوعه
                                            // في الداتابيز 'voice' — ده صف خربان، ومكانه مش زرار تشغيل.
                                            if (message.looksLikeSticker)
                                              _stickerBubble(message),
                                            if (message.isImage)
                                              _imageBubble(
                                                message,
                                                overlay: barePhoto
                                                    ? _photoMeta(message,
                                                        mine: mine)
                                                    : null,
                                              ),
                                            // الفيديو بياخد الفقاعة قبل الملف: نوعه 'file' بس الـ mime
                                            // بيقول إنه فيديو، وليه مشغل بدل أيقونة مرفق.
                                            // فيديو لسه بيترفع: فقاعة مؤقتة بنفس مقاس
                                            // الفقاعة، مش فراغ لحد ما الرفع يخلص (زي الصور).
                                            if (message.isVideo &&
                                                _pendingImages
                                                    .containsKey(message.id))
                                              PendingMediaBubble(
                                                kind: PendingMediaKind.video,
                                                mine: mine,
                                                seconds: _pendingSeconds(message),
                                                progress: _pendingImages[message.id]!
                                                    .progress,
                                              ),
                                            if (message.isVideo &&
                                                !_pendingImages
                                                    .containsKey(message.id))
                                              // التحديد المتعدد: المشغّل جواه onTap خاص بيه، فبنلفّه
                                              // عشان الدوس يحدد بدل ما يشغّل الفيديو.
                                              _SelectableMedia(
                                                selecting: _selecting,
                                                onTap: () =>
                                                    _toggleSelection(message),
                                                child: VideoBubble(
                                                  message: message,
                                                  // لو النسخة اللي في الواجهة ناقصة، الفقاعة بتجيب الصف
                                                  // الحقيقي من الداتابيز بدل ما تعرض «جرّب تاني».
                                                  resolveMessage: () => widget
                                                      .repository
                                                      .fetchMessage(
                                                    chatId: widget.chat.id,
                                                    messageId: message.id,
                                                  ),
                                                ),
                                              ),
                                            if (message.isFile &&
                                                !message.isVideo)
                                              _pendingImages
                                                      .containsKey(message.id)
                                                  ? _pendingFileBubble(message)
                                                  : _fileBubble(
                                                      message,
                                                      flush: bareDoc,
                                                      meta: bareDoc
                                                          ? _meta(message,
                                                              mine: mine)
                                                          : null,
                                                    ),
                                            // صوت لسه بيترفع: فقاعة بالمدة والموجة ونسبة
                                            // الرفع فورًا، بدل ما المستخدم يستنى الرفع كله.
                                            if (message.isVoice &&
                                                _pendingImages
                                                    .containsKey(message.id))
                                              PendingMediaBubble(
                                                kind: PendingMediaKind.voice,
                                                mine: mine,
                                                seconds: _pendingSeconds(message),
                                                progress: _pendingImages[message.id]!
                                                    .progress,
                                              ),
                                            if (message.isVoice &&
                                                !_pendingImages
                                                    .containsKey(message.id))
                                              _voiceBubble(message, mine: mine),
                                            // استطلاع رأي: السؤال والخيارات والنسب في فقاعة واحدة،
                                            // والوقت والتكات في سطرها الأخير. المحذوف بيقع على مسار
                                            // النص العادي (يعرض «تم حذف هذه الرسالة»).
                                            if (message.isPoll &&
                                                !message.isDeleted)
                                              PollBubble(
                                                poll: _polls[message.id],
                                                mine: mine,
                                                now: widget.repository.now,
                                                meta:
                                                    _meta(message, mine: mine),
                                                busy: _pollBusy
                                                    .contains(message.id),
                                                onVote: (String optionId) =>
                                                    unawaited(_votePoll(
                                                        message, optionId)),
                                                onViewVotes: () => unawaited(
                                                    _openPollVoters(message)),
                                              ),
                                            // الفيديو من غير تعليق: محتواه هو اسم الملف، وكان بيترسم
                                            // بخط أبيض كبير فوق المصغّرة. اسم الملف مش محتاج يظهر خالص.
                                            if ((!message.isPoll ||
                                                    message.isDeleted) &&
                                                (!isMedia ||
                                                    _hasUserCaption(message)) &&
                                                !_isVideoNameOnly(
                                                    message)) ...<Widget>[
                                              _messageText(message, mine: mine),
                                              // مفيش كارت معاينة تاني هنا: `_messageText` بيرجّع الفقاعة
                                              // ومعاها الكارت جواها، فالنداء التاني كان بيرسم الكارت
                                              // مرتين تحت بعض في أي رسالة ميديا بتعليق فيه لينك.
                                            ],
                                            // سطر «وفّرت ٦٤٪» اتشال من الفقاعة: ده كلام للمطورين مش
                                            // للمستخدم، وكان بيبان تحت كل صورة مرسلة. الحجمين لسه
                                            // محفوظين في ميتاداتا الرسالة لو احتجناهم في شاشة تشخيص.
                                            // الرسالة الصوتية بتحط وقتها وتكاتها جوه صفها الرفيع، فممنوع
                                            // يتكرروا هنا بره الفقاعة.
                                            if (isMedia &&
                                                !message.isVoice &&
                                                !barePhoto &&
                                                !bareDoc &&
                                                // التعليق نفسه بيترسم بـ_meta جواه، فالسطر ده كان
                                                // بيطبع الوقت والتك مرتين تحت بعض.
                                                !_hasUserCaption(message))
                                              Padding(
                                                // 12: الوقت كان ملزوق في حرف الصورة من تحت.
                                                padding: const EdgeInsets.only(
                                                    top: Space.u12),
                                                child: Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerEnd,
                                                  // widthFactor: من غيره الـAlign بياخد أقصى عرض متاح،
                                                  // ففقاعة صورة 220 كانت بتتفرّد 320 وفاضل 100px فاضي.
                                                  // التعليق ده كان بيوصف الحل والسطر ناقص: على الويب
                                                  // الفقاعة كانت تفضل 520 مهما كان مقاس الفيديو.
                                                  widthFactor: 1,
                                                  child: _meta(message,
                                                      mine: mine),
                                                ),
                                              ),
                                            // العلامة آخر حاجة في الفقاعة: سطر حالة تحت الرسالة، مش
                                            // عنوان فوقها.
                                            if (_deleteFailed
                                                .contains(message.id))
                                              _deleteFailedMark(message),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )),
                  ),
                ))),
      ),
    );
  }
}


/// نوع الميديا اللي لسه بتترفع.
enum PendingMediaKind { voice, video }

/// فقاعة مؤقتة للصوت والفيديو **قبل** ما الرفع يخلص.
///
/// ليه: الصورة كان ليها فقاعة مؤقتة من زمان (`_showPendingUpload`)، لكن
/// الصوت والفيديو كانوا بيسيبوا الشات فاضي لحد ما الرفع كله يخلص —
/// المستخدم يسجّل فويس ويستنى ثواني قبل ما يشوف أي حاجة. واتساب بيحط
/// الفقاعة في نفس اللحظة، والرفع بيكمل تحتها.
///
/// الفقاعة دي عرض بس: النسبة بتيجي من `_PendingImage.progress` بتاع
/// الرسالة نفسها، فلما الرفع يخلص الرسالة الحقيقية بتحل مكانها.
class PendingMediaBubble extends StatelessWidget {
  const PendingMediaBubble({
    super.key,
    required this.kind,
    required this.mine,
    required this.seconds,
    required this.progress,
  });

  final PendingMediaKind kind;
  final bool mine;

  /// مدة المقطع بالثواني (٠ لو مش معروفة).
  final int seconds;

  /// نسبة الرفع ٠..١ — نفس الرقم اللي على شريط الرفع فوق الكومبوزر.
  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    final Color bubble = mine ? c.outgoingBubble : c.incomingBubble;
    final Color on = mine ? c.outgoingText : c.incomingText;
    final bool voice = kind == PendingMediaKind.voice;
    final TextStyle style = context.typography.meta.copyWith(color: on);
    return Container(
      // مقاس واتساب: فقاعة الصوت عرضها ثابت، والفيديو ٢٢٠.
      constraints: BoxConstraints(
        maxWidth: voice ? Sizes.voiceBubbleWidth : 220, // design-lint: ok (عرض فقاعة فيديو زي واتساب)
      ),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u8,
        vertical: Space.u8,
      ),
      decoration: BoxDecoration(
        color: bubble,
        borderRadius: BorderRadiusDirectional.circular(Corners.medium),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            voice ? Icons.mic_rounded : Icons.videocam_rounded,
            size: Sizes.tickIconState,
            color: on,
          ),
          const SizedBox(width: Space.u6),
          if (seconds > 0)
            Text(
              Ar.duration(Duration(seconds: seconds)),
              style: style,
            ),
          if (seconds > 0) const SizedBox(width: Space.u6),
          ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (BuildContext context, double value, Widget? _) {
              final bool known = value > 0;
              final int percent = (value * 100).clamp(0, 100).round();
              return Text(
                known ? '${Ar.number(percent)}٪' : 'بيترفع…',
                style: style,
              );
            },
          ),
        ],
      ),
    );
  }
}

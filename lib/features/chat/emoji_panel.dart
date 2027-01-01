import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// لوحة الإيموجي الكاملة — كانت ناقصة: المحادثة كان فيها أيقونة بتفتح
/// منتقي إيموجي للتفاعل (٤٠ إيموجي)، ومفيش لوحة إيموجي حقيقية.
///
/// الشكل من لقطة المستخدم (٣٦٠×٨٠٠ مصغّرة ٠.٨، فـ`dp = px × 1.25`):
/// - صف بحث فوق (نفس صف البحث اللي بيحل محل كبسولة الوضع).
/// - «الأخيرة» تحت البحث لما يبقى فيه إيموجي مستخدم.
/// - أقسام بعنوان ١٣sp رمادي، و٨ إيموجي في السطر.
/// - شريط أقسام تحت ٤٨dp بأيقونات بتوّدي للقسم.
///
/// كل إيموجي في اللوحة ليه كلمات بحث عربي وإنجليزي، عشان البحث يلاقيه
/// بالاسم مش بالشكل.

/// قسم إيموجي: اسم عربي + أيقونة الشريط + الإيموجي وكلماتها.
class EmojiCategory {
  const EmojiCategory({
    required this.name,
    required this.icon,
    required this.entries,
  });

  final String name;
  final IconData icon;

  /// (الإيموجي، كلمات البحث).
  final List<(String, String)> entries;
}

/// أقسام اللوحة — الترتيب زي واتساب: الوشوش الأول، وبعدها اليدين،
/// والحيوانات، والأكل، والأنشطة، والسفر، والأشياء، والرموز.
const List<EmojiCategory> emojiCategories = <EmojiCategory>[
  EmojiCategory(
    name: 'الوجوه',
    icon: Icons.emoji_emotions_outlined,
    entries: <(String, String)>[
      ('😀', 'ضحك ابتسامة grin smile'),
      ('😃', 'ضحك فم مفتوح smile'),
      ('😄', 'ضحك عيون smile'),
      ('😁', 'ضحكة اسنان grin'),
      ('😆', 'ضحك قوي laugh'),
      ('😅', 'مكسوف عرق sweat'),
      ('🤣', 'ضحك كتير rofl'),
      ('😂', 'دموع ضحك joy'),
      ('🙂', 'ابتسامة بسيطة smile'),
      ('🙃', 'مقلوب upside'),
      ('😉', 'غمزة wink'),
      ('😊', 'خدود حمرا blush'),
      ('😇', 'ملاك هالة angel'),
      ('🥰', 'حب قلوب love'),
      ('😍', 'عيون قلب love eyes'),
      ('🤩', 'نجوم معجب star'),
      ('😘', 'بوسة kiss'),
      ('😗', 'بوسة صغيرة kiss'),
      ('😚', 'بوسة مغمضة kiss'),
      ('😙', 'بوسة بسمة kiss'),
      ('🥲', 'دمعة فرح tear'),
      ('😋', 'لذيذ yum'),
      ('😛', 'لسان tongue'),
      ('😜', 'لسان غمزة tongue wink'),
      ('🤪', 'مجنون crazy'),
      ('😝', 'لسان مقفول tongue'),
      ('🤑', 'فلوس money'),
      ('🤗', 'حضن hug'),
      ('🤭', 'ضحكة مستورة giggle'),
      ('🤫', 'سكوت shh'),
      ('🤔', 'تفكير think'),
      ('🤐', 'سوكتي zip'),
      ('🤨', 'حاجب مرفوع eyebrow'),
      ('😐', 'محايد neutral'),
      ('😑', 'بلا تعبير blank'),
      ('😶', 'من غير فم silent'),
      ('😏', 'خبيث smirk'),
      ('😒', 'زهقان unamused'),
      ('🙄', 'لف عين eyes roll'),
      ('😬', 'محرج grimace'),
    ],
  ),
  EmojiCategory(
    name: 'المشاعر',
    icon: Icons.sentiment_dissatisfied_outlined,
    entries: <(String, String)>[
      ('😔', 'زعلان حزين sad'),
      ('😞', 'خيبة disappointed'),
      ('😟', 'قلقان worried'),
      ('😕', 'مش فاهم confused'),
      ('🙁', 'زعل بسيط frown'),
      ('☹️', 'زعل frown'),
      ('😣', 'تعبان persevere'),
      ('😖', 'مضايق confounded'),
      ('😫', 'تعب tired'),
      ('😩', 'زهق weary'),
      ('🥺', 'رجاء عيون puppy'),
      ('😢', 'دمعة حزين cry'),
      ('😭', 'عياط sob'),
      ('😤', 'غضب نفس triumph'),
      ('😠', 'غضب angry'),
      ('😡', 'غضب شديد rage'),
      ('🤬', 'شتيمة cursing'),
      ('🤯', 'مصدوم mind blown'),
      ('😳', 'مكسوف flushed'),
      ('🥵', 'حر hot'),
      ('🥶', 'برد cold'),
      ('😱', 'خوف صرخة scream'),
      ('😨', 'خايف fearful'),
      ('😰', 'قلق عرق anxious'),
      ('😥', 'زعل عرق sad sweat'),
      ('😓', 'تعب عرق sweat'),
      ('🤗', 'حضن hug'),
      ('🫡', 'تحية salute'),
      ('😴', 'نوم sleep'),
      ('🤤', 'لعاب drool'),
      ('😪', 'نعسان sleepy'),
      ('😵', 'دايخ dizzy'),
      ('🤐', 'ساكت zip'),
      ('🥴', 'دوخة woozy'),
      ('🤢', 'غثيان nauseated'),
      ('🤮', 'ترجيع vomit'),
      ('🤧', 'عطسة sneeze'),
      ('😷', 'كمامة mask'),
      ('🤒', 'حرارة sick'),
      ('🤕', 'إصابة hurt'),
    ],
  ),
  EmojiCategory(
    name: 'اليدين',
    icon: Icons.back_hand_outlined,
    entries: <(String, String)>[
      ('👍', 'تمام موافق like thumbs up'),
      ('👎', 'رفض dislike'),
      ('👌', 'تمام ok'),
      ('🤌', 'إيد مضمومة pinch'),
      ('✌️', 'نصر victory'),
      ('🤞', 'حظ luck'),
      ('🤟', 'حب love you'),
      ('🤘', 'روك rock'),
      ('🤙', 'اتصل call me'),
      ('👈', 'سهم شمال point'),
      ('👉', 'سهم يمين point'),
      ('👆', 'سهم فوق point'),
      ('👇', 'سهم تحت point'),
      ('☝️', 'واحد finger'),
      ('👋', 'تحية باي wave'),
      ('🤚', 'إيد مرفوعة hand'),
      ('🖐️', 'إيد مفتوحة hand'),
      ('✋', 'إيد توقف stop'),
      ('🖖', 'فولكان vulcan'),
      ('👏', 'تصفيق clap'),
      ('🙌', 'رفع إيدين raise'),
      ('🤝', 'اتفاق handshake'),
      ('🙏', 'شكرا دعاء pray'),
      ('💪', 'قوة عضل strong'),
      ('🫶', 'قلب بإيدين heart hands'),
      ('👊', 'لكمة fist'),
      ('✊', 'قبضة fist'),
      ('🤛', 'لكمة يسار fist'),
      ('🤜', 'لكمة يمين fist'),
      ('🫰', 'قلب صغير finger heart'),
      ('🤌', 'إيد pinched'),
      ('🖕', 'إصبع وسط middle'),
    ],
  ),
  EmojiCategory(
    name: 'القلوب',
    icon: Icons.favorite_border,
    entries: <(String, String)>[
      ('❤️', 'قلب أحمر love heart'),
      ('🧡', 'قلب برتقالي heart'),
      ('💛', 'قلب أصفر heart'),
      ('💚', 'قلب أخضر heart'),
      ('💙', 'قلب أزرق heart'),
      ('💜', 'قلب بنفسجي heart'),
      ('🖤', 'قلب أسود heart'),
      ('🤍', 'قلب أبيض heart'),
      ('🤎', 'قلب بني heart'),
      ('💔', 'قلب مكسور heartbreak'),
      ('❤️‍🔥', 'قلب نار love fire'),
      ('💕', 'قلبين hearts'),
      ('💞', 'قلوب بتلف hearts'),
      ('💓', 'قلب بينبض heartbeat'),
      ('💗', 'قلب بيكبر heart'),
      ('💖', 'قلب لامع sparkle'),
      ('💘', 'قلب وسهم cupid'),
      ('💝', 'قلب هدية gift heart'),
      ('💟', 'قلب زخرفة heart'),
      ('✨', 'لمعة sparkles'),
      ('⭐', 'نجمة star'),
      ('🌟', 'نجمة لامعة star'),
      ('🔥', 'نار fire'),
      ('💯', 'مية hundred'),
      ('🎉', 'حفلة احتفال party'),
      ('🎊', 'احتفال confetti'),
      ('🌹', 'وردة rose'),
      ('💐', 'بوكيه bouquet'),
    ],
  ),
  EmojiCategory(
    name: 'الحيوانات',
    icon: Icons.pets,
    entries: <(String, String)>[
      ('🐶', 'كلب dog'),
      ('🐱', 'قطة cat'),
      ('🐭', 'فار mouse'),
      ('🐹', 'هامستر hamster'),
      ('🐰', 'أرنب rabbit'),
      ('🦊', 'تعلب fox'),
      ('🐻', 'دب bear'),
      ('🐼', 'باندا panda'),
      ('🐨', 'كوالا koala'),
      ('🐯', 'نمر tiger'),
      ('🦁', 'أسد lion'),
      ('🐮', 'بقرة cow'),
      ('🐷', 'خنزير pig'),
      ('🐸', 'ضفدع frog'),
      ('🐵', 'قرد monkey'),
      ('🐔', 'فرخة chicken'),
      ('🐧', 'بطريق penguin'),
      ('🐦', 'عصفور bird'),
      ('🦅', 'نسر eagle'),
      ('🦆', 'بطة duck'),
      ('🦉', 'بومة owl'),
      ('🐺', 'ذيب wolf'),
      ('🐗', 'خنزير بري boar'),
      ('🐴', 'حصان horse'),
      ('🦄', 'يونيكورن unicorn'),
      ('🐝', 'نحلة bee'),
      ('🦋', 'فراشة butterfly'),
      ('🐢', 'سلحفاة turtle'),
      ('🐍', 'تعبان snake'),
      ('🐙', 'أخطبوط octopus'),
      ('🐬', 'دولفين dolphin'),
      ('🐳', 'حوت whale'),
      ('🐟', 'سمكة fish'),
      ('🦈', 'قرش shark'),
      ('🐊', 'تمساح crocodile'),
    ],
  ),
  EmojiCategory(
    name: 'الأكل',
    icon: Icons.local_cafe_outlined,
    entries: <(String, String)>[
      ('🍎', 'تفاح apple'),
      ('🍌', 'موز banana'),
      ('🍉', 'بطيخ watermelon'),
      ('🍇', 'عنب grapes'),
      ('🍓', 'فراولة strawberry'),
      ('🍊', 'برتقان orange'),
      ('🍋', 'ليمون lemon'),
      ('🍍', 'أناناس pineapple'),
      ('🥭', 'مانجة mango'),
      ('🍑', 'خوخ peach'),
      ('🍒', 'كرز cherry'),
      ('🥝', 'كيوي kiwi'),
      ('🍅', 'طماطم tomato'),
      ('🥑', 'أفوكادو avocado'),
      ('🥔', 'بطاطس potato'),
      ('🍞', 'عيش bread'),
      ('🧀', 'جبنة cheese'),
      ('🍗', 'فراخ chicken'),
      ('🍖', 'لحمة meat'),
      ('🍔', 'برجر burger'),
      ('🍟', 'بطاطس مقلية fries'),
      ('🍕', 'بيتزا pizza'),
      ('🌮', 'تاكو taco'),
      ('🍣', 'سوشي sushi'),
      ('🍜', 'نودلز noodles'),
      ('🍚', 'رز rice'),
      ('🍩', 'دونات donut'),
      ('🍰', 'تورتة cake'),
      ('🍫', 'شوكولاتة chocolate'),
      ('🍬', 'بونبون candy'),
      ('☕', 'قهوة coffee'),
      ('🍵', 'شاي tea'),
      ('🥤', 'مشروب drink'),
      ('💧', 'مياه water'),
      ('🍽️', 'أكل plate'),
    ],
  ),
  EmojiCategory(
    name: 'الأنشطة',
    icon: Icons.sports_soccer,
    entries: <(String, String)>[
      ('⚽', 'كورة قدم football'),
      ('🏀', 'باسكت basketball'),
      ('🏈', 'فوتبول أمريكاني football'),
      ('⚾', 'بيسبول baseball'),
      ('🎾', 'تنس tennis'),
      ('🏐', 'طايرة volleyball'),
      ('🏓', 'بينج بونج ping pong'),
      ('🏸', 'ريشة badminton'),
      ('🥊', 'بوكس boxing'),
      ('🏋️', 'حديد gym'),
      ('🚴', 'عجلة bike'),
      ('🏃', 'جري run'),
      ('🏊', 'سباحة swim'),
      ('🧘', 'يوجا yoga'),
      ('🎮', 'ألعاب game'),
      ('🎲', 'زهر dice'),
      ('🎯', 'هدف target'),
      ('🎸', 'جيتار guitar'),
      ('🎹', 'بيانو piano'),
      ('🎤', 'مايك mic'),
      ('🎧', 'هيدفون headphones'),
      ('🎵', 'موسيقى music'),
      ('🎬', 'فيلم movie'),
      ('📷', 'كاميرا camera'),
      ('📚', 'كتب books'),
      ('✍️', 'كتابة write'),
      ('🎨', 'رسم art'),
      ('🏆', 'كأس trophy'),
      ('🥇', 'ميدالية ذهب gold'),
      ('🎓', 'تخرج graduation'),
    ],
  ),
  EmojiCategory(
    name: 'السفر',
    icon: Icons.flight_takeoff,
    entries: <(String, String)>[
      ('🚗', 'عربية car'),
      ('🚕', 'تاكسي taxi'),
      ('🚌', 'أتوبيس bus'),
      ('🚑', 'إسعاف ambulance'),
      ('🚒', 'مطافي fire'),
      ('🚓', 'شرطة police'),
      ('🚲', 'عجلة bicycle'),
      ('🛵', 'موتوسيكل scooter'),
      ('🏍️', 'موتوسيكل motorcycle'),
      ('✈️', 'طيارة plane'),
      ('🚀', 'صاروخ rocket'),
      ('🚁', 'هليكوبتر helicopter'),
      ('⛵', 'مركب sailboat'),
      ('🚢', 'سفينة ship'),
      ('🚂', 'قطر train'),
      ('🗺️', 'خريطة map'),
      ('🧭', 'بوصلة compass'),
      ('🏝️', 'جزيرة island'),
      ('🏖️', 'بحر beach'),
      ('🏔️', 'جبل mountain'),
      ('🏕️', 'كامب camping'),
      ('🌍', 'الأرض earth'),
      ('🌙', 'قمر moon'),
      ('☀️', 'شمس sun'),
      ('🌈', 'قوس قزح rainbow'),
      ('🌧️', 'مطر rain'),
      ('❄️', 'تلج snow'),
      ('🌊', 'موج wave'),
      ('🏠', 'بيت house'),
      ('🏢', 'عمارة building'),
    ],
  ),
  EmojiCategory(
    name: 'الأشياء',
    icon: Icons.lightbulb_outline,
    entries: <(String, String)>[
      ('📱', 'موبايل phone'),
      ('💻', 'لابتوب laptop'),
      ('⌨️', 'كيبورد keyboard'),
      ('🖥️', 'شاشة desktop'),
      ('🖨️', 'طابعة printer'),
      ('💡', 'لمبة idea'),
      ('🔌', 'فيشة plug'),
      ('🔋', 'بطارية battery'),
      ('💰', 'فلوس money'),
      ('💳', 'كارت card'),
      ('💎', 'ألماظ diamond'),
      ('🔑', 'مفتاح key'),
      ('🔒', 'قفل lock'),
      ('📦', 'كرتونة box'),
      ('📝', 'ورقة note'),
      ('📅', 'تقويم calendar'),
      ('⏰', 'منبه alarm'),
      ('⌛', 'ساعة رملية hourglass'),
      ('🎁', 'هدية gift'),
      ('🛒', 'عربية سوبر cart'),
      ('💊', 'دوا pill'),
      ('🩺', 'سماعة دكتور stethoscope'),
      ('🔧', 'مفتاح صيانة wrench'),
      ('🔨', 'شاكوش hammer'),
      ('🧹', 'مكنسة broom'),
      ('🧺', 'سلة basket'),
      ('🪑', 'كرسي chair'),
      ('🛏️', 'سرير bed'),
      ('🚪', 'باب door'),
      ('🪟', 'شباك window'),
    ],
  ),
  EmojiCategory(
    name: 'الرموز',
    icon: Icons.tag,
    entries: <(String, String)>[
      ('✅', 'صح تمام check'),
      ('❌', 'غلط خطأ wrong'),
      ('❗', 'تعجب exclamation'),
      ('❓', 'سؤال question'),
      ('⚠️', 'تحذير warning'),
      ('♻️', 'إعادة تدوير recycle'),
      ('🔴', 'أحمر red'),
      ('🟢', 'أخضر green'),
      ('🔵', 'أزرق blue'),
      ('⚫', 'أسود black'),
      ('⚪', 'أبيض white'),
      ('🔺', 'مثلث triangle'),
      ('▶️', 'تشغيل play'),
      ('⏸️', 'توقف pause'),
      ('⏹️', 'إيقاف stop'),
      ('⏭️', 'تالي next'),
      ('🆗', 'تمام ok'),
      ('🆕', 'جديد new'),
      ('🔔', 'جرس bell'),
      ('🔕', 'جرس مكتوم mute'),
      ('💤', 'نوم zzz'),
      ('💬', 'كلام speech'),
      ('📢', 'إعلان announce'),
      ('📌', 'دبوس pin'),
      ('➡️', 'سهم يمين arrow'),
      ('⬅️', 'سهم شمال arrow'),
      ('⬆️', 'سهم فوق arrow'),
      ('⬇️', 'سهم تحت arrow'),
      ('🔁', 'تكرار repeat'),
      ('➕', 'زائد plus'),
      ('➖', 'ناقص minus'),
      ('✖️', 'ضرب multiply'),
      ('©️', 'حقوق copyright'),
      ('®️', 'علامة مسجلة registered'),
      ('™️', 'علامة تجارية trademark'),
    ],
  ),
];

/// اسم قسم «الأخيرة» في الشريط والقايمة.
const String recentLabel = 'الأخيرة';

/// مفتاح الإيموجي الأخيرة.
const String recentEmojisKey = 'recent_emojis_v1';

/// كم إيموجي بنحفظ من الأخيرة.
const int recentEmojisMax = 24;

/// لوحة الإيموجي: بحث + الأخيرة + أقسام + شريط أقسام تحت.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({
    super.key,
    required this.onPick,
    this.searchQuery = '',
  });

  /// الإيموجي اللي المستخدم دوس عليه.
  final ValueChanged<String> onPick;

  /// نص البحث اللي جاي من صف البحث فوق اللوحة (لو موجود).
  final String searchQuery;

  /// ارتفاع شريط الأقسام تحت.
  static const double barHeight = 48;

  /// عنوان القسم ١٣sp.
  static const double labelSize = 13;

  /// حجم الإيموجي في الشبكة.
  static const double emojiSize = 26;

  /// عدد الإيموجي في السطر.
  static const int columns = 8;

  @override
  State<EmojiPanel> createState() => EmojiPanelState();
}

class EmojiPanelState extends State<EmojiPanel> {
  List<String> _recent = const <String>[];

  /// قسم مختار من الشريط تحت (فاضي = كل الأقسام).
  String _filter = '';

  /// القسم اللي الشريط بيلوّنه دلوقتي — بيتحرك مع السكرول، وبيفضل
  /// متزامن مع اللي المستخدم شايفه (كان الشريط بيلوّن القلب والقسم
  /// المعروض «الوجوه»).
  String _selected = emojiCategories.first.name;

  /// مفتاح لكل قسم عشان نعرف مين أول واحد ظاهر مع السكرول.
  final Map<String, GlobalKey> _sectionKeys = <String, GlobalKey>{};

  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadRecent();
    _scroll.addListener(_trackVisibleSection);
  }

  @override
  void dispose() {
    _scroll.removeListener(_trackVisibleSection);
    _scroll.dispose();
    super.dispose();
  }

  /// أعلى قايمة الأقسام على الشاشة.
  final GlobalKey _listKey = GlobalKey();

  /// بيحدّث القسم الملوّن في الشريط على آخر قسم بدايته فوق حرف اللوحة.
  void _trackVisibleSection() {
    if (!mounted || _filter.isNotEmpty) return;
    final BuildContext? listCtx = _listKey.currentContext;
    if (listCtx == null) return;
    final double listTop =
        (listCtx.findRenderObject()! as RenderBox).localToGlobal(Offset.zero).dy;
    String current = emojiCategories.first.name;
    for (final EmojiCategory category in emojiCategories) {
      final BuildContext? ctx = _sectionKeys[category.name]?.currentContext;
      if (ctx == null) continue;
      final double top =
          (ctx.findRenderObject()! as RenderBox).localToGlobal(Offset.zero).dy;
      if (top - listTop <= 8) current = category.name;
    }
    if (current != _selected) setState(() => _selected = current);
  }

  Future<void> _loadRecent() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _recent = prefs.getStringList(recentEmojisKey) ?? const <String>[];
    });
  }

  /// بيحفظ الإيموجي في «الأخيرة» ويسلّمه للمحادثة.
  Future<void> _pick(String emoji) async {
    widget.onPick(emoji);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> next = <String>[
      emoji,
      ..._recent.where((String e) => e != emoji),
    ].take(recentEmojisMax).toList();
    await prefs.setStringList(recentEmojisKey, next);
    if (mounted) setState(() => _recent = next);
  }

  @override
  Widget build(BuildContext context) {
    final String q = widget.searchQuery.trim().toLowerCase();
    final List<Widget> children = <Widget>[];
    final bool showRecent =
        (q.isEmpty && _filter.isEmpty && _recent.isNotEmpty) ||
            _filter == recentLabel;
    if (showRecent && _recent.isNotEmpty) {
      children.add(_label(recentLabel));
      children.add(_grid(_recent));
    }
    for (final EmojiCategory category in emojiCategories) {
      if (_filter == recentLabel) continue;
      if (_filter.isNotEmpty && category.name != _filter) continue;
      final List<String> shown = <String>[
        for (final (String emoji, String keys) in category.entries)
          if (q.isEmpty || keys.contains(q) || emoji.contains(q)) emoji,
      ];
      if (shown.isEmpty) continue;
      children.add(_label(category.name));
      children.add(_grid(shown));
    }
    if (children.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u24, vertical: Space.u40),
        child: Text(
          'مفيش إيموجي بالاسم ده',
          textAlign: TextAlign.center,
          style: context.typography.subtitle
              .copyWith(color: context.colors.textSecondary),
        ),
      ));
    }
    return Column(
      key: _listKey,
      children: <Widget>[
        Expanded(
          child: ListView(
            key: const ValueKey<String>('emoji_panel_list'),
            controller: _scroll,
            padding: const EdgeInsetsDirectional.only(
              start: Space.u12,
              end: Space.u12,
              bottom: Space.u8,
            ),
            children: children,
          ),
        ),
        _categoryBar(),
      ],
    );
  }

  Widget _label(String text) {
    return Padding(
      key: _sectionKeys.putIfAbsent(text, () => GlobalKey()),
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u4, Space.u8, Space.u4, Space.u4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          text,
          style: TextStyle(
            fontSize: EmojiPanel.labelSize,
            height: 1.2,
            color: context.colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _grid(List<String> emojis) {
    return GridView.count(
      crossAxisCount: EmojiPanel.columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: <Widget>[
        for (final String emoji in emojis)
          InkWell(
            key: ValueKey<String>('emoji_$emoji'),
            onTap: () => _pick(emoji),
            child: Center(
              child: Text(
                emoji,
                style: const TextStyle(
                  fontSize: EmojiPanel.emojiSize,
                  // الخطوط دي مش موجودة في التطبيق: أندرويد وiOS بيرسموا
                  // الإيموجي من خط النظام. السطر ده بيدي المحرك ترتيب
                  // احتياطي معروف (وبيخلّي رندر التستات يعرض إيموجي بدل
                  // مربعات فاضية لو الخط مسجّل).
                  fontFamilyFallback: <String>[
                    'Noto Color Emoji',
                    'NotoColorEmoji',
                    'TwemojiMozilla',
                    'Apple Color Emoji',
                    'Segoe UI Emoji',
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// شريط الأقسام تحت — ٤٨dp، والأيقونة المليانة هي القسم المعروض
  /// بالظبط (أبيض)، والباقي رمادي. مفيش أزرق في الشريط زي المرجع.
  Widget _categoryBar() {
    return Container(
      key: const ValueKey<String>('emoji_category_bar'),
      height: EmojiPanel.barHeight,
      decoration: BoxDecoration(
        color: context.colors.card,
        border: Border(
          top: BorderSide(color: context.colors.border, width: 1),
        ),
      ),
      child: Row(
        children: <Widget>[
          for (final EmojiCategory category in emojiCategories)
            Expanded(
              child: _barButton(
                key: ValueKey<String>('emoji_cat_${category.name}'),
                icon: category.icon,
                tooltip: category.name,
                // مع فلتر: القسم المفلتر نفسه. من غير فلتر: القسم اللي
                // بدايته فوق في السكرول.
                selected: _filter.isNotEmpty
                    ? _filter == category.name
                    : _selected == category.name,
                onTap: () => _jumpTo(category),
              ),
            ),
          // «الأخيرة» في آخر الشريط على الشمال، زي المرجع (ساعة).
          Expanded(
            child: _barButton(
              key: const ValueKey<String>('emoji_cat_الأخيرة'),
              icon: Icons.access_time,
              tooltip: 'الأخيرة',
              selected: _filter == recentLabel,
              onTap: () => setState(() {
                _filter = _filter == recentLabel ? '' : recentLabel;
                _selected = emojiCategories.first.name;
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: Icon(
        icon,
        size: Sizes.iconMd,
        color: selected ? context.colors.textPrimary : context.colors.textSecondary,
      ),
    );
  }

  /// ضغطة على قسم في الشريط تحت: بتعرض القسم لوحده، وضغطة تانية بترجّع
  /// كل الأقسام. الفلترة بالاسم مش بالقفز لموضع — المواضع بتتغيّر مع
  /// البحث وحجم الخط، والاسم ثابت.
  void _jumpTo(EmojiCategory category) {
    setState(() {
      _filter = _filter == category.name ? '' : category.name;
    });
  }
}

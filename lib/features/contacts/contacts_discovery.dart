import '../../data/chat_repository.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../../data/contacts_refresh.dart';
import 'contacts_store.dart';

/// نتيجة اكتشاف «مين من أصحابي عنده حساب».
class ContactsDiscoveryResult {
  const ContactsDiscoveryResult({
    this.matches = const <ContactMatch>[],
    this.denied = false,
    this.failed = false,
    this.fromCache = false,
  });

  final List<ContactMatch> matches;

  /// إذن التليفونات مرفوض — الشاشة بتعرض حوار الإعدادات بدل ما تفترض إن
  /// الدفتر فاضي.
  final bool denied;

  /// المطابقة فشلت (شبكة أو حد معدل). اللي في [matches] هو آخر نتيجة
  /// محفوظة، والفشل لازم يتقال للمستخدم بدل ما يتبلع.
  final bool failed;

  /// النتيجة من المحفوظ مش من نداء جديد.
  final bool fromCache;
}

/// مسار واحد لاكتشاف الأصحاب.
///
/// **قبل كده** كل شاشة كانت بتعمل المسار بنفسها: تقرا دفتر الجهاز، تحسب
/// البصمات، تبعت للسيرفر — كل مرة. **دلوقتي** المسار واحد:
///
/// ١. النتيجة المحفوظة أول: لو لسه فاضل من آخر مطابقة أقل من
///    [ContactsRefresh.window]، بنرجّعها من غير أي قراءة ولا نداء.
/// ٢. لو لازم مطابقة: الأسماء من دفتر التطبيق المحفوظ (من غير إذن ومن غير
///    قراءة الجهاز)، ودفتر الجهاز بس لو المحفوظ فاضي.
/// ٣. النتيجة بتتحفظ، فوقت الفتح الجاي بيبقى صفر نداء.
///
/// الفشل ما بيرميش استثناء: بيرجع [ContactsDiscoveryResult.failed] مع آخر
/// نتيجة محفوظة، فالشاشة بتفضل شغالة وبتقول للمستخدم إن التحديث ما حصلش.
class ContactsDiscovery {
  ContactsDiscovery({
    ContactsStore? store,
    ContactsRefresh? refresh,
    Future<ContactsReadResult> Function()? device,
  })  : _store = store ?? ContactsStore.instance,
        _refresh = refresh ?? ContactsRefresh.instance,
        _device = device;

  static final ContactsDiscovery instance = ContactsDiscovery();

  final ContactsStore _store;
  final ContactsRefresh _refresh;

  /// قارئ دفتر الجهاز — بيتحقن في التست بدل البلجن.
  final Future<ContactsReadResult> Function()? _device;

  /// آخر نتيجة رجعت من [run] — الرقم بيتحل منها من غير قراءة تانية.
  List<ContactMatch> _lastMatches = const <ContactMatch>[];

  Future<ContactsDiscoveryResult> run({
    required ChatRepository repo,
    required String? uid,
    bool force = false,
  }) async {
    Map<String, ContactMatch> cached = <String, ContactMatch>{};
    try {
      cached = await _refresh.cachedMatches(uid);
      _lastMatches = cached.values.toList();
    } on Object catch (_) {
      // مفيش محفوظ مقروء: بنكمل كمطابقة أولى.
    }

    final DateTime? last = await _refresh.lastMatchedAt();
    final bool due = force ||
        last == null ||
        DateTime.now().difference(last) >= ContactsRefresh.window;

    // لسه جوّه النافذة: مفيش قراءة دفتر ولا نداء سيرفر. الأسماء بتتجاب من
    // الدفتر المحفوظ لو موجود (قراءة محلية رخيصة) عشان سطر الوصف يفضل زي
    // ما هو.
    if (!due && cached.isNotEmpty) {
      return ContactsDiscoveryResult(
        matches: _withNames(cached, await _bookNames(), keepUnknown: true),
        fromCache: true,
      );
    }

    final ({Map<String, String> names, bool denied}) names = await _names();
    if (names.denied) return const ContactsDiscoveryResult(denied: true);
    if (names.names.isEmpty) return const ContactsDiscoveryResult();

    try {
      final List<ContactMatch> found =
          await repo.matchContacts(names.names.keys.toList());
      final Map<String, ContactMatch> byHash = <String, ContactMatch>{
        for (final ContactMatch match in found)
          if (match.hash != null && names.names.containsKey(match.hash))
            match.hash!: match,
      };
      await _refresh.saveMatches(uid, byHash);
      _lastMatches = byHash.values.toList();
      await _refresh.markMatched();
      return ContactsDiscoveryResult(
          matches: _withNames(byHash, names.names));
    } on Object catch (_) {
      // المطابقة فشلت. اللي عندنا من آخر مرة بيفضل معروض، والفشل بيتقال.
      return ContactsDiscoveryResult(
        matches: _withNames(cached, names.names),
        failed: true,
      );
    }
  }

  /// رقم التليفون لصاحب [uid] **لو** هو مطابق من دفتر الجهاز في الجلسة
  /// الحالية. الرقم بيتقرا من الذاكرة اللي [ContactMatchService] بيملاها
  /// وقت قراءة الدفتر — مفيش قراءة جديدة ومفيش تخزين.
  ///
  /// لو الجلسة لسه ما قرأتش الدفتر، بنقراه مرة واحدة **بس لو المستخدم
  /// وافق على الأصحاب قبل كده** — عشان ما نفتحش حوار إذن من صفحة جهة
  /// الاتصال.
  Future<String?> phoneForUser(String uid) async {
    if (uid.isEmpty) return null;
    String? find() {
      for (final ContactMatch match in _lastMatches) {
        if (match.userId != uid) continue;
        final String? phone = ContactMatchService.phoneForHash(match.hash);
        if (phone != null && phone.trim().isNotEmpty) return phone.trim();
      }
      return null;
    }

    try {
      final Map<String, ContactMatch> cached = await _refresh.cachedMatches(uid);
      for (final MapEntry<String, ContactMatch> entry in cached.entries) {
        if (entry.value.userId != uid) continue;
        final String? phone = ContactMatchService.phoneForHash(entry.key);
        if (phone != null && phone.trim().isNotEmpty) return phone.trim();
      }
      final String? local = find();
      if (local != null) return local;
      if (ContactMatchService.hasSessionPhones) return null;
      if (!await ContactsConsent.isEnabled()) return null;
      final ContactsReadResult read =
          await (_device ?? ContactMatchService.instance.readContacts)();
      if (read.denied) return null;
      for (final MapEntry<String, ContactMatch> entry in cached.entries) {
        if (entry.value.userId != uid) continue;
        final String? phone = ContactMatchService.phoneForHash(entry.key);
        if (phone != null && phone.trim().isNotEmpty) return phone.trim();
      }
    } catch (_) {
      // مفيش دفتر (ويب) أو الإذن مقفول: مفيش رقم، والصف مش بيترسم.
    }
    return null;
  }

  /// الأسماء من دفتر التطبيق المحفوظ؛ ولو فاضي، من دفتر الجهاز.
  Future<({Map<String, String> names, bool denied})> _names() async {
    final Map<String, String> fromBook = await _bookNames();
    if (fromBook.isNotEmpty) return (names: fromBook, denied: false);
    try {
      final ContactsReadResult read =
          await (_device ?? ContactMatchService.instance.readContacts)();
      return (names: read.names, denied: read.denied);
    } on Object catch (_) {
      // البلجن مش متاح (اختبار أو منصة مش مدعومة): مفيش أسماء نطابقها.
      return (names: <String, String>{}, denied: false);
    }
  }

  /// بصمة → الاسم من دفتر التطبيق. من غير إذن ومن غير قراءة الجهاز.
  Future<Map<String, String>> _bookNames() async {
    final Map<String, String> names = <String, String>{};
    try {
      for (final AppContact contact in await _store.load()) {
        final String? hash = ContactMatchService.hashPhone(contact.phone);
        if (hash != null) names.putIfAbsent(hash, () => contact.name);
      }
    } on Object catch (_) {
      // دفتر التطبيق مش مقروء: بنرجع فاضي وبنكمّل على دفتر الجهاز.
    }
    return names;
  }

  /// بيرجّع النتايج بالأسماء. [keepUnknown] معناها خلّي المطابقة اللي
  /// ملهاش اسم في الدفتر (نتيجة محفوظة من قبل ما الجهة تتشال مثلًا).
  List<ContactMatch> _withNames(
    Map<String, ContactMatch> matches,
    Map<String, String> names, {
    bool keepUnknown = false,
  }) {
    final List<ContactMatch> out = <ContactMatch>[];
    for (final MapEntry<String, ContactMatch> entry in matches.entries) {
      final bool known = names.containsKey(entry.key);
      if (!known && !keepUnknown) continue;
      out.add(ContactMatch(
        userId: entry.value.userId,
        username: entry.value.username,
        displayName: entry.value.displayName,
        contactName: names[entry.key] ?? '',
        hash: entry.key,
      ));
    }
    return out;
  }
}

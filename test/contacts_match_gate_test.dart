import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/data/contacts_refresh.dart';
import 'package:messenger/features/contacts/contacts_discovery.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// ريبو بيرجّع مطابقة واحدة معروفة وبيعدّ النداءات.
class _MatchingRepo extends FakeRepository {
  _MatchingRepo(this.matches);

  final List<ContactMatch> matches;

  @override
  Future<List<ContactMatch>> matchContacts(List<String> hashes) async {
    calls.add('matchContacts');
    return matches.where((ContactMatch m) => hashes.contains(m.hash)).toList();
  }
}

/// ريبو بيرمي زي حد المعدل أو الشبكة الواقعة.
class _FailingRepo extends FakeRepository {
  @override
  Future<List<ContactMatch>> matchContacts(List<String> hashes) async {
    calls.add('matchContacts');
    throw StateError('too many requests');
  }
}

int _matchCalls(FakeRepository repo) =>
    repo.calls.where((String c) => c == 'matchContacts').length;

Future<ContactsStore> _book() async {
  final ContactsStore store = ContactsStore();
  await store.add(
      const AppContact(id: 'a', name: 'سارة', phone: '+201000000001'));
  return store;
}

ContactsDiscovery _discovery(ContactsStore store) => ContactsDiscovery(
      store: store,
      refresh: ContactsRefresh(),
      device: () async =>
          const ContactsReadResult(names: <String, String>{}, denied: false),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('فتحين ورا بعض = مطابقة واحدة على السيرفر', () async {
    final ContactsStore store = await _book();
    final String hash = ContactMatchService.hashPhone('+201000000001')!;
    final _MatchingRepo repo = _MatchingRepo(<ContactMatch>[
      ContactMatch(
          userId: 'u2',
          username: 'sara',
          displayName: 'سارة',
          contactName: '',
          hash: hash),
    ]);
    final ContactsDiscovery discovery = _discovery(store);

    final ContactsDiscoveryResult first =
        await discovery.run(repo: repo, uid: 'u1');
    expect(first.fromCache, isFalse);
    expect(first.matches.single.userId, 'u2');
    expect(first.matches.single.contactName, 'سارة');

    final ContactsDiscoveryResult second =
        await discovery.run(repo: repo, uid: 'u1');
    expect(second.fromCache, isTrue, reason: 'جوّه الـ٢٤ ساعة: من المحفوظ');
    expect(second.matches.single.userId, 'u2');
    expect(second.matches.single.contactName, 'سارة',
        reason: 'الاسم بيتجاب من الدفتر المحفوظ مش من الجهاز');
    expect(_matchCalls(repo), 1, reason: 'نداء واحد مش اتنين');
  });

  test('«حدّث» بيتخطى بوابة الـ٢٤ ساعة', () async {
    final ContactsStore store = await _book();
    final String hash = ContactMatchService.hashPhone('+201000000001')!;
    final _MatchingRepo repo = _MatchingRepo(<ContactMatch>[
      ContactMatch(
          userId: 'u2',
          username: 'sara',
          displayName: 'سارة',
          contactName: '',
          hash: hash),
    ]);
    final ContactsDiscovery discovery = _discovery(store);

    await discovery.run(repo: repo, uid: 'u1');
    final ContactsDiscoveryResult forced =
        await discovery.run(repo: repo, uid: 'u1', force: true);
    expect(forced.fromCache, isFalse);
    expect(_matchCalls(repo), 2);
  });

  test('فشل المطابقة بيتقال والنتيجة القديمة بتفضل معروضة', () async {
    final ContactsStore store = await _book();
    final String hash = ContactMatchService.hashPhone('+201000000001')!;
    final ContactsDiscovery discovery = _discovery(store);

    await discovery.run(
      repo: _MatchingRepo(<ContactMatch>[
        ContactMatch(
            userId: 'u2',
            username: 'sara',
            displayName: 'سارة',
            contactName: '',
            hash: hash),
      ]),
      uid: 'u1',
    );

    final ContactsDiscoveryResult failed = await discovery.run(
        repo: _FailingRepo(), uid: 'u1', force: true);
    expect(failed.failed, isTrue);
    expect(failed.matches.single.userId, 'u2',
        reason: 'الشاشة ما تفضاش لما الشبكة تقع');
  });

  test('حساب تاني على نفس الجهاز بيعمل مطابقته بنفسه', () async {
    final ContactsStore store = await _book();
    final _MatchingRepo repo = _MatchingRepo(const <ContactMatch>[]);
    final ContactsDiscovery discovery = _discovery(store);

    await discovery.run(repo: repo, uid: 'u1');
    await discovery.run(repo: repo, uid: 'u2');
    expect(_matchCalls(repo), 2, reason: 'كاش كل حساب لوحده');
  });

  test('الدفتر المحفوظ بيتقرا من غير إذن ومن غير قراءة الجهاز', () async {
    final ContactsStore store = await _book();
    final _MatchingRepo repo = _MatchingRepo(const <ContactMatch>[]);
    bool deviceRead = false;
    final ContactsDiscovery discovery = ContactsDiscovery(
      store: store,
      refresh: ContactsRefresh(),
      device: () async {
        deviceRead = true;
        return const ContactsReadResult(names: <String, String>{}, denied: false);
      },
    );

    await discovery.run(repo: repo, uid: 'u1');
    expect(deviceRead, isFalse);
  });
}

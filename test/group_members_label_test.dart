import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';

void main() {
  test('عدد أعضاء الجروب بالعربي', () {
    expect(groupMembersLabel(1), 'عضو واحد');
    expect(groupMembersLabel(2), 'عضوان');
    expect(groupMembersLabel(3), '٣ أعضاء');
    expect(groupMembersLabel(10), '١٠ أعضاء');
    expect(groupMembersLabel(11), '١١ عضو');
    expect(groupMembersLabel(100), '١٠٠ عضو');
  });
}

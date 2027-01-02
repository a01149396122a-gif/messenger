import '../../domain/models/chat_summary.dart';

/// هل العملية الإدارية على العضو اتطبّقت فعلًا على السيرفر؟
///
/// `remove_chat_member` و`set_member_role` بيرجعوا **من غير خطأ حتى لو مفيش
/// صف اتغيّر**: العضو ممكن يكون اتشال من جهاز تاني، أو الدور مبقاش من
/// صلاحيتك. القايمة اللي على الشاشة ساعتها بايتة، فمن غير السؤال ده
/// الشاشة كانت بتقول «تم» لعملية السيرفر رفضها.
///
/// بحتة عن قصد: القرار ده هو اللي بيتست في `member_action_verification_test`
/// من غير واجهة ولا سيرفر.
bool memberActionApplied({
  required String action,
  required String userId,
  required List<ChatMemberInfo> members,
  ChatRole? newRole,
}) {
  if (action == 'remove') {
    return !members.any((ChatMemberInfo m) => m.userId == userId);
  }
  if (newRole == null) return false;
  return members.any(
    (ChatMemberInfo m) => m.userId == userId && m.role == newRole,
  );
}

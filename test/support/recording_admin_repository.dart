import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';

/// ريبو إدارة للتست: بيسجّل النداءات اللي بتهم، وأي دالة تانية بترمي.
///
/// `noSuchMethod` هو اللي بيخلّي الكلاس مش محتاج يكتب الـ٢٠ دالة التانية
/// بمحتويات فاضية — أي استدعاء غير مسجّل هنا بيفشل بصوت عالي بدل ما
/// يعدّي في صمت.
class RecordingAdminRepository implements AdminRepository {
  final List<String> calls = <String>[];

  /// لو `true`، أي محاولة حظر بترمي — لاختبار مسار الفشل.
  bool failBan = false;

  @override
  Future<void> setUserState(
    String userId,
    AdminUserState state, {
    String? reason,
  }) async {
    calls.add('setUserState:$userId:${state.wire}:${reason ?? ''}');
    if (failBan) throw StateError('ban failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

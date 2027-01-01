import 'package:flutter/material.dart';

import '../data/app_settings.dart';
import 'numerals.dart';

/// صيغة «آخر ظهور» وسطر آخر رسالة في القايمة وحجم الملف — كلها من مكان
/// واحد، وكلها بأرقام عربية-هندية عن طريق [Ar] (test/numerals_test.dart
/// بيفشل لو حد كتب رقم لاتيني في نص عربي).
abstract final class Formatters {
  const Formatters._();

  /// آخر ظهور: «متصل الآن» / «منذ ٥ د» / «اليوم ١٠:٢٤» / «أمس ٢١:٠٥» /
  /// «قبل ٣ أيام» / تاريخ كامل بعد شهر.
  static String lastSeen(DateTime? at, {DateTime? now}) {
    if (at == null) return 'آخر ظهور غير معروف';
    final reference = now ?? DateTime.now();
    final local = at.toLocal();
    final diff = reference.difference(local);

    if (diff.inMinutes < 1) return 'متصل الآن';
    if (diff.inMinutes < 60) return 'منذ ${Ar.number(diff.inMinutes)} د';
    if (_sameDay(local, reference)) return 'اليوم ${Ar.clock(local)}';
    if (_sameDay(local, reference.subtract(const Duration(days: 1)))) {
      return 'أمس ${Ar.clock(local)}';
    }
    if (diff.inDays < 30) return 'قبل ${Ar.number(diff.inDays)} أيام';
    return Ar.digits('${local.day}/${local.month}/${local.year}');
  }

  /// مدة صوتية «٠:٠٩» — بتتحسب من الثواني، مش من تاريخ.
  static String voiceLength(Duration length) {
    final total = length.inSeconds < 0 ? 0 : length.inSeconds;
    final minutes = (total ~/ 60).toString().padLeft(2, '0');
    final seconds = (total % 60).toString().padLeft(2, '0');
    return '${Ar.digits(minutes)}:${Ar.digits(seconds)}';
  }

  /// حجم الملف بصيغة مقروءة. البنية نفسها اللي في
  /// [AppSettings.formatBytes] (lib/data/app_settings.dart:169) — بننادي
  /// عليها بدل ما نكتب نسخة تانية.
  static String bytes(int size) => AppSettings.formatBytes(size);

  /// سطر آخر رسالة في قايمة الشاتات.
  ///
  /// الرسالة الصوتية لازم تبان صوتية: أيقونة مايك + «رسالة صوتية (٠:٠٩)».
  /// قبل كده كانت بترجع «.» (نقطة) لو النص فاضي، والقايمة كانت بتبان
  /// كأنها رسايل فاضية.
  static ChatPreview chatPreview({
    required String body,
    ChatPreviewKind kind = ChatPreviewKind.text,
    Duration? voiceLength,
    String? senderName,
  }) {
    final prefix = senderName == null || senderName.isEmpty ? '' : '$senderName: ';
    switch (kind) {
      case ChatPreviewKind.voice:
        final length = voiceLength == null
            ? ''
            : ' (${Formatters.voiceLength(voiceLength)})';
        return ChatPreview(
          icon: Icons.mic,
          text: '$prefixرسالة صوتية$length',
        );
      case ChatPreviewKind.image:
        return ChatPreview(icon: Icons.photo_camera, text: '${prefix}صورة');
      case ChatPreviewKind.video:
        return ChatPreview(icon: Icons.videocam, text: '${prefix}فيديو');
      case ChatPreviewKind.file:
        final name = body.trim();
        return ChatPreview(
          icon: Icons.insert_drive_file,
          text: name.isEmpty ? '${prefix}ملف' : '$prefix$name',
        );
      case ChatPreviewKind.sticker:
        return ChatPreview(icon: Icons.emoji_emotions, text: '${prefix}ملصق');
      case ChatPreviewKind.text:
        final text = body.trim();
        return ChatPreview(
          icon: null,
          text: text.isEmpty ? 'رسالة' : '$prefix$text',
        );
    }
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// نوع آخر رسالة، عشان سطر المعاينة يعرف يرسم أيقونة.
enum ChatPreviewKind { text, voice, image, video, file, sticker }

/// معاينة جاهزة للرسم: أيقونة (اختيارية) ونص.
@immutable
class ChatPreview {
  const ChatPreview({required this.text, this.icon});

  final String text;
  final IconData? icon;
}

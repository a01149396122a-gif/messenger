/// أرقام شيت «الرسايل المختفية» — من `res/layout/0x7f0e0808.xml` وستايل الخيار
/// `0x7f1502ad` في APK واتساب.
abstract final class DisappearingTokens {
  const DisappearingTokens._();

  /// حشو الشيت: `0x7f070fe9` = 24dp.
  static const double sheetPad = 24;

  /// مسافة تحت العنوان: `0x7f070fe5` = 16dp.
  static const double titleGap = 16;

  /// العنوان: `0x7f070592` = 20sp.
  static const double titleSize = 20;

  /// نص الخيار: `0x7f071381` = 16sp، وحشوه فوق/تحت/بداية 16dp (`0x7f07140e`).
  static const double optionSize = 16;
  static const double optionPadV = 4;

  /// الشرح: 16sp + `lineSpacingExtra` 4sp.
  static const double bodySize = 16;
  static const double bodyGapTop = 8;
}

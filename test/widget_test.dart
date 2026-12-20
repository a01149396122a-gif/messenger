import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/theme/design_tokens.dart';

void main() {
  test('design tokens keep the dark palette', () {
    expect(Tokens.canvas, const Color(0xFF000000));
    expect(Tokens.accentCyan, const Color(0xFF00E5FF));
    expect(Tokens.accentCrimson, const Color(0xFFFF1744));
    expect(Tokens.textPrimary, const Color(0xFFF0F6FC));
  });
}

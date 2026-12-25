// عطل: بحث الإعدادات ماكانش بيلاقي «تسجيل الخروج» ولا «اخرج من كل
// الأجهزة»، مع إن الصفوف موجودة في الشاشة — لأن الفلترة كانت بتشتغل على
// `_sections()` بس، وصفوف الخروج مبنية في كارت برّاه.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';

List<Widget> _rows() => <Widget>[
      const SettingsTile(icon: Icons.logout_rounded, title: 'تسجيل الخروج'),
      const SettingsTile(
          icon: Icons.devices_other_outlined, title: 'اخرج من كل الأجهزة'),
      const SettingsTile(icon: Icons.lock_outline_rounded, title: 'الخصوصية'),
    ];

void main() {
  test('«تسجيل» بتلاقي تسجيل الخروج', () {
    final found = filterSettingsRows(_rows(), 'تسجيل');
    expect(found.length, 1);
    expect((found.single as SettingsTile).title, 'تسجيل الخروج');
  });

  test('«خروج» بتلاقي تسجيل الخروج', () {
    final found = filterSettingsRows(_rows(), 'خروج');
    expect(found.length, 1);
    expect((found.single as SettingsTile).title, 'تسجيل الخروج');
  });

  test('«اخرج» بتلاقي اخرج من كل الأجهزة', () {
    final found = filterSettingsRows(_rows(), 'اخرج');
    expect(found.length, 1);
    expect((found.single as SettingsTile).title, 'اخرج من كل الأجهزة');
  });

  test('«الجهاز» بتلاقي صف الخروج من الأجهزة من العنوان الفرعي', () {
    final rows = <Widget>[
      const SettingsTile(
        icon: Icons.devices_other_outlined,
        title: 'اخرج من كل الأجهزة',
        subtitle: 'يقفل حسابك على الجهاز ده وعلى كل جهاز تاني',
      ),
    ];
    expect(filterSettingsRows(rows, 'الجهاز').length, 1);
  });

  test('بحث فاضي بيرجّع كل الصفوف زي ما هي', () {
    expect(filterSettingsRows(_rows(), '   ').length, 3);
  });
}

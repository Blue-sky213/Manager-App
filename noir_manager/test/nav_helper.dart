import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/shell/destinations.dart';

/// เปิดหน้า [p] (รอบ 24: เมนู 5 กลุ่ม): กดกลุ่มที่แถบซ้าย / แถบล่าง → กดชื่อหน้าย่อยที่หัวหน้า (ถ้าไม่ได้อยู่หน้านั้น)
Future<void> openMenu(WidgetTester tester, String p) async {
  final g = groupOf(p).label;
  final side = find.byKey(ValueKey('group-$g'));
  if (side.evaluate().isNotEmpty) {
    await tester.ensureVisible(side); // แถบซ้ายเลื่อนได้บนจอเตี้ย
    await tester.tap(side);
  } else {
    await tester.tap(find.descendant(of: find.byKey(const Key('nav-bar')), matching: find.text(g)));
  }
  await tester.pumpAndSettle();
  final sec = find.byKey(ValueKey('section-$p')).hitTestable();
  if (sec.evaluate().isNotEmpty) {
    await tester.tap(sec.first);
    await tester.pumpAndSettle();
  }
}

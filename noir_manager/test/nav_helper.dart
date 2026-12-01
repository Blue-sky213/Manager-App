import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/shell/destinations.dart';

/// เปิดหน้า [p] (รอบ 24: เมนู 5 กลุ่ม): กดกลุ่มที่แถบซ้าย / แถบล่าง → กดชื่อหน้าย่อย (หัวหน้า หรือคอลัมน์แท็บบนจอกว้าง · รอบ 25)
Future<void> openMenu(WidgetTester tester, String p) async {
  final g = groupOf(p).label;
  final side = find.byKey(ValueKey('group-$g'));
  if (side.evaluate().isNotEmpty) {
    await tester.ensureVisible(side); // แถบซ้ายเลื่อนได้บนจอเตี้ย
    await tester.tap(side);
  } else {
    // รอบ 25: แถบล่างโชว์ชื่อเฉพาะปุ่มที่เลือก → หาปุ่มจากชื่อกลุ่มแทนตัวหนังสือ
    await tester.tap(find.byWidgetPredicate((w) => w is NavigationDestination && w.label == g));
  }
  await tester.pumpAndSettle();
  final sec = find.byKey(ValueKey('section-$p')).hitTestable();
  if (sec.evaluate().isNotEmpty) {
    await tester.tap(sec.first);
    await tester.pumpAndSettle();
  }
}

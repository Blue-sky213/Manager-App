import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/app.dart';
import 'package:noir_manager/calendar/memory_calendar_repository.dart';
import 'package:noir_manager/data/memory_study_repository.dart';

Future<void> _app(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(NoirManagerApp(studyRepository: MemoryStudyRepository.seeded(), calendarRepository: MemoryCalendarRepository()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('คอมจอกว้าง: แถบซ้ายชั้นเดียว · คอลัมน์ หัวข้อ → แท็บ · กดแท็บของหน้าพี่น้องได้เลย', (tester) async {
    await _app(tester, const Size(1600, 900));
    // หน้าวันนี้ ไม่มีแท็บ = ไม่มีคอลัมน์
    expect(find.byKey(const Key('tab-column')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('group-เรียนรู้')));
    await tester.pumpAndSettle();
    // แถบซ้ายไม่มีชื่อหน้าย่อยใต้กลุ่มแล้ว
    expect(find.descendant(of: find.byKey(const ValueKey('group-เรียนรู้')), matching: find.text('สกิล')), findsNothing);
    final col = find.byKey(const Key('tab-column'));
    expect(col, findsOneWidget);
    for (final t in ['section-การเรียน', 'tab-ภาพรวม', 'tab-เกรด', 'section-สกิล', 'tab-แผนผัง', 'tab-รายการ']) {
      expect(find.descendant(of: col, matching: find.byKey(ValueKey(t))), findsOneWidget, reason: t);
    }
    // หัวหน้าไม่โชว์แท็บซ้ำ · ชื่อใหญ่ = แท็บที่เปิด
    expect(find.byKey(const ValueKey('tab-ภาพรวม')), findsOneWidget);
    expect(find.text('เรียนรู้ › การเรียน'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('page-title'))).data, 'ภาพรวม');
    // กดแท็บของ "สกิล" ตรง ๆ → สลับหน้าย่อย + แท็บในครั้งเดียว
    await tester.tap(find.byKey(const ValueKey('tab-รายการ')));
    await tester.pumpAndSettle();
    expect(find.text('เรียนรู้ › สกิล'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('page-title')).hitTestable()).data, 'รายการ');
    await tester.tap(find.byKey(const ValueKey('tab-เกรด')));
    await tester.pumpAndSettle();
    expect(find.text('เรียนรู้ › การเรียน'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('page-title')).hitTestable()).data, 'เกรด');
    expect(tester.takeException(), isNull);
  });

  testWidgets('คอมจอกลาง (900): ไม่มีคอลัมน์ · แท็บอยู่ใต้หัวหน้า', (tester) async {
    await _app(tester, const Size(900, 800));
    await tester.tap(find.byKey(const ValueKey('group-เรียนรู้')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-column')), findsNothing);
    expect(find.byKey(const ValueKey('tab-ตารางเรียน')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('section-สกิล')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('มือถือ (M2): แท็บไม่เลื่อนข้าง อยู่ในจอทุกแท็บ · แถบล่างโชว์ชื่อเฉพาะปุ่มที่เลือก', (tester) async {
    await _app(tester, const Size(360, 740));
    final bar = tester.widget<NavigationBar>(find.byKey(const Key('nav-bar')));
    expect(bar.labelBehavior, NavigationDestinationLabelBehavior.onlyShowSelected);
    await tester.tap(find.byWidgetPredicate((w) => w is NavigationDestination && w.label == 'เรียนรู้'));
    await tester.pumpAndSettle();
    for (final t in ['ภาพรวม', 'รายวิชา', 'แผน 4 ปี', 'ตารางเรียน', 'เกรด']) {
      final r = tester.getRect(find.byKey(ValueKey('tab-$t')));
      expect(r.left, greaterThanOrEqualTo(0), reason: t);
      expect(r.right, lessThanOrEqualTo(360), reason: t);
    }
    expect(find.byKey(const ValueKey('section-สกิล')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

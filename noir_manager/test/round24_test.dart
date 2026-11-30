import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/app.dart';
import 'package:noir_manager/calendar/calendar_models.dart';
import 'package:noir_manager/calendar/memory_calendar_repository.dart';
import 'package:noir_manager/data/memory_study_repository.dart';
import 'package:noir_manager/work/money_calc.dart';
import 'package:noir_manager/work/money_models.dart';
import 'package:noir_manager/work/pay_calc.dart';
import 'package:noir_manager/work/work_schedule.dart';

import 'nav_helper.dart';

MoneyEntry e(int m, int d, MoneyKind k, double a, {String cat = 'อื่น ๆ', String? note}) =>
    MoneyEntry(day: DateTime(2026, m, d), kind: k, amount: a, category: cat, note: note);

void main() {
  test('เงินสะสม = ยอดตั้งต้น + คงเหลือทุกเดือนจนถึงเดือนนั้น · เดือนถัดไปยกยอดมา', () {
    // ตัวเลขจริงจากภาพนัวร์: พ.ย. 10,109 / 6,410 · ธ.ค. 8,156 / 7,688
    final all = [
      e(11, 26, MoneyKind.income, 10109),
      e(11, 30, MoneyKind.expense, 6410),
      e(12, 1, MoneyKind.income, 8156),
      e(12, 10, MoneyKind.expense, 7688),
    ];
    expect(cumulativeBalance(all, DateTime(2026, 11)), 3699);
    expect(cumulativeBalance(all, DateTime(2026, 12)), 3699 + 468);
    expect(cumulativeBalance(all, DateTime(2026, 12), opening: 1000), 1000 + 3699 + 468);
    expect(cumulativeBalance(all, DateTime(2026, 10)), 0);
    expect(daySums(all, DateTime(2026, 11, 30)), (0.0, 6410.0));
  });

  test('หมวดตั้งเอง: อยู่ก่อน "อื่น ๆ" เสมอ · แยกรับ / จ่าย · เก็บแล้วอ่านกลับได้', () {
    const c = CustomCategories(expense: ['ค่าโทรศัพท์'], income: ['ได้คืน']);
    expect(c.all(MoneyKind.expense).last, otherCategory);
    expect(c.all(MoneyKind.expense), contains('ค่าโทรศัพท์'));
    expect(c.all(MoneyKind.income), isNot(contains('ค่าโทรศัพท์')));
    final back = CustomCategories.decode(c.encode());
    expect(back.expense, ['ค่าโทรศัพท์']);
    expect(back.income, ['ได้คืน']);
    expect(CustomCategories.decode('{พัง').expense, isEmpty);
    final moved = e(11, 30, MoneyKind.expense, 1495.86, note: 'ค่าโทรศัพท์').withCategory('ค่าโทรศัพท์', clearNote: true);
    expect(moved.category, 'ค่าโทรศัพท์');
    expect(moved.note, isNull);
    expect(moved.amount, 1495.86);
  });

  test('ปฏิทิน: สถานะงานแต่ละวันจากเข้างาน (ทำแล้ว · กำลังทำ · ขาด · ไม่มีเช็คอิน · แผน)', () {
    const cfg = PayConfig();
    final today = DateTime(2026, 11, 30);
    final ss = [
      WorkSession(day: DateTime(2026, 11, 27), startMin: 480, endMin: 1020),
      WorkSession(day: DateTime(2026, 11, 30), startMin: 480),
    ];
    final m = workMarks(cfg, ss, {DateTime(2026, 11, 26): AbsenceKind.absent}, [
      for (var d = 25; d <= 30; d++) DateTime(2026, 11, d),
      DateTime(2026, 12, 1),
    ], today);
    expect(m[DateTime(2026, 11, 27)], WorkMark.done);
    expect(m[DateTime(2026, 11, 30)], WorkMark.now);
    expect(m[DateTime(2026, 11, 26)], WorkMark.miss);
    expect(m[DateTime(2026, 11, 25)], WorkMark.check); // ผ่านมาแล้ว ไม่มีเช็คอิน
    expect(m[DateTime(2026, 11, 29)], isNull); // อาทิตย์ = วันหยุด
    expect(m[DateTime(2026, 12, 1)], WorkMark.plan);
  });

  test('กิจกรรมงานซ้ำกับเข้างาน → ยุติตั้งแต่วันนี้ · ครั้งก่อนหน้านี้ยังอยู่ · งานอื่นไม่โดน', () async {
    final cal = MemoryCalendarRepository();
    final cats = {for (final c in await cal.categories()) c.name: c.id};
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day - 14);
    NewActivity work(String n, int startMin) => NewActivity(
          name: n,
          categoryId: cats['งาน'],
          importance: 2,
          timed: true,
          day: start,
          startMinute: startMin,
          durationMin: 240,
          repeat: RepeatKind.weekly,
          weekdays: const {1, 2, 3, 4, 5, 6},
        );
    final a1 = await cal.addActivity(work('งาน · mecsteam', 480));
    await cal.addActivity(work('งาน · mecsteam (บ่าย)', 780));
    await cal.addActivity(NewActivity(
        name: 'IELTS', categoryId: cats['เรียน'], importance: 2, timed: true, day: start, startMinute: 1125, durationMin: 60,
        repeat: RepeatKind.weekly, weekdays: const {1, 3, 5}));
    final dups = await duplicateWorkActivities(cal, const PayConfig(), today);
    expect(dups.map((a) => a.name), ['งาน · mecsteam', 'งาน · mecsteam (บ่าย)']);
    final pastBefore = (await cal.occurrencesBetween(start, today.subtract(const Duration(days: 1))))
        .values
        .expand((l) => l)
        .where((o) => o.activityId == a1)
        .length;
    await endActivitiesFrom(cal, dups, today);
    expect(await duplicateWorkActivities(cal, const PayConfig(), today), isEmpty);
    final future = (await cal.occurrencesBetween(today, today.add(const Duration(days: 14)))).values.expand((l) => l);
    expect(future.where((o) => o.title.startsWith('งาน')), isEmpty);
    expect(future.where((o) => o.title == 'IELTS'), isNotEmpty);
    final pastAfter = (await cal.occurrencesBetween(start, today.subtract(const Duration(days: 1))))
        .values
        .expand((l) => l)
        .where((o) => o.activityId == a1)
        .length;
    expect(pastAfter, pastBefore); // ของเก่าเก็บไว้
  });

  testWidgets('เมนู 5 กลุ่ม (คอม): ปุ่มกลุ่ม + ชื่อหน้าย่อย · สลับหน้าย่อยที่หัวหน้าได้', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(NoirManagerApp(studyRepository: MemoryStudyRepository.seeded(), calendarRepository: MemoryCalendarRepository()));
    await tester.pumpAndSettle();
    for (final g in ['วันนี้', 'ปฏิทิน', 'เรียนรู้', 'งาน & เงิน', 'สรุป']) {
      expect(find.byKey(ValueKey('group-$g')), findsOneWidget, reason: g);
    }
    expect(find.byKey(const Key('today-money')), findsOneWidget); // หน้าวันนี้มีการ์ดเงิน
    expect(find.byKey(const Key('work-card')).hitTestable(), findsOneWidget); // + ปุ่มเข้างาน
    await tester.tap(find.byKey(const ValueKey('group-งาน & เงิน')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('section-เงิน')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('kpi-total')), findsOneWidget); // เงินสะสม
    await tester.tap(find.byKey(const ValueKey('group-วันนี้')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group-งาน & เงิน')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('kpi-total')).hitTestable(), findsOneWidget); // กลับมาหน้าย่อยเดิม
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('มือถือ: แถบล่าง 5 กลุ่ม ไม่มี ☰ · เปิดหน้าย่อยได้ทุกหน้า', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(NoirManagerApp(studyRepository: MemoryStudyRepository.seeded(), calendarRepository: MemoryCalendarRepository()));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('nav-bar')), matching: find.byType(NavigationDestination)), findsNWidgets(5));
    for (final p in ['สกิล', 'เงิน', 'ไฟล์', 'การเรียน']) {
      await openMenu(tester, p);
      expect(find.text(p).hitTestable(), findsWidgets, reason: p);
    }
    expect(tester.takeException(), isNull);
  });
}

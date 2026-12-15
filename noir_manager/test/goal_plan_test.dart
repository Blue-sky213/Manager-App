import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/calendar/calendar_repository.dart';
import 'package:noir_manager/calendar/memory_calendar_repository.dart';
import 'package:noir_manager/theme/app_theme.dart';
import 'package:noir_manager/theme/noir_colors.dart';
import 'package:noir_manager/work/checkin_page.dart';
import 'package:noir_manager/work/goal_plan.dart';
import 'package:noir_manager/work/pay_calc.dart';

// ธ.ค. 2569: 1 ธ.ค. = อังคาร · อาทิตย์ = 6, 13, 20, 27 · วันทำงาน (จ.–ส.) 27 วัน
const cfg = PayConfig(); // รายเดือน 15,000 · OT ×1.5 = 93.75 · ทำอาทิตย์เพิ่ม 500/วัน

int hm(String s) {
  final [h, m] = s.split(':').map(int.parse).toList();
  return h * 60 + m;
}

WorkSession ws(int day, String a, String? b) => WorkSession(day: DateTime(2026, 12, day), startMin: hm(a), endMin: b == null ? null : hm(b));

GoalPlan plan(double target, int todayDay,
    {GoalStrategy s = GoalStrategy.holidayFirst,
    List<WorkSession> ss = const [],
    Map<int, AbsenceKind> abs = const {},
    int weekCap = 36 * 60,
    PayConfig c = cfg}) {
  final today = DateTime(2026, 12, todayDay);
  final absences = {for (final e in abs.entries) DateTime(2026, 12, e.key): e.value};
  final m = calcMonth(c, 2026, 12, ss, absences, today: today, nowMin: hm('12:00'));
  return planIncome(c, m, IncomeGoal(target: target, strategy: s, weekCapMin: weekCap),
      today: today, todaySessions: [for (final x in ss) if (isSameDate(x.day, today)) x], absences: absences)!;
}

List<int> dayNums(Iterable<PlanDay> ds) => [for (final d in ds) d.day.day];

void main() {
  test('ไม่ได้ตั้งเป้า / ค่าจ้างตามชิ้น = ไม่มีแผน', () {
    final m = calcMonth(cfg, 2026, 12, const [], const {}, today: DateTime(2026, 12, 1));
    expect(planIncome(cfg, m, const IncomeGoal(), today: DateTime(2026, 12, 1)), isNull);
    const piece = PayConfig(type: PayType.piece);
    expect(planIncome(piece, m, const IncomeGoal(target: 17000), today: DateTime(2026, 12, 1)), isNull);
  });

  test('เป้า 15,000 = ถึงแล้ว ไม่ต้องทำเพิ่ม', () {
    final p = plan(15000, 1);
    expect(p.reached, isTrue);
    expect(p.days, isEmpty);
    expect(p.shortfall, 0);
  });

  test('17,000 วันหยุดก่อน: อาทิตย์ 4 วัน × 500 = พอดี ไม่ต้อง OT', () {
    final p = plan(17000, 1);
    expect(p.base, 15000);
    expect(dayNums(p.holidays), [6, 13, 20, 27]);
    expect(p.otMin, 0);
    expect(p.forecast, 17000);
  });

  test('16,250 วันหยุดก่อน: อาทิตย์ 2 วัน + OT 3 ชม. กระจายวันละ 30 นาที', () {
    final p = plan(16250, 1);
    expect(dayNums(p.holidays), [6, 13]);
    expect(p.otMin, 180);
    expect(dayNums(p.days.where((d) => !d.holiday)), [1, 2, 3, 4, 5, 7]);
    expect(p.days.where((d) => !d.holiday).every((d) => d.minutes == 30), isTrue);
    expect(p.shortfall, 0);
  });

  test('17,000 OT เฉลี่ย: 21:30 ชม. กระจายทุกวันทำงาน ไม่ใช้วันหยุด', () {
    final p = plan(17000, 1, s: GoalStrategy.otFirst);
    expect(p.holidays, isEmpty);
    expect(p.otMin, 43 * 30);
    final mins = [for (final d in p.days) d.minutes];
    expect(mins.length, 27);
    expect(mins.reduce((a, b) => a > b ? a : b) - mins.reduce((a, b) => a < b ? a : b), lessThanOrEqualTo(30));
    expect(p.forecast, closeTo(17015.625, 0.001));
  });

  test('เพดานต่อสัปดาห์: ตั้ง 2 ชม. → ทำได้แค่สัปดาห์ละ 2 ชม. แล้วบอกว่าขาดเท่าไหร่', () {
    final p = plan(17000, 1, s: GoalStrategy.otFirst, weekCap: 120);
    expect(p.holidays, isEmpty); // อาทิตย์ 8 ชม. เกินเพดาน
    expect(p.otMin, 5 * 120); // 5 สัปดาห์ (1–6, 7–13, 14–20, 21–27, 28–31)
    expect(p.weekFull, isTrue);
    expect(p.shortfall, closeTo(2000 - 10 * 93.75, 0.001));
  });

  test('คิดใหม่ทุกวัน: วันแรกทำ OT เกิน 3 ชม. → อาทิตย์ลดเหลือ 1 วัน', () {
    // 1 ธ.ค. 08:00–20:00 = 12 ชม. − พัก 1 = 11 → OT 3 ชม. (281.25)
    final p = plan(16250, 2, ss: [ws(1, '08:00', '20:00')]);
    expect(p.base, 15281.25);
    expect(dayNums(p.holidays), [6]);
    expect(p.otMin, 300); // 468.75 ÷ 93.75 = 5 ชม.
    expect(p.forecast, closeTo(16250, 0.001));
  });

  test('ชั่วโมงติดลบต้องชดเชยก่อน: OT 2 ชม. แรกได้แค่ค่าแรงปกติ', () {
    // 1 ธ.ค. 08:00–15:00 = 7 − พัก 1 = 6 ชม. → ขาด 2 ชม. (−125)
    final p = plan(15000, 2, s: GoalStrategy.otFirst, ss: [ws(1, '08:00', '15:00')]);
    expect(p.base, 14875);
    expect(p.otMin, 120);
    expect(p.planned, closeTo(125, 0.001));
    expect(p.days.first.value, closeTo(31.25, 0.001));
  });

  test('วันนี้เลิกงานแล้ว = ไม่วางแผน OT วันนี้ · กำลังทำอยู่ = วางแผนวันนี้ด้วย', () {
    final done = plan(15500, 1, s: GoalStrategy.otFirst, ss: [ws(1, '08:00', '17:00')]);
    expect(done.on(DateTime(2026, 12, 1)), isNull);
    final live = plan(15500, 1, s: GoalStrategy.otFirst, ss: [ws(1, '08:00', null)]);
    expect(live.on(DateTime(2026, 12, 1)), isNotNull);
  });

  test('บอกขาดงานล่วงหน้า: หักค่าแรงวันจากฐาน และไม่วางแผน OT วันนั้น', () {
    final p = plan(15000, 1, s: GoalStrategy.otFirst, abs: {10: AbsenceKind.absent});
    expect(p.base, 14500);
    expect(p.on(DateTime(2026, 12, 10)), isNull);
    expect(p.otMin, 330); // 500 ÷ 93.75 = 5.33 → 5:30 ชม.
  });

  test('รายวัน: วันที่ยังไม่ได้ทำนับเข้าฐาน', () {
    const daily = PayConfig(type: PayType.daily, daily: 500);
    final p = plan(13500, 1, c: daily);
    expect(p.base, 27 * 500);
    expect(p.reached, isTrue);
  });

  test('แก้อัตราได้: ทำวันหยุด ×2 → อาทิตย์ละ 1,000 · OT ×2 → 125/ชม.', () {
    final c = cfg.copyWith(holRate: 2, otRate: 2, holOtRate: 4);
    expect(c.holHour, 125);
    expect(c.otHour, 125);
    expect(c.holOtHour, 250);
    final back = PayConfig.decode(c.encode());
    expect(back.holRate, 2);
    expect(back.otRate, 2);
    expect(back.holOtRate, 4);
    expect(PayConfig.decode(cfg.encode()).holRate, isNull);
    expect(c.copyWith(clearHolRate: true).holHour, 62.5);
    final p = plan(17000, 1, c: c);
    expect(dayNums(p.holidays), [6, 13]);
  });

  test('IncomeGoal เก็บ/อ่านกลับได้ · ข้อมูลเสีย = ค่าตั้งต้น', () {
    const g = IncomeGoal(target: 17000, strategy: GoalStrategy.otFirst);
    final back = IncomeGoal.decode(g.encode());
    expect(back.target, 17000);
    expect(back.strategy, GoalStrategy.otFirst);
    expect(back.weekCapMin, 36 * 60);
    expect(IncomeGoal.decode('{bad').on, isFalse);
  });

  for (final size in const [Size(1300, 900), Size(360, 760)]) {
    testWidgets('การ์ดเป้ารายได้ (${size.width.toInt()}px): ตั้งเป้า 16,250 → อาทิตย์ 2 วัน + OT · วันนี้บอก OT', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final cal = MemoryCalendarRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.of(themeChoices.first),
        home: CalendarScope(repository: cal, child: Scaffold(body: CheckinView(clock: () => DateTime(2026, 12, 1, 7, 0)))),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-set')), findsOneWidget);

      await cal.workRepo.saveWorkSetting(incomeGoalKey, const IncomeGoal(target: 16250).encode());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('goal-today')), 200, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('2 วัน (อา. 6, อา. 13)'), findsOneWidget);
      expect(find.textContaining('วันนี้: OT เพิ่มอีก 0:30 ชม.'), findsOneWidget);

      await tester.tap(find.text('OT เฉลี่ยทุกวัน'));
      await tester.pumpAndSettle();
      expect(IncomeGoal.decode(await cal.workRepo.workSetting(incomeGoalKey)).strategy, GoalStrategy.otFirst);
      expect(find.textContaining('ทำวันหยุดทั้งวัน'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ตั้งค่า: แตะ OT แล้วแก้ตัวคูณเป็น 2 → 125 บาท/ชม.', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final cal = MemoryCalendarRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(themeChoices.first),
      home: CalendarScope(repository: cal, child: Scaffold(body: CheckinView(clock: () => DateTime(2026, 12, 1, 7, 0)))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ตั้งค่า'));
    await tester.pumpAndSettle();
    expect(find.text('×1.5 = 93.75 บาท/ชม.'), findsOneWidget);
    expect(find.text('×1 = 500.00 บาท/วัน'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rate-ot')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect((await cal.workRepo.payConfig()).otRate, 2);
    expect(find.text('×2 = 125.00 บาท/ชม.'), findsOneWidget);
  });
}

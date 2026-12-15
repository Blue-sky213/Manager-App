import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/calendar/calendar_repository.dart';
import 'package:noir_manager/calendar/memory_calendar_repository.dart';
import 'package:noir_manager/theme/app_theme.dart';
import 'package:noir_manager/theme/noir_colors.dart';
import 'package:noir_manager/work/checkin_page.dart';
import 'package:noir_manager/work/goal_plan.dart';
import 'package:noir_manager/work/goal_track.dart';
import 'package:noir_manager/work/pay_calc.dart';
import 'package:noir_manager/work/work_schedule.dart';

// ธ.ค. 2569: 1 ธ.ค. = อังคาร · วันทำงาน (จ.–ส.) 27 วัน
const cfg = PayConfig();
const goal = IncomeGoal(target: 17000);

int hm(String s) {
  final [h, m] = s.split(':').map(int.parse).toList();
  return h * 60 + m;
}

WorkSession ws(int day, String a, String b) => WorkSession(day: DateTime(2026, 12, day), startMin: hm(a), endMin: hm(b));

Widget host(CalendarRepository cal, DateTime now, {bool compact = false}) => MaterialApp(
      theme: AppTheme.of(themeChoices.first),
      home: CalendarScope(repository: cal, child: Scaffold(body: compact ? ListView(children: [CheckinView(clock: () => now, compact: true)]) : CheckinView(clock: () => now))),
    );

void main() {
  test('วันแรก OT 3 ชม.: เงินจริงสะสม = เงินเดือนเฉลี่ย 1/27 + OT · เร็วกว่าเป้า', () {
    final t = trackGoal(cfg, goal, 2026, 12, [ws(1, '08:00', '20:00')], const {}, today: DateTime(2026, 12, 1))!;
    expect(t.days.length, 1);
    final d = t.last!;
    expect(d.actual, closeTo(15000 / 27 + 281.25, 0.001));
    expect(d.pace, closeTo(17000 / 27, 0.001));
    expect(d.extraMin, 180);
    expect(t.diff, greaterThan(0));
    expect(t.monthDone, isFalse);
  });

  test('ทำปกติทั้งเดือน (เดือนจบแล้ว): ปลายเดือนได้ 15,000 = ขาดเป้า 2,000 · เส้นจริงจบที่ค่าจ้างพอดี', () {
    final ss = [
      for (var d = 1; d <= 31; d++)
        if (DateTime(2026, 12, d).weekday != DateTime.sunday) ws(d, '08:00', '17:00')
    ];
    final t = trackGoal(cfg, goal, 2026, 12, ss, const {}, today: DateTime(2027, 1, 5))!;
    expect(t.days.length, 31);
    expect(t.monthDone, isTrue);
    expect(t.finalPay, 15000);
    expect(t.last!.actual, closeTo(15000, 0.001));
    expect(t.last!.pace, closeTo(17000, 0.001));
    expect(t.hit, isFalse);
    expect(t.diff, closeTo(-2000, 0.001));
  });

  test('ขาดงาน 1 วัน: เส้นจริงตกลง 500 · ไม่ได้ตั้งเป้า / เดือนในอนาคต = ไม่มีกราฟ', () {
    final t = trackGoal(cfg, goal, 2026, 12, const [], {DateTime(2026, 12, 1): AbsenceKind.absent}, today: DateTime(2026, 12, 1))!;
    expect(t.last!.actual, closeTo(15000 / 27 - 500, 0.001));
    expect(trackGoal(cfg, const IncomeGoal(), 2026, 12, const [], const {}, today: DateTime(2026, 12, 1)), isNull);
    expect(trackGoal(cfg, goal, 2027, 1, const [], const {}, today: DateTime(2026, 12, 1)), isNull);
  });

  test('รายวัน: เงินจริง = ค่าแรงวันที่ทำแล้ว', () {
    const daily = PayConfig(type: PayType.daily, daily: 500);
    final t = trackGoal(daily, const IncomeGoal(target: 13500), 2026, 12, [ws(1, '08:00', '17:00')], const {}, today: DateTime(2026, 12, 1))!;
    expect(t.last!.actual, 500);
    expect(t.last!.pace, closeTo(500, 0.001));
  });

  testWidgets('การ์ดเป้า: มีกราฟ + บอกเร็ว/ช้ากว่าเป้า · หน้าวันนี้มีแถวเป้า', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final cal = MemoryCalendarRepository();
    await cal.workRepo.saveWorkSession(ws(1, '08:00', '20:00'));
    await cal.workRepo.saveWorkSetting(incomeGoalKey, goal.encode());
    await tester.pumpWidget(host(cal, DateTime(2026, 12, 2, 7, 0)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('goal-pace')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const Key('goal-chart')), findsOneWidget);
    expect(find.textContaining('เร็วกว่าเป้า'), findsOneWidget);

    await tester.pumpWidget(host(cal, DateTime(2026, 12, 2, 7, 0), compact: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('goal-compact')), findsOneWidget);
    expect(find.byKey(const Key('goal-chart')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('หน้าวันนี้: ไม่ได้ตั้งเป้า = ไม่มีแถวเป้า', (tester) async {
    final cal = MemoryCalendarRepository();
    await tester.pumpWidget(host(cal, DateTime(2026, 12, 2, 7, 0), compact: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('goal-compact')), findsNothing);
    expect(find.byKey(const Key('goal-set')), findsNothing);
  });

  testWidgets('ปฏิทิน: แถวงานบอก OT ตามเป้า · วันอาทิตย์ในแผนมีแถว "มาทำวันหยุด"', (tester) async {
    final day = DateTime(2026, 12, 3), sun = DateTime(2026, 12, 6);
    late (int, Widget)? row, sunRow, none;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(themeChoices.first),
      home: Builder(builder: (context) {
        row = workAgendaRow(context, cfg, day, const [], WorkMark.plan, goal: PlanDay(day, holiday: false, minutes: 60, value: 93.75));
        sunRow = workAgendaRow(context, cfg, sun, const [], null, goal: PlanDay(sun, holiday: true, minutes: 480, value: 500));
        none = workAgendaRow(context, cfg, sun, const [], null);
        return Scaffold(body: Column(children: [row!.$2, sunRow!.$2]));
      }),
    ));
    expect(none, isNull);
    expect(find.text('งาน (แผน) 08:00–18:00'), findsOneWidget);
    expect(find.textContaining('OT ตามเป้ารายได้ 1 ชม.'), findsOneWidget);
    expect(find.textContaining('มาทำวันหยุดตามเป้ารายได้'), findsOneWidget);
  });

  testWidgets('เดือนที่จบแล้ว: การ์ดค่าจ้างสรุปเทียบเป้า (ขาด 2,000)', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final cal = MemoryCalendarRepository();
    await cal.workRepo.saveWorkSetting(incomeGoalKey, goal.encode());
    for (var d = 1; d <= 31; d++) {
      if (DateTime(2026, 12, d).weekday != DateTime.sunday) await cal.workRepo.saveWorkSession(ws(d, '08:00', '17:00'));
    }
    await tester.pumpWidget(host(cal, DateTime(2027, 1, 5, 7, 0)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkin-goal-result')), findsNothing); // เดือนนี้ยังไม่จบ
    await tester.tap(find.byKey(const Key('checkin-prev-month')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkin-goal-result')), findsOneWidget);
    expect(find.text('ขาด 2,000.00'), findsOneWidget);
  });
}

/// เงินจริง vs แผน (เฟส 2 แผนเงิน · 15 ธ.ค. 2026)
/// - เงินจริงสะสมรายวัน: คิดด้วย calcMonth ถึงวันนั้น (กติกาเดียวกับหน้าเข้างานทุกข้อ · OT ชดเชยชั่วโมงขาด ฯลฯ)
///   เงินเดือน + เงินเพิ่ม/หักประจำ = เฉลี่ยตามวันทำงานที่ผ่านไป · ปลายเดือนจะเท่าค่าจ้างพอดี
/// - เส้นเป้า: เป้า × วันทำงานที่ผ่านไป ÷ วันทำงานทั้งเดือน (ไม่เก็บแผนเก่า → ไม่มีข้อมูลค้างให้ซิงก์ชน)
library;

import 'goal_plan.dart';
import 'pay_calc.dart';

class TrackDay {
  const TrackDay(this.day, {required this.actual, required this.pace, required this.extraMin});
  final DateTime day;

  /// เงินสะสมจริงถึงสิ้นวันนี้
  final double actual;

  /// ควรได้สะสมถึงวันนี้ ถ้าจะถึงเป้า
  final double pace;

  /// ชั่วโมงที่ทำเพิ่มวันนี้ (OT + วันหยุด) เป็นนาที
  final int extraMin;

  double get diff => actual - pace;
}

class GoalTrack {
  const GoalTrack({required this.goal, required this.days, required this.finalPay, required this.monthDone});
  final IncomeGoal goal;

  /// วันที่ 1 ถึงวันนี้ (หรือถึงสิ้นเดือน ถ้าเดือนจบแล้ว)
  final List<TrackDay> days;

  /// ค่าจ้างทั้งเดือนตามจริง (ถึงวันนี้)
  final double finalPay;
  final bool monthDone;

  TrackDay? get last => days.isEmpty ? null : days.last;

  /// + = เร็วกว่าเป้า · − = ช้ากว่าเป้า (ถึงวันนี้)
  double get diff => last?.diff ?? 0;
  bool get hit => finalPay >= goal.target - 0.005;
}

/// ติดตามเดือน [year]/[month] · [today] = วันนี้ (เดือนที่ผ่านไปแล้ว = คิดถึงสิ้นเดือน)
GoalTrack? trackGoal(
  PayConfig c,
  IncomeGoal g,
  int year,
  int month,
  List<WorkSession> sessions,
  Map<DateTime, AbsenceKind> absences, {
  required DateTime today,
  int? nowMin,
}) {
  if (!g.on || !c.timed) return null;
  final first = DateTime(year, month, 1);
  final last = DateTime(year, month + 1, 0);
  final t = dateOf(today);
  if (t.isBefore(first)) return null;
  final end = t.isAfter(last) ? last : t;
  final totalWork = [for (var d = 1; d <= last.day; d++) DateTime(year, month, d)].where((d) => c.workDays.contains(d.weekday)).length;
  final extras = c.extras.fold(0.0, (a, e) => a + e.amount);
  final days = <TrackDay>[];
  var workSoFar = 0;
  MonthResult? m;
  for (var d = first; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    if (c.workDays.contains(d.weekday)) workSoFar++;
    m = calcMonth(c, year, month, sessions, absences, today: d, nowMin: isSameDate(d, t) ? nowMin : null);
    final share = totalWork == 0 ? 1.0 : workSoFar / totalWork;
    // รายเดือน: calcMonth ให้เงินเดือนเต็มตั้งแต่วันแรก → เฉลี่ยตามวันทำงานที่ผ่านไป ให้เส้นเงินจริงเทียบกับเส้นเป้าได้
    final fixed = (c.type == PayType.monthly ? c.monthly : 0) + extras;
    final actual = m.pay - fixed + fixed * share;
    final r = m.days[d];
    days.add(TrackDay(d,
        actual: actual, pace: g.target * share, extraMin: r == null ? 0 : r.ot + r.holN + r.holOT));
  }
  return GoalTrack(goal: g, days: days, finalPay: m?.pay ?? 0, monthDone: t.isAfter(last));
}

/// เป้ารายได้ + แผน OT (เฟส 1 แผนเงิน · 15 ธ.ค. 2026)
/// - ตั้งเป้ารายได้ต่อเดือน → คิดว่าถ้าทำปกติจนจบเดือนได้เท่าไหร่ (จากเข้างานจริงถึงวันนี้) → ขาดอีกเท่าไหร่
/// - เติมส่วนที่ขาดด้วย "ทำวันหยุดทั้งวัน" และ/หรือ "OT วันทำงาน" ตามวิธีที่เลือก
/// - คิดใหม่จากของจริงทุกครั้งที่เปิด = ทำเกินวันนี้ → วันหลังเหลือน้อยลง · ทำขาด → วันหลังเพิ่ม (ไม่ต้องเก็บแผนเก่า)
/// - OT + ทำวันหยุด รวมไม่เกิน 36 ชม./สัปดาห์ (ค่าตั้งต้นตามกฎหมายแรงงาน) · OT ต่อวันไม่เกิน [IncomeGoal.maxOtPerDayMin]
library;

import 'dart:convert';
import 'dart:math' as math;

import 'pay_calc.dart';

const incomeGoalKey = 'income_goal';

enum GoalStrategy { holidayFirst, otFirst }

const goalStrategyLabel = {
  GoalStrategy.holidayFirst: 'วันหยุดก่อน แล้วค่อย OT',
  GoalStrategy.otFirst: 'OT เฉลี่ยทุกวัน',
};

class IncomeGoal {
  const IncomeGoal({
    this.target = 0,
    this.strategy = GoalStrategy.holidayFirst,
    this.weekCapMin = 36 * 60,
    this.maxOtPerDayMin = 4 * 60,
  });

  /// บาทต่อเดือน · 0 = ไม่ได้ตั้งเป้า
  final double target;
  final GoalStrategy strategy;

  /// OT + ทำวันหยุด รวมต่อสัปดาห์ (จันทร์–อาทิตย์)
  final int weekCapMin;
  final int maxOtPerDayMin;

  bool get on => target > 0;

  IncomeGoal copyWith({double? target, GoalStrategy? strategy}) =>
      IncomeGoal(target: target ?? this.target, strategy: strategy ?? this.strategy, weekCapMin: weekCapMin, maxOtPerDayMin: maxOtPerDayMin);

  String encode() => jsonEncode({'target': target, 'strategy': strategy.name, 'week_cap_min': weekCapMin, 'max_ot_day_min': maxOtPerDayMin});

  static IncomeGoal decode(String? raw) {
    if (raw == null || raw.isEmpty) return const IncomeGoal();
    try {
      final j = jsonDecode(raw) as Map<String, Object?>;
      return IncomeGoal(
        target: (j['target'] as num?)?.toDouble() ?? 0,
        strategy: GoalStrategy.values.firstWhere((s) => s.name == j['strategy'], orElse: () => GoalStrategy.holidayFirst),
        weekCapMin: (j['week_cap_min'] as num?)?.toInt() ?? 36 * 60,
        maxOtPerDayMin: (j['max_ot_day_min'] as num?)?.toInt() ?? 4 * 60,
      );
    } catch (_) {
      return const IncomeGoal();
    }
  }
}

/// 1 วันในแผน · [holiday] true = มาทำวันหยุดทั้งวัน · false = OT วันทำงาน [minutes] นาที
class PlanDay {
  const PlanDay(this.day, {required this.holiday, required this.minutes, required this.value});
  final DateTime day;
  final bool holiday;
  final int minutes;
  final double value;
}

class GoalPlan {
  const GoalPlan({
    required this.goal,
    required this.base,
    required this.days,
    this.weekFull = false,
  });

  final IncomeGoal goal;

  /// ถ้าทำปกติ (ไม่ OT ไม่ทำวันหยุดเพิ่ม) จนจบเดือน จะได้เท่านี้
  final double base;

  /// แผนจากวันนี้ถึงสิ้นเดือน (เรียงตามวัน · มีเฉพาะวันที่ต้องทำเพิ่ม)
  final List<PlanDay> days;

  /// ติดเพดานชั่วโมงต่อสัปดาห์ / ต่อวัน (ทำให้ไปไม่ถึงเป้า)
  final bool weekFull;

  double get gap => math.max(0, goal.target - base);
  double get planned => days.fold(0.0, (a, d) => a + d.value);
  double get forecast => base + planned;
  bool get reached => base >= goal.target;

  /// ทำตามแผนครบแล้วยังขาดเท่านี้ (0 = ถึงเป้า)
  double get shortfall => math.max(0, goal.target - forecast);
  List<PlanDay> get holidays => [for (final d in days) if (d.holiday) d];
  int get otMin => days.where((d) => !d.holiday).fold(0, (a, d) => a + d.minutes);

  PlanDay? on(DateTime day) {
    for (final d in days) {
      if (isSameDate(d.day, day)) return d;
    }
    return null;
  }
}

DateTime _weekStart(DateTime d) => dateOf(d).subtract(Duration(days: d.weekday - 1));

/// วางแผนเดือนของ [m] · ใช้ได้กับค่าจ้างแบบรายเดือน / รายวัน / รายชั่วโมง เท่านั้น (คืน null ถ้าไม่ใช่ หรือไม่ได้ตั้งเป้า)
/// [today] = วันนี้ (ต้องอยู่ในเดือนเดียวกับ [m]) · [sessions] ของวันนี้ใช้ดูว่าวันนี้ยังวางแผนได้ไหม
GoalPlan? planIncome(
  PayConfig c,
  MonthResult m,
  IncomeGoal g, {
  required DateTime today,
  List<WorkSession> todaySessions = const [],
  Map<DateTime, AbsenceKind> absences = const {},
}) {
  if (!g.on || !c.timed) return null;
  final t = dateOf(today);
  final last = DateTime(t.year, t.month + 1, 0);
  final h = c.hourRate;
  final live = todaySessions.any((s) => s.open);
  final todayDone = todaySessions.isNotEmpty && !live;

  // ---- ฐาน: ทำปกติจนจบเดือน ----
  var base = m.pay;
  final workDays = <DateTime>[], holDays = <DateTime>[];
  for (var d = t; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
    final isToday = isSameDate(d, t);
    final work = c.workDays.contains(d.weekday);
    if (!work) {
      // วันหยุดที่เริ่มทำไปแล้ววันนี้ = เงินอยู่ใน m แล้ว · ไม่วางแผนซ้ำ
      if (!(isToday && todaySessions.isNotEmpty)) holDays.add(d);
      continue;
    }
    // บอกไว้ล่วงหน้าว่าไม่มา / ลา / หยุดพิเศษ = ไม่วางแผน · รายเดือน: ขาดงานวันข้างหน้าหักค่าแรงวัน (calcMonth ยังไม่นับ)
    final a = absences[d];
    if (a != null && !(isToday && todaySessions.isNotEmpty)) {
      if (c.type == PayType.monthly && a == AbsenceKind.absent && d.isAfter(t)) base -= c.dayRate;
      continue;
    }
    if (!todayDone) workDays.add(d);
    if (c.type != PayType.monthly) {
      // รายวัน / รายชั่วโมง: วันที่ยังไม่ได้ทำ = ได้เงินเมื่อทำ
      final doneToday = isToday ? (m.days[t]?.normal ?? 0) : 0;
      if (!(isToday && todayDone)) base += math.max(0, c.normalMin - doneToday) / 60 * h;
    }
  }

  if (base >= g.target) return GoalPlan(goal: g, base: base, days: const []);

  // ---- เพดานต่อสัปดาห์: นับที่ทำเพิ่มไปแล้วในสัปดาห์นี้ ----
  final used = <DateTime, int>{};
  for (final e in m.days.entries) {
    final extra = e.value.ot + e.value.holN + e.value.holOT;
    if (extra > 0) used[_weekStart(e.key)] = (used[_weekStart(e.key)] ?? 0) + extra;
  }
  int room(DateTime d) => g.weekCapMin - (used[_weekStart(d)] ?? 0);
  void take(DateTime d, int min) => used[_weekStart(d)] = (used[_weekStart(d)] ?? 0) + min;

  // ---- มูลค่า ----
  final holDayValue = c.normalMin / 60 * c.holHour;
  // รายเดือน: ชั่วโมงติดลบ (ทำไม่ครบ) ต้องชดเชยก่อน 1:1 → นาทีแรก ๆ ได้แค่ค่าแรงปกติ
  final debt = c.type == PayType.monthly && m.bank < 0 ? -m.bank : 0;
  final step = math.max(1, c.roundMin);
  double otValue(int min) {
    final low = math.min(min, debt);
    return low / 60 * h + (min - low) / 60 * c.otHour;
  }

  int otNeeded(double money) {
    if (money <= 0) return 0;
    final debtValue = debt / 60 * h;
    final raw = money <= debtValue ? (money / h * 60).ceil() : debt + ((money - debtValue) / c.otHour * 60).ceil();
    return ((raw + step - 1) ~/ step) * step;
  }

  final plannedHol = <DateTime>[];
  var weekFull = false;

  bool addHoliday(DateTime d) {
    if (room(d) < c.normalMin) {
      weekFull = true;
      return false;
    }
    take(d, c.normalMin);
    plannedHol.add(d);
    return true;
  }

  // กระจาย OT เท่า ๆ กัน: ทีละช่วง ให้วันที่ยังน้อยที่สุดก่อน (เสมอกัน = วันแรกก่อน)
  Map<DateTime, int> spreadOt(int need, Map<DateTime, int> weekUsed) {
    final out = {for (final d in workDays) d: 0};
    var left = need;
    while (left > 0) {
      DateTime? pick;
      for (final d in workDays) {
        final wk = _weekStart(d);
        if (out[d]! + step > g.maxOtPerDayMin) continue;
        if (g.weekCapMin - (weekUsed[wk] ?? 0) < step) continue;
        if (pick == null || out[d]! < out[pick]!) pick = d;
      }
      if (pick == null) {
        weekFull = true;
        break;
      }
      out[pick] = out[pick]! + step;
      weekUsed[_weekStart(pick)] = (weekUsed[_weekStart(pick)] ?? 0) + step;
      left -= step;
    }
    return out;
  }

  var gap = g.target - base;
  Map<DateTime, int> ot;
  if (g.strategy == GoalStrategy.holidayFirst) {
    // วันหยุดเต็มวันก่อน (เฉพาะวันที่ยังไม่ทำให้เกินเป้า) แล้ว OT เติมเศษ
    for (final d in holDays) {
      if (gap < holDayValue) break;
      if (addHoliday(d)) gap -= holDayValue;
    }
    ot = spreadOt(otNeeded(gap), {...used});
    // OT เติมไม่พอ → ใช้วันหยุดที่เหลืออีกวัน
    var otMoney = otValue(ot.values.fold(0, (a, b) => a + b));
    for (final d in holDays) {
      if (otMoney >= gap - 0.005) break;
      if (plannedHol.contains(d)) continue;
      if (addHoliday(d)) {
        gap -= holDayValue;
        weekFull = false;
        ot = spreadOt(otNeeded(gap), {...used});
        otMoney = otValue(ot.values.fold(0, (a, b) => a + b));
      }
    }
  } else {
    // OT ก่อน · ไม่พอค่อยเพิ่มวันหยุดทีละวัน แล้วคิด OT ใหม่ (ให้ OT น้อยลง)
    ot = spreadOt(otNeeded(gap), {...used});
    for (final d in holDays) {
      if (otValue(ot.values.fold(0, (a, b) => a + b)) >= gap - 0.005) break;
      if (addHoliday(d)) {
        gap -= holDayValue;
        weekFull = false;
        ot = spreadOt(otNeeded(gap), {...used});
      }
    }
  }

  // มูลค่า OT ต่อวัน: นาทีแรกที่ชดเชยชั่วโมงติดลบ = ค่าแรงปกติ (ให้วันแรก ๆ ก่อน)
  final days = <PlanDay>[];
  var debtLeft = debt;
  final otDays = [for (final e in ot.entries) if (e.value > 0) e]..sort((a, b) => a.key.compareTo(b.key));
  for (final e in otDays) {
    final low = math.min(e.value, debtLeft);
    debtLeft -= low;
    days.add(PlanDay(e.key, holiday: false, minutes: e.value, value: low / 60 * h + (e.value - low) / 60 * c.otHour));
  }
  for (final d in plannedHol) {
    days.add(PlanDay(d, holiday: true, minutes: c.normalMin, value: holDayValue));
  }
  days.sort((a, b) => a.day.compareTo(b.day));
  final plan = GoalPlan(goal: g, base: base, days: days);
  // ติดเพดานแต่ยังถึงเป้า = ไม่ต้องเตือน
  return GoalPlan(goal: g, base: base, days: days, weekFull: weekFull && plan.shortfall > 0.005);
}

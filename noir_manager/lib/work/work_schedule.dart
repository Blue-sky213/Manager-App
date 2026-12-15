/// งานในปฏิทินมาจาก "เข้างาน" ที่เดียว (รอบ 24 · นัวร์อนุมัติ 30 พ.ย.)
/// - กิจกรรมงานรายสัปดาห์ที่เคยลงในปฏิทิน (เช่น "งาน · mecsteam" เช้า + บ่าย) = ซ้ำกับเข้างาน → ยุติตั้งแต่วันนี้ (ของเก่าเก็บไว้)
/// - ปฏิทินโชว์งานเอง: แผน (จากตั้งค่า) · เวลาเข้า–ออกจริง (จากเข้างาน)
library;

import 'package:flutter/material.dart';

import '../calendar/calendar_models.dart';
import '../calendar/calendar_repository.dart';
import '../theme/noir_colors.dart';
import '../widgets/toast.dart';
import 'goal_plan.dart';
import 'pay_calc.dart';

/// กิจกรรมงานที่ซ้ำกับเข้างาน: หมวด "งาน" · ซ้ำรายสัปดาห์ในวันทำงาน · มีเวลา · ยังไม่จบก่อนวันนี้ · ไม่ผูกวิชา
Future<List<Activity>> duplicateWorkActivities(CalendarRepository cal, PayConfig cfg, DateTime today) async {
  final workCats = {for (final c in await cal.categories()) if (c.name == 'งาน') c.id};
  if (workCats.isEmpty || !cfg.timed) return const [];
  final t = dateOf(today);
  final out = <Activity>[];
  for (final id in await cal.activityIds()) {
    final a = await cal.activity(id);
    if (!workCats.contains(a.categoryId) || a.subjectId != null || !a.timed) continue;
    if (a.repeat != RepeatKind.weekly || a.weekdays.intersection(cfg.workDays).isEmpty) continue;
    if (a.endDate != null && a.endDate!.isBefore(t)) continue;
    out.add(a);
  }
  return out;
}

/// ยุติกิจกรรมตั้งแต่ [today] (ครั้งก่อนหน้านี้ไม่ถูกแตะ) · เริ่มวันนี้หรือหลังจากนี้ = ลบทั้งตัว
Future<void> endActivitiesFrom(CalendarRepository cal, List<Activity> acts, DateTime today) async {
  final t = dateOf(today);
  for (final a in acts) {
    if (!a.startDate.isBefore(t)) {
      await cal.deleteActivity(a.id);
      continue;
    }
    await cal.updateActivity(
      a.id,
      NewActivity(
        name: a.name,
        categoryId: a.categoryId,
        importance: a.importance,
        timed: a.timed,
        day: a.startDate,
        startMinute: a.startMinute,
        durationMin: a.durationMin,
        repeat: a.repeat,
        weekdays: a.weekdays,
        endDate: t.subtract(const Duration(days: 1)),
        presetId: a.presetId,
        kind: a.kind,
        classInfo: a.classInfo,
        flexible: a.flexible,
      ),
      from: t,
    );
  }
}

/// การ์ด "งานในปฏิทินซ้ำกับเข้างาน" → กดเดียวยุติ (โชว์เฉพาะตอนเจอ)
class DuplicateWorkCard extends StatefulWidget {
  const DuplicateWorkCard({super.key});

  @override
  State<DuplicateWorkCard> createState() => _DuplicateWorkCardState();
}

class _DuplicateWorkCardState extends State<DuplicateWorkCard> {
  List<Activity> _dups = const [];
  CalendarRepository? _cal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cal = CalendarScope.of(context);
    if (cal != _cal) {
      _cal = cal;
      _find();
    }
  }

  Future<void> _find() async {
    final cal = _cal!;
    final d = await duplicateWorkActivities(cal, await cal.workRepo.payConfig(), DateTime.now());
    if (mounted) setState(() => _dups = d);
  }

  Future<void> _end() async {
    final n = _dups.length;
    await endActivitiesFrom(_cal!, _dups, DateTime.now());
    if (!mounted) return;
    setState(() => _dups = const []);
    showToast(context, 'ยุติกิจกรรมงาน $n รายการแล้ว · ปฏิทินใช้เวลาจากเข้างานแทน', kind: ToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    if (_dups.isEmpty) return const SizedBox.shrink();
    final c = context.noir;
    return Container(
      key: const Key('dup-work'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.amberBg, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('งานในปฏิทินซ้ำกับเข้างาน ${_dups.length} รายการ', style: TextStyle(fontWeight: FontWeight.w600, color: c.amberText)),
        const SizedBox(height: 4),
        Text('${_dups.map((a) => a.name).join(' · ')}\nยุติตั้งแต่วันนี้ = ปฏิทินโชว์งานจากเข้างานแทน · ครั้งที่ผ่านมาแล้วเก็บไว้เหมือนเดิม',
            style: TextStyle(fontSize: 13, color: c.text)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(key: const Key('dup-work-end'), onPressed: _end, child: const Text('ยุติตั้งแต่วันนี้')),
        ),
      ]),
    );
  }
}

/// แถวงานในรายการของวัน (ปฏิทิน): เวลาเข้า–ออกจริง หรือแผนจากตั้งค่า (เส้นประ)
/// [goal] = วันนี้อยู่ในแผนเป้ารายได้ (OT เพิ่ม / มาทำวันหยุด) · เฟส 2 แผนเงิน
(int, Widget)? workAgendaRow(BuildContext context, PayConfig cfg, DateTime day, List<WorkSession> sessions, WorkMark? mark, {PlanDay? goal}) {
  final ss = [for (final s in sessions) if (isSameDate(s.day, day)) s];
  // วันหยุดที่แผนเป้ารายได้ให้มาทำ (ยังไม่ได้เข้างาน) → แถวแผนเหมือนวันทำงาน
  final mk = mark ?? (goal != null && goal.holiday && ss.isEmpty ? WorkMark.plan : null);
  if (mk == null) return null;
  final c = context.noir;
  final plan = ss.isEmpty;
  final start = plan ? cfg.startMin : ss.first.startMin;
  final otMin = goal != null && !goal.holiday ? goal.minutes : 0;
  final text = plan
      ? 'งาน (แผน) ${clock(cfg.startMin)}–${clock(finishAt(cfg, cfg.startMin, extraMin: otMin))}'
      : 'งาน · ${ss.map((s) => '${clock(s.startMin)}–${s.open ? '…' : clock(s.endMin!)}').join(', ')}';
  final goalNote = goal == null ? '' : ' · ${goal.holiday ? 'มาทำวันหยุดตามเป้ารายได้' : 'OT ตามเป้ารายได้ ${hrsText(goal.minutes)}'}';
  final sub = switch (mk) {
    WorkMark.plan => '${goal?.holiday == true ? 'วันหยุด' : 'ตามตั้งค่าเข้างาน'}$goalNote',
    WorkMark.now => 'กำลังทำ$goalNote',
    WorkMark.done => 'ทำ ${hrsText(calcDay(cfg, day, ss).worked)}',
    WorkMark.miss => 'ขาดงาน',
    WorkMark.check => plan ? 'ไม่มีเช็คอิน · ตรวจที่ งาน › เข้างาน' : 'ตรวจเวลา',
  };
  final color = c.amberText;
  return (
    start,
    Padding(
      key: ValueKey('work-row-${day.day}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: plan ? null : c.amberBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: plan ? 0.6 : 0.9), width: 1.5),
        ),
        child: Row(children: [
          Icon(Icons.work_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text, style: TextStyle(fontSize: 15, color: color)),
              Text(sub, style: TextStyle(fontSize: 12, color: color.withValues(alpha: 0.8))),
            ]),
          ),
        ]),
      ),
    ),
  );
}

/// การ์ด "เป้ารายได้เดือนนี้" ในงาน › เข้างาน (เฟส 1 แผนเงิน · 15 ธ.ค. 2026)
/// แผนคิดใหม่ทุกครั้งที่หน้าวาด (จากเวลาเข้างานจริง) → ไม่ต้องกดอัปเดต
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/noir_colors.dart';
import '../utils/thai_date.dart';
import '../widgets/dialogs.dart';
import '../widgets/mini_segments.dart';
import 'goal_plan.dart';
import 'pay_calc.dart';
import 'work_repository.dart';

const _wdShort = ['จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.', 'อา.'];

class IncomeGoalCard extends StatelessWidget {
  const IncomeGoalCard({
    super.key,
    required this.repo,
    required this.config,
    required this.goal,
    required this.month,
    required this.today,
    required this.nowMin,
    required this.todaySessions,
    required this.absences,
  });

  final WorkRepository repo;
  final PayConfig config;
  final IncomeGoal goal;
  final MonthResult month;
  final DateTime today;
  final int nowMin;
  final List<WorkSession> todaySessions;
  final Map<DateTime, AbsenceKind> absences;

  Future<void> _save(IncomeGoal g) => repo.saveWorkSetting(incomeGoalKey, g.encode());

  Future<void> _editTarget(BuildContext context) async {
    final t = await askText(context,
        title: 'เป้ารายได้ต่อเดือน',
        label: 'บาท',
        hint: 'ใส่ 0 เพื่อปิดเป้า',
        initial: goal.on ? goal.target.round().toString() : '',
        confirmLabel: 'บันทึก');
    if (t == null) return;
    final v = double.tryParse(t.replaceAll(',', ''));
    if (v == null || v < 0) return;
    await _save(goal.copyWith(target: v));
  }

  String _dayLabel(DateTime d) => '${_wdShort[d.weekday - 1]} ${d.day}';

  @override
  Widget build(BuildContext context) {
    final c = context.noir;
    final box = BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line));
    if (!config.timed) return const SizedBox.shrink();
    if (!goal.on) {
      return Container(
        key: const Key('goal-card'),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: box,
        child: Row(children: [
          Expanded(child: Text('ตั้งเป้ารายได้เดือนนี้ แล้วให้แอปวางแผน OT / วันหยุดให้', style: TextStyle(fontSize: 13, color: c.muted))),
          TextButton(key: const Key('goal-set'), onPressed: () => _editTarget(context), child: const Text('ตั้งเป้า')),
        ]),
      );
    }
    final p = planIncome(config, month, goal, today: today, todaySessions: todaySessions, absences: absences)!;
    final todayPlan = p.on(today);
    final lines = <Widget>[];
    Widget ln(String k, String v, {Color? color, Key? key}) => Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(k, style: TextStyle(fontSize: 14, color: c.muted))),
            const SizedBox(width: 8),
            Flexible(child: Text(v, textAlign: TextAlign.right, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color ?? c.text))),
          ]),
        );
    lines.add(ln('ทำปกติจนจบเดือน', '≈ ${money2(p.base)}'));
    if (p.reached) {
      lines.add(ln('สถานะ', 'ถึงเป้าแล้ว ไม่ต้องทำเพิ่ม', color: c.good, key: const Key('goal-reached')));
    } else {
      lines.add(ln('ยังขาด', money2(p.gap), color: c.bad));
      final hol = p.holidays;
      if (hol.isNotEmpty) {
        lines.add(ln('ทำวันหยุดทั้งวัน', '${hol.length} วัน (${hol.map((d) => _dayLabel(d.day)).join(', ')}) · +${money2(hol.length * hol.first.value)}'));
      }
      if (p.otMin > 0) lines.add(ln('OT รวม', hrsText(p.otMin)));
      lines.add(ln('ทำตามแผนแล้วได้', '≈ ${money2(p.forecast)}', color: p.shortfall > 0 ? c.amberText : c.good, key: const Key('goal-forecast')));
    }

    // วันนี้ต้องทำอะไร
    String todayText;
    if (p.reached || todayPlan == null) {
      todayText = 'วันนี้ไม่ต้องทำเพิ่ม';
    } else if (todayPlan.holiday) {
      todayText = 'วันนี้: ทำวันหยุดทั้งวัน ${hrsText(todayPlan.minutes)} · +${money2(todayPlan.value)}';
    } else {
      final open = todaySessions.where((s) => s.open).firstOrNull;
      final first = todaySessions.isEmpty ? null : todaySessions.first;
      final end = first == null ? null : math.max(finishAt(config, first.startMin, extraMin: todayPlan.minutes), open == null ? 0 : nowMin + todayPlan.minutes);
      todayText = 'วันนี้: OT เพิ่มอีก ${hrsText(todayPlan.minutes)} · +${money2(todayPlan.value)}${end != null ? ' · เลิกประมาณ ${clock(end)}' : ''}';
    }

    final upcoming = [for (final d in p.days) if (d.day.isAfter(today)) d].take(7).toList();

    return Container(
      key: const Key('goal-card'),
      padding: const EdgeInsets.all(16),
      decoration: box,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('เป้ารายได้ ${thaiMonthYear(today)}', style: TextStyle(fontSize: 12, color: c.muted)),
          ),
          InkWell(
            key: const Key('goal-edit'),
            onTap: () => _editTarget(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(money2(goal.target), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.text)),
                const SizedBox(width: 4),
                Icon(Icons.edit_outlined, size: 16, color: c.muted),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        MiniSegments<GoalStrategy>(
          key: const Key('goal-strategy'),
          value: goal.strategy,
          items: [for (final s in GoalStrategy.values) (s, goalStrategyLabel[s]!)],
          onChanged: (s) => _save(goal.copyWith(strategy: s)),
        ),
        const SizedBox(height: 8),
        ...lines,
        const SizedBox(height: 8),
        Container(
          key: const Key('goal-today'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
          child: Text(todayText, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text)),
        ),
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final d in upcoming)
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('${_dayLabel(d.day)} · ${d.holiday ? 'วันหยุด' : 'OT'} ${hrsText(d.minutes)}', style: const TextStyle(fontSize: 12.5)),
              ),
          ]),
        ],
        if (p.shortfall > 0) ...[
          const SizedBox(height: 8),
          Text(
            key: const Key('goal-short'),
            'ทำตามแผนเต็มที่แล้วยังขาด ${money2(p.shortfall)}${p.weekFull ? ' · ติดเพดาน OT + วันหยุด ${goal.weekCapMin ~/ 60} ชม./สัปดาห์' : ''} · ลดเป้า หรือเพิ่มรายได้ทางอื่น',
            style: TextStyle(fontSize: 12.5, color: c.amberText),
          ),
        ],
        const SizedBox(height: 6),
        Text('แผนคิดใหม่ทุกวันจากเวลาเข้างานจริง · ทำเกินวันนี้ วันหลังจะเหลือน้อยลง',
            style: TextStyle(fontSize: 12.5, color: c.muted)),
      ]),
    );
  }
}

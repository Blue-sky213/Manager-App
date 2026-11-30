/// การเงิน (รอบ 8D): สรุปเดือน · ค่าบริการรายเดือน (ติ๊กตัดเงินแล้ว + งบ) · เงินลงทุน → คืนทุน · รายการ · 6 เดือน · ส่งออก CSV
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../calendar/calendar_repository.dart';
import '../theme/noir_colors.dart';
import '../utils/thai_date.dart';
import '../widgets/amount_input.dart';
import '../widgets/dialogs.dart';
import '../widgets/mini_form.dart';
import '../widgets/toast.dart';
import 'money_calc.dart';
import 'money_forms.dart';
import 'money_models.dart';
import 'project_calc.dart' show pendingPayments;
import 'project_forms.dart' show togglePaymentReceived;
import 'project_models.dart';
import 'work_repository.dart';

/// แท็บของเมนูเงิน (รอบ 9C) · เดือนนี้ = ภาพรวม (ต้องจัดการขึ้นก่อน)
enum MoneyView { overview, entries, subs, invest }

class FinancePage extends StatefulWidget {
  const FinancePage({super.key, this.view = MoneyView.overview});

  final MoneyView view;

  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  CalendarRepository? _cal;
  WorkRepository? _repo;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<MoneyEntry> _all = const []; // 12 เดือนล่าสุด (สรุป + คืนทุน + กราฟ)
  List<MoneyEntry> _every = const []; // ทุกรายการ (เงินสะสม · รอบ 24)
  double _opening = 0;
  String? _filter; // แท็บรายการ: กรองหมวด
  List<Subscription> _subs = const [];
  List<Investment> _invs = const [];
  double? _budget;
  List<(Project, ProjectPayment)> _pending = const []; // งวดงานรอรับ (ไหลมาจากโปรเจกต์)

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cal = CalendarScope.of(context);
    if (cal != _cal) {
      _repo?.removeListener(_load);
      _cal = cal;
      _repo = cal.workRepo..addListener(_load);
      _load();
    }
  }

  @override
  void dispose() {
    _repo?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final repo = _repo!;
    final m = _month;
    final from = DateTime(m.year - 1, m.month + 1, 1);
    final to = DateTime(m.year, m.month + 1, 0);
    // เงินลงทุนคิดจากรายรับทั้งหมด (ไม่ใช่แค่ 12 เดือน)
    final all = await repo.entries(DateTime(2000), DateTime(2100));
    final subs = await repo.subscriptions();
    final invs = await repo.investments();
    final budget = double.tryParse(await _cal!.getSetting(subBudgetKey) ?? '');
    final opening = double.tryParse(await repo.workSetting(moneyOpeningKey) ?? '') ?? 0;
    final projects = await repo.projects();
    final pays = {for (final pj in projects) pj.id: await repo.payments(pj.id)};
    if (!mounted) return;
    setState(() {
      _every = all;
      _opening = opening;
      _all = [for (final e in all) if (!e.day.isBefore(from) && !e.day.isAfter(to) || e.investmentId != null) e];
      _subs = subs;
      _invs = invs;
      _budget = budget;
      _pending = pendingPayments(projects, pays);
    });
  }

  void _shift(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _filter = null;
    });
    _load();
  }

  Future<void> _export() async {
    final rows = [for (final e in _all) if (e.day.year == _month.year && e.day.month == _month.month) e];
    try {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory(p.join(dir.path, 'NoirManager'));
      await folder.create(recursive: true);
      final file = File(p.join(folder.path, 'money_${_month.year}-${_month.month.toString().padLeft(2, '0')}.csv'));
      await file.writeAsString('﻿${moneyCsv(rows)}'); // BOM = Excel อ่านไทยถูก
      if (mounted) showToast(context, 'ส่งออกแล้ว · ${file.path}');
    } catch (e) {
      if (mounted) showToast(context, 'ส่งออกไม่ได้: $e');
    }
  }

  Future<void> _editBudget() async {
    final c = TextEditingController(text: _budget == null ? '' : formatAmount(_budget!));
    final ok = await showMiniForm<bool>(
      context,
      (ctx) => MiniForm(
        title: 'งบค่าบริการต่อเดือน',
        primaryLabel: 'บันทึก',
        onPrimary: () => Navigator.pop(ctx, true),
        onSecondary: () => Navigator.pop(ctx, false),
        children: [
          MiniBigField(key: const Key('budget'), controller: c, hint: '฿ 1,000', money: true),
        ],
      ),
    );
    if (ok != true) return;
    // เก็บเป็นตัวเลขล้วน ("1,000" / "500+500" → 1000) · ว่าง = ไม่ตั้งงบ
    final v = parseAmount(c.text);
    await _cal!.setSetting(subBudgetKey, v == null || v <= 0 ? '' : '$v');
    await _load();
  }

  /// ยอดตั้งต้นของเงินสะสม (เงินที่มีก่อนเริ่มจด)
  Future<void> _editOpening() async {
    final t = await askText(context,
        title: 'ยอดตั้งต้น (เงินที่มีก่อนเริ่มจด)', label: 'บาท', initial: _opening == 0 ? '' : formatAmount(_opening), confirmLabel: 'บันทึก');
    if (t == null) return;
    final v = parseAmount(t) ?? 0;
    await _repo!.saveWorkSetting(moneyOpeningKey, v == 0 ? null : '$v');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.noir;
    final repo = _repo!;
    final sum = monthSummary(_all, _month);
    final monthRows = [for (final e in _all) if (e.day.year == _month.year && e.day.month == _month.month) e];
    final today = DateTime.now();
    final view = widget.view;
    final withMonth = view == MoneyView.overview || view == MoneyView.entries;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 24, 32), children: [
      if (withMonth) ...[
      // จอแคบ: ปุ่มจดรายการตกไปบรรทัดล่าง แทนที่จะล้นขวา
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 4, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'เดือนก่อน', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
          Flexible(
            child: Text(thaiMonthYear(_month),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: c.text)),
          ),
          IconButton(tooltip: 'เดือนถัดไป', onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right)),
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'ส่งออก CSV', onPressed: _export, icon: const Icon(Icons.file_download_outlined)),
          FilledButton.icon(
            key: const Key('money-add'),
            onPressed: () => editEntryForm(context, repo, day: _month.month == today.month && _month.year == today.year ? today : _month),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('จดรายการ'),
          ),
        ]),
      ]),
      const SizedBox(height: 8),
      ],
      if (view == MoneyView.overview) ...[
      Wrap(spacing: 12, runSpacing: 12, children: [
        _kpi(c, 'รายรับ', baht(sum.income), c.good, key: 'kpi-in'),
        _kpi(c, 'รายจ่าย', baht(sum.expense), c.bad, key: 'kpi-out'),
        _kpi(c, 'คงเหลือเดือนนี้', baht(sum.net), sum.net >= 0 ? c.text : c.bad, key: 'kpi-net'),
        _totalKpi(c),
      ]),
      const SizedBox(height: 16),
      _todoCard(context, c, repo, today),
      const SizedBox(height: 16),
      _catCard(c, sum),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('6 เดือนล่าสุด', style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
            const SizedBox(height: 8),
            SizedBox(height: 120, child: CustomPaint(painter: _Bars(lastMonths(_all, _month), c.good, c.bad, c.muted))),
          ]),
        ),
      ),
      ],
      if (view == MoneyView.entries) ...[
      // รอบ 24: แถบรวม รับ · จ่าย · คงเหลือ + กรองหมวด (เห็นยอดรวมหมวดนั้น)
      Container(
        key: const Key('money-sumbar'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
        child: Wrap(spacing: 18, runSpacing: 4, children: [
          Text.rich(TextSpan(children: [const TextSpan(text: 'รายรับ '), TextSpan(text: baht(sum.income), style: TextStyle(color: c.good, fontWeight: FontWeight.w600))])),
          Text.rich(TextSpan(children: [const TextSpan(text: 'รายจ่ายรวม '), TextSpan(text: baht(sum.expense), style: TextStyle(color: c.bad, fontWeight: FontWeight.w600))])),
          Text.rich(TextSpan(children: [const TextSpan(text: 'คงเหลือ '), TextSpan(text: baht(sum.net), style: const TextStyle(fontWeight: FontWeight.w600))])),
          Text('${monthRows.length} รายการ', style: TextStyle(color: c.muted)),
        ]),
      ),
      const SizedBox(height: 10),
      if (monthRows.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceChip(
            key: const Key('money-filter-all'),
            showCheckmark: false,
            label: const Text('ทั้งหมด'),
            selected: _filter == null,
            onSelected: (_) => setState(() => _filter = null),
          ),
          for (final cat in {for (final e in monthRows) e.category})
            ChoiceChip(
              key: ValueKey('money-filter-$cat'),
              showCheckmark: false,
              label: Text(() {
                final out = monthRows.where((e) => e.category == cat && e.kind == MoneyKind.expense).fold(0.0, (a, e) => a + e.amount);
                return out > 0 ? '$cat  ${baht(out)}' : cat;
              }()),
              selected: _filter == cat,
              onSelected: (_) => setState(() => _filter = _filter == cat ? null : cat),
            ),
        ]),
      const SizedBox(height: 6),
      if (monthRows.isEmpty) Text('ยังไม่มี · กด "จดรายการ"', style: TextStyle(fontSize: 12, color: c.muted)),
      for (final e in monthRows)
        if (_filter == null || e.category == _filter) _entryRow(context, c, repo, e),
      ],
      if (view == MoneyView.subs) _subsCard(context, c, repo, today),
      if (view == MoneyView.invest) _invCard(context, c, repo, today),
    ]);
  }

  /// ต้องจัดการ: ค่าบริการเลย/ใกล้วันตัด · งวดงานที่ครบภายใน 14 วัน (หรือเลยแล้ว) · ติ๊กได้เลย
  Widget _todoCard(BuildContext context, NoirColors c, WorkRepository repo, DateTime today) {
    final thisMonth = DateTime(today.year, today.month);
    final bills = billsToHandle(_subs, _all, thisMonth, today);
    final soon = DateTime(today.year, today.month, today.day + 14);
    final pays = [for (final x in _pending) if (x.$2.due != null && !x.$2.due!.isAfter(soon)) x];
    Widget tag(String t, Color col) => Container(
          width: 74,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: col.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(99)),
          child: Text(t, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: col)),
        );
    return Card(
      key: const Key('money-todo'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('ต้องจัดการ', style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
          if (bills.isEmpty && pays.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('ไม่มีอะไรค้าง ✓', style: TextStyle(fontSize: 12, color: c.muted)),
            ),
          for (final (s, st) in bills)
            Row(children: [
              tag(st == BillState.overdue ? 'เลยวันตัด' : 'ใกล้ตัด', st == BillState.overdue ? c.bad : c.warn),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${s.name} · ตัดวันที่ ${billDateIn(s, thisMonth)!.day}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text)),
              ),
              Text(s.amount == null ? '—' : baht(s.amount!), style: TextStyle(fontSize: 12, color: c.muted)),
              Checkbox(key: ValueKey('todo-sub-${s.id}'), value: false, onChanged: (_) => payBill(context, repo, s, thisMonth)),
            ]),
          for (final (pj, x) in pays)
            Row(children: [
              tag('งวดงาน', c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${pj.name} · ${x.label} · ครบ ${thaiShortDate(x.due!)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: x.due!.isBefore(DateTime(today.year, today.month, today.day)) ? c.bad : c.text)),
              ),
              Text(baht(x.amount), style: TextStyle(fontSize: 12, color: c.muted)),
              Checkbox(key: ValueKey('todo-pay-${x.id}'), value: false, onChanged: (_) => togglePaymentReceived(repo, pj, x, true)),
            ]),
        ]),
      ),
    );
  }

  /// จ่ายไปกับอะไร (5 หมวดแรก)
  Widget _catCard(NoirColors c, MonthSummary sum) {
    final top = sum.byCategory.take(5).toList();
    final max = top.isEmpty ? 1.0 : top.first.$2;
    final colors = [c.bad, c.warn, c.accent, c.good, c.muted];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('จ่ายไปกับอะไร', style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
          if (top.isEmpty) Text('ยังไม่มีรายจ่ายเดือนนี้', style: TextStyle(fontSize: 12, color: c.muted)),
          for (final (i, (cat, v)) in top.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                SizedBox(width: 96, child: Text(cat, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.text))),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: v / max, minHeight: 8, backgroundColor: c.surface2, color: colors[i]),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 76, child: Text(baht(v), textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: c.muted))),
              ]),
            ),
        ]),
      ),
    );
  }

  /// เงินสะสม = ยอดตั้งต้น + คงเหลือทุกเดือนจนถึงเดือนนี้ · เดือนอนาคต = คาดการณ์ · แตะ = ใส่ยอดตั้งต้น
  Widget _totalKpi(NoirColors c) {
    final total = cumulativeBalance(_every, _month, opening: _opening);
    final prev = cumulativeBalance(_every, DateTime(_month.year, _month.month - 1), opening: _opening);
    final now = DateTime.now();
    final future = _month.isAfter(DateTime(now.year, now.month));
    return InkWell(
      key: const Key('kpi-total'),
      borderRadius: BorderRadius.circular(12),
      onTap: _editOpening,
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: c.navBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.accent.withValues(alpha: 0.6))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(future ? 'เงินสะสม · คาดการณ์' : 'เงินสะสม', style: TextStyle(fontSize: 12, color: future ? c.warn : c.muted)),
          const SizedBox(height: 4),
          Text(baht(total), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: total >= 0 ? c.text : c.bad)),
          Text('ยกมา ${baht(prev)} + เดือนนี้ ${baht(total - prev)}', style: TextStyle(fontSize: 11, color: c.muted)),
        ]),
      ),
    );
  }

  Widget _kpi(NoirColors c, String k, String v, Color color, {required String key}) => Container(
        width: 200,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: TextStyle(fontSize: 12, color: c.muted)),
          Text(v, key: Key(key), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color)),
        ]),
      );

  Widget _subsCard(BuildContext context, NoirColors c, WorkRepository repo, DateTime today) {
    final active = _subs.where((s) => s.active).toList();
    final perMonth = subscriptionsPerMonth(_subs);
    final over = _budget != null && perMonth > _budget!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('ค่าบริการ', style: TextStyle(fontWeight: FontWeight.w600, color: c.text))),
            ActionChip(
              key: const Key('budget-chip'),
              label: Text(_budget == null ? 'ตั้งงบ' : 'ใช้ ${baht(perMonth)} / ${baht(_budget!)}'),
              labelStyle: TextStyle(fontSize: 12, color: over ? c.warn : c.muted),
              onPressed: _editBudget,
            ),
            IconButton(
                key: const Key('sub-add'),
                tooltip: 'เพิ่มค่าบริการ',
                onPressed: () => editSubscriptionForm(context, repo),
                icon: const Icon(Icons.add)),
          ]),
          if (_budget != null && _budget! > 0) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (perMonth / _budget!).clamp(0, 1).toDouble(),
                minHeight: 6,
                backgroundColor: c.surface2,
                color: over ? c.warn : c.good,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text('ติ๊ก = ตัดเงินแล้วเดือนนี้ (ลงรายจ่ายให้) · ยอดเปลี่ยน = ส้ม · ใกล้ตัด 3 วัน = เตือน',
              style: TextStyle(fontSize: 11, color: c.muted)),
          if (_subs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('ยังไม่มี · เช่น Adobe · บริการ AI · โดเมน', style: TextStyle(fontSize: 12, color: c.muted)),
            ),
          for (final s in [...active, ..._subs.where((s) => !s.active)]) _subRow(context, c, repo, s, today),
        ]),
      ),
    );
  }

  Widget _subRow(BuildContext context, NoirColors c, WorkRepository repo, Subscription s, DateTime today) {
    final (state, paid) = billState(s, _all, _month, today);
    final (text, color) = switch (state) {
      BillState.paid => ('ตัดแล้ว', c.good),
      BillState.changed => ('ยอดเปลี่ยน ${baht(paid!.amount)}', c.warn),
      BillState.overdue => ('เลยวันตัด', c.bad),
      BillState.dueSoon => ('ใกล้ตัด', c.warn),
      BillState.later => ('ตัดวันที่ ${s.billDay}', c.muted),
      BillState.notThisMonth => ('รายปี · ${thaiMonthsShort[(s.billMonth ?? 1) - 1]}', c.muted),
    };
    final done = paid != null;
    Future<void> menu(Offset at) async {
      final v = await showContextMenuAt<String>(context, at, [
        ctxItem('edit', Icons.edit_outlined, 'แก้ไข'),
        ctxItem('delete', Icons.delete_outline, 'ลบ', danger: true),
      ]);
      if (v == 'edit' && context.mounted) await editSubscriptionForm(context, repo, sub: s);
      if (v == 'delete') await repo.deleteSubscription(s.id);
    }

    return GestureDetector(
      onSecondaryTapUp: (e) => menu(e.globalPosition),
      onLongPressStart: (e) => menu(e.globalPosition),
      child: Opacity(
        opacity: s.active ? 1 : 0.45,
        child: Row(children: [
          Checkbox(
            key: ValueKey('sub-paid-${s.id}'),
            value: done,
            onChanged: !s.active || state == BillState.notThisMonth && !done
                ? null
                : (v) async {
                    if (v == true) {
                      await payBill(context, repo, s, _month);
                    } else if (paid != null) {
                      await repo.deleteEntry(paid.id);
                    }
                  },
          ),
          Expanded(child: Text(s.name, style: TextStyle(color: c.text))),
          Text(text, style: TextStyle(fontSize: 12, color: color)),
          const SizedBox(width: 10),
          SizedBox(
            width: 72,
            child: Text(s.amount == null ? '—' : baht(s.amount!), textAlign: TextAlign.right, style: TextStyle(color: c.text)),
          ),
        ]),
      ),
    );
  }

  Widget _invCard(BuildContext context, NoirColors c, WorkRepository repo, DateTime today) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('เงินลงทุน → คืนทุน', style: TextStyle(fontWeight: FontWeight.w600, color: c.text))),
              IconButton(
                  key: const Key('inv-add'),
                  tooltip: 'เพิ่มเงินลงทุน',
                  onPressed: () => editInvestmentForm(context, repo),
                  icon: const Icon(Icons.add)),
            ]),
            if (_invs.isEmpty)
              Text('เช่น คอมสตรีม · อุปกรณ์ · ทุนโปรเจกต์ · รายรับที่ติ๊ก "ช่วยคืนทุน" จะนับคืนให้',
                  style: TextStyle(fontSize: 12, color: c.muted)),
            for (final inv in _invs)
              () {
                final pb = paybackOf(inv, _all, today);
                Future<void> menu(Offset at) async {
                  final v = await showContextMenuAt<String>(context, at, [
                    ctxItem('edit', Icons.edit_outlined, 'แก้ไข'),
                    ctxItem('delete', Icons.delete_outline, 'ลบ', danger: true),
                  ]);
                  if (v == 'edit' && context.mounted) await editInvestmentForm(context, repo, inv: inv);
                  if (v == 'delete') await repo.deleteInvestment(inv.id);
                }

                return GestureDetector(
                  key: ValueKey('inv-${inv.id}'),
                  onSecondaryTapUp: (e) => menu(e.globalPosition),
                  onLongPressStart: (e) => menu(e.globalPosition),
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(child: Text(inv.name, style: TextStyle(fontWeight: FontWeight.w600, color: c.text))),
                        Text('ลงทุน ${baht(inv.amount)}', style: TextStyle(fontSize: 12, color: c.muted)),
                      ]),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: pb.ratio, minHeight: 6, backgroundColor: c.surface, color: c.accent),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        pb.ratio >= 1
                            ? 'คืนทุนแล้ว 🎉'
                            : 'คืนแล้ว ${baht(pb.returned)} (${(pb.ratio * 100).round()}%)'
                                '${pb.eta == null ? '' : ' · ตามอัตราตอนนี้ ≈ ${thaiMonthYear(pb.eta!)}'}',
                        style: TextStyle(fontSize: 12, color: c.muted),
                      ),
                    ]),
                  ),
                );
              }(),
          ]),
        ),
      );

  Widget _entryRow(BuildContext context, NoirColors c, WorkRepository repo, MoneyEntry e) {
    Future<void> menu(Offset at) async {
      final v = await showContextMenuAt<String>(context, at, [
        ctxItem('edit', Icons.edit_outlined, 'แก้ไข'),
        ctxItem('delete', Icons.delete_outline, 'ลบ', danger: true),
      ]);
      if (v == 'edit' && context.mounted) await editEntryForm(context, repo, entry: e);
      if (v == 'delete') await repo.deleteEntry(e.id);
    }

    final inc = e.kind == MoneyKind.income;
    return GestureDetector(
      onSecondaryTapUp: (x) => menu(x.globalPosition),
      onLongPressStart: (x) => menu(x.globalPosition),
      child: InkWell(
        key: ValueKey('money-${e.id}'),
        onTap: () => editEntryForm(context, repo, entry: e),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: Row(children: [
            SizedBox(width: 70, child: Text(thaiShortDate(e.day), style: TextStyle(fontSize: 12, color: c.muted))),
            Expanded(
              child: Text('${e.category}${e.note == null ? '' : ' · ${e.note}'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text)),
            ),
            Text('${inc ? '+' : '-'}${baht(e.amount)}', style: TextStyle(fontWeight: FontWeight.w600, color: inc ? c.good : c.bad)),
          ]),
        ),
      ),
    );
  }
}

/// แท่งรายรับ (เขียว) / รายจ่าย (แดง) 6 เดือน
class _Bars extends CustomPainter {
  _Bars(this.data, this.inc, this.exp, this.label);
  final List<(DateTime, double, double)> data;
  final Color inc, exp, label;

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = data.fold(1.0, (m, d) => [m, d.$2, d.$3].reduce((a, b) => a > b ? a : b));
    final h = size.height - 18;
    final slot = size.width / data.length;
    final bw = (slot * 0.28).clamp(4.0, 22.0);
    for (final (i, d) in data.indexed) {
      final x = slot * i + slot / 2;
      final hi = h * d.$2 / maxV, he = h * d.$3 / maxV;
      final r = Radius.circular(bw / 3);
      canvas.drawRRect(RRect.fromLTRBAndCorners(x - bw - 1, h - hi, x - 1, h, topLeft: r, topRight: r), Paint()..color = inc);
      canvas.drawRRect(RRect.fromLTRBAndCorners(x + 1, h - he, x + bw + 1, h, topLeft: r, topRight: r), Paint()..color = exp);
      final tp = TextPainter(
        text: TextSpan(text: thaiMonthsShort[d.$1.month - 1], style: TextStyle(fontSize: 10, color: label)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, h + 4));
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.data != data;
}

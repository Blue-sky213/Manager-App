/// การ์ดเงินในหน้าวันนี้ (รอบ 24): จ่ายวันนี้ · คงเหลือเดือนนี้ · เงินสะสม · บิลที่ต้องจัดการ · จดรายการเร็ว
library;

import 'package:flutter/material.dart';

import '../calendar/calendar_repository.dart';
import '../theme/noir_colors.dart';
import 'money_calc.dart';
import 'money_forms.dart';
import 'money_models.dart';
import 'work_repository.dart';

class TodayMoneyCard extends StatefulWidget {
  const TodayMoneyCard({super.key});

  @override
  State<TodayMoneyCard> createState() => _TodayMoneyCardState();
}

class _TodayMoneyCardState extends State<TodayMoneyCard> {
  WorkRepository? _repo;
  List<MoneyEntry> _all = const [];
  List<Subscription> _subs = const [];
  double _opening = 0;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = CalendarScope.of(context).workRepo;
    if (r != _repo) {
      _repo?.removeListener(_load);
      _repo = r..addListener(_load);
      _load();
    }
  }

  @override
  void dispose() {
    _repo?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final r = _repo!;
    final all = await r.entries(DateTime(2000), DateTime(2100));
    final subs = await r.subscriptions();
    final opening = double.tryParse(await r.workSetting(moneyOpeningKey) ?? '') ?? 0;
    if (!mounted) return;
    setState(() {
      _all = all;
      _subs = subs;
      _opening = opening;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final c = context.noir;
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final (_, spent) = daySums(_all, now);
    final sum = monthSummary(_all, month);
    final total = cumulativeBalance(_all, month, opening: _opening);
    final bills = billsToHandle(_subs, _all, month, now);
    Widget kpi(String k, String v, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k, style: TextStyle(fontSize: 11, color: c.muted)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color))),
            ]),
          ),
        );
    return Card(
      key: const Key('today-money'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('เงินวันนี้', style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
          const SizedBox(height: 8),
          Row(children: [
            kpi('จ่ายวันนี้', baht(spent), c.bad),
            const SizedBox(width: 6),
            kpi('คงเหลือเดือนนี้', baht(sum.net), sum.net >= 0 ? c.text : c.bad),
            const SizedBox(width: 6),
            kpi('เงินสะสม', baht(total), total >= 0 ? c.text : c.bad),
          ]),
          for (final (s, st) in bills.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('${st == BillState.overdue ? 'เลยวันตัด' : 'ใกล้ตัด'} · ${s.name}${s.amount == null ? '' : ' ${baht(s.amount!)}'}',
                  style: TextStyle(fontSize: 13, color: st == BillState.overdue ? c.bad : c.warn)),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              key: const Key('today-money-out'),
              onPressed: () => editEntryForm(context, _repo!, day: now),
              icon: const Icon(Icons.remove, size: 18),
              label: const Text('จดรายจ่าย'),
            ),
            OutlinedButton.icon(
              key: const Key('today-money-in'),
              onPressed: () => editEntryForm(context, _repo!, day: now, kind: MoneyKind.income),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('จดรายรับ'),
            ),
          ]),
        ]),
      ),
    );
  }
}

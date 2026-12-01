/// หัวหน้าแบบเดียวกันทุกเมนู (รอบ 9A): กลุ่ม (เล็ก) → ชื่อหน้า (ใหญ่) → แท็บย่อย · ปุ่มหลักมุมขวา
/// รอบ 25 (นัวร์อนุมัติ v3 · มือถือ M2): จอคอมกว้าง แท็บอยู่คอลัมน์ข้างแถบซ้าย → หัวหน้า = "กลุ่ม › หน้า" + ชื่อแท็บที่เปิด
/// จอแคบ = ชื่อหน้าพี่น้องแตะสลับ + แท็บตัวหนังสือขีดเส้นใต้ ขึ้นบรรทัดใหม่เอง (ไม่มีเลื่อนข้าง)
library;

import 'package:flutter/material.dart';

import '../shell/app_nav.dart' show PageTabsEntry, SectionScope, pageTabs;
import '../theme/noir_colors.dart';

class MenuHeader extends StatelessWidget {
  const MenuHeader({super.key, required this.group, required this.title, this.tabs, this.action});

  final String group;
  final String title;

  /// แท็บย่อย (แท็บแรก = ภาพรวม)
  final Widget? tabs;

  /// ปุ่มหลักของหน้า (เช่น ＋ โปรเจกต์)
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.noir;
    final scope = SectionScope.maybeOf(context);
    if (scope != null && scope.sideTabs) return _side(c, scope);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // จอเตี้ย: แถบล่างบอกกลุ่มอยู่แล้ว → ตัดบรรทัดชื่อกลุ่มให้เนื้อหาได้ที่
              if (MediaQuery.sizeOf(context).height >= 500) Text(scope?.groupLabel ?? group, style: TextStyle(fontSize: 12, color: c.muted)),
              _titles(context, c),
            ]),
          ),
          ?action,
        ]),
        if (tabs != null) ...[const SizedBox(height: 8), tabs!],
      ]),
    );
  }

  /// จอคอมกว้าง: แท็บอยู่คอลัมน์ข้าง ๆ แล้ว → หัวหน้าบอกแค่ว่าอยู่ตรงไหน
  Widget _side(NoirColors c, SectionScope scope) {
    final g = scope.groupLabel ?? group;
    final crumb = scope.sections.length > 1 ? '$g › $title' : (g == title ? '' : g);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (crumb.isNotEmpty) Text(crumb, style: TextStyle(fontSize: 12, color: c.muted)),
              ListenableBuilder(
                listenable: pageTabs,
                builder: (context, _) {
                  final e = pageTabs[scope.current];
                  final t = e == null || e.index < 0 || e.index >= e.labels.length ? title : e.labels[e.index];
                  return Text(t, key: const Key('page-title'), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: c.text));
                },
              ),
            ]),
          ),
          ?action,
        ]),
        ?tabs, // ยังต้องอยู่ในต้นไม้เพื่อแจ้งแท็บให้คอลัมน์ (ตัวมันเองไม่วาดอะไร)
      ]),
    );
  }

  /// ชื่อหน้า + หน้าพี่น้องในกลุ่มเดียวกัน (กดสลับได้ · รอบ 24) · ไม่ตัดบรรทัดกลางชื่อ (M2)
  Widget _titles(BuildContext context, NoirColors c) {
    final big = TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: c.text);
    final scope = SectionScope.maybeOf(context);
    if (scope == null || scope.sections.length < 2) return Text(title, style: big);
    return Wrap(spacing: 18, crossAxisAlignment: WrapCrossAlignment.end, children: [
      for (final s in scope.sections)
        s == scope.current
            ? Text(title, style: big, softWrap: false)
            : InkWell(
                key: ValueKey('section-$s'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => scope.onSelect(s),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(s, softWrap: false, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: c.muted)),
                ),
              ),
    ]);
  }
}

/// แท็บย่อย · รอบ 25: ตัวหนังสือขีดเส้นใต้ ยาวแล้วขึ้นบรรทัดใหม่ (มือถือเลื่อนแนวตั้งอย่างเดียว)
/// จอคอมกว้าง = ไม่วาดเอง · แจ้งแท็บไปที่ [pageTabs] ให้คอลัมน์ข้างแถบซ้ายโชว์แทน
class MenuTabs<T> extends StatefulWidget {
  const MenuTabs({super.key, required this.value, required this.items, required this.onChanged});

  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  @override
  State<MenuTabs<T>> createState() => _MenuTabsState<T>();
}

// 1 หน้า = MenuTabs 1 ตัว (ทะเบียนใช้ชื่อหน้าเป็นกุญแจ · 2 ตัวในหน้าเดียวจะทับกัน)
class _MenuTabsState<T> extends State<MenuTabs<T>> {
  String? _section;

  void _publish(String section) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      pageTabs.put(
        section,
        PageTabsEntry(
          owner: this,
          labels: [for (final (_, l) in widget.items) l],
          index: widget.items.indexWhere((e) => e.$1 == widget.value),
          select: (i) => widget.onChanged(widget.items[i].$1),
        ),
      );
    });
  }

  @override
  void dispose() {
    if (_section case final s?) pageTabs.remove(s, this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = SectionScope.maybeOf(context);
    if (scope != null) {
      _section = scope.current;
      _publish(scope.current);
      if (scope.sideTabs) return const SizedBox.shrink();
    }
    final c = context.noir;
    // จอเตี้ย (มือถือแนวนอน) = แท็บเตี้ยลง ไม่ให้หัวหน้ากินที่เนื้อหาจนล้น
    final short = MediaQuery.sizeOf(context).height < 500;
    // เตี้ยมาก + แท็บเยอะ (มือถือแนวนอน) → ปุ่มเดียว "แท็บที่เปิด ▾" ไม่ให้แท็บหลายบรรทัดดันเนื้อหาจนล้น
    if (short && widget.items.length > 4) {
      final cur = widget.items.firstWhere((e) => e.$1 == widget.value, orElse: () => widget.items.first).$2;
      return Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<T>(
          key: const Key('tabs-menu'),
          tooltip: 'เลือกแท็บ',
          onSelected: widget.onChanged,
          itemBuilder: (_) => [for (final (v, label) in widget.items) PopupMenuItem(value: v, child: Text(label))],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(cur, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text)),
              Icon(Icons.expand_more, size: 18, color: c.muted),
            ]),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
      child: Wrap(spacing: 18, runSpacing: 2, children: [
        for (final (v, label) in widget.items)
          InkWell(
            key: ValueKey('tab-$label'),
            onTap: () => widget.onChanged(v),
            child: Container(
              constraints: BoxConstraints(minHeight: short ? 0 : 44), // พื้นที่แตะพอสำหรับนิ้ว
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(vertical: short ? 6 : 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: v == widget.value ? c.accent : Colors.transparent, width: 2)),
              ),
              child: Text(label,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: 14,
                      color: v == widget.value ? c.text : c.muted,
                      fontWeight: v == widget.value ? FontWeight.w600 : FontWeight.w400)),
            ),
          ),
      ]),
    );
  }
}

import 'package:flutter/widgets.dart';

/// คำขอ "เปิดปฏิทินที่วันนี้" จากหน้าอื่น (เช่น แตะวันสอบในหน้าวิชา)
///
/// ตัวเดียวทั้งแอป: shell สลับไปเมนูปฏิทิน · หน้าปฏิทินเลื่อนไปวันนั้น
/// ใช้ ChangeNotifier ไม่ใช่ ValueNotifier เพราะกดวันเดิมซ้ำก็ต้องพาไปอีกครั้ง
class CalendarJump extends ChangeNotifier {
  DateTime? day;

  void go(DateTime d) {
    day = DateTime(d.year, d.month, d.day);
    notifyListeners();
  }
}

final calendarJump = CalendarJump();

/// คำขอ "เปิดวิชานี้" จากหน้าอื่น (เช่น คลิกคาบเรียนในปฏิทิน) → shell สลับไปเมนูวิชา · หน้าวิชาเปิดวิชานั้น
class SubjectJump extends ChangeNotifier {
  int? subjectId;

  void go(int id) {
    subjectId = id;
    notifyListeners();
  }
}

final subjectJump = SubjectJump();

/// ย้อนกลับของทั้งแอป (เมาส์ปุ่ม 4 / ปุ่ม "กลับ") หลังปิดหน้าที่เปิดซ้อนไม่ได้แล้ว
/// ตัวที่ลงทะเบียนทีหลังได้ลองก่อน (หน้า → shell) · คืน true = จัดการแล้ว
class AppBack {
  final _handlers = <bool Function()>[];

  void add(bool Function() h) => _handlers.add(h);
  void remove(bool Function() h) => _handlers.remove(h);

  bool handle() {
    for (final h in _handlers.reversed.toList()) {
      if (h()) return true;
    }
    return false;
  }
}

final appBack = AppBack();

/// ไปข้างหน้า (เมาส์ปุ่ม 5): ย้อนกลับครั้งไหน ทำซ้ำกลับไปหน้านั้นได้
/// ตัวที่ย้อนกลับฝากวิธี "กลับไปที่เดิม" ไว้ · ผู้ใช้ไปหน้าใหม่เอง → ล้างทิ้ง (เหมือนเว็บเบราว์เซอร์)
class AppForward {
  final _stack = <VoidCallback>[];

  bool get canForward => _stack.isNotEmpty;
  void push(VoidCallback redo) => _stack.add(redo);
  void clear() => _stack.clear();

  bool handle() {
    if (_stack.isEmpty) return false;
    _stack.removeLast()();
    return true;
  }
}

final appForward = AppForward();

/// ตำแหน่งเมาส์ล่าสุดที่กด (ทั้งแอป) · คลิกซ้ายที่งานใช้เปิดเมนูตรงตำแหน่งนั้น
Offset lastPointerDown = Offset.zero;

/// ชื่อเมนูที่เปิดอยู่ · หน้าที่ซ่อนอยู่ใน IndexedStack ใช้เช็กว่าตัวเองกำลังโชว์ไหม
final currentTab = ValueNotifier<String>('วันนี้');

/// เมนูที่ผู้ใช้ซ่อน (ชื่อเมนู) · ตั้งค่า › เมนู · เก็บใน setting [hiddenMenusKey] คั่นด้วย ,
final hiddenMenus = ValueNotifier<Set<String>>(const {});
const hiddenMenusKey = 'hidden_menus';

/// เมนูที่ซ่อนได้ (เมนูหลักอื่นซ่อนไม่ได้)
const hideableMenus = {'งาน', 'เงิน'};

/// หน้าย่อยในกลุ่มเดียวกัน (รอบ 24): หัวหน้า ([MenuHeader]) โชว์ชื่อหน้าพี่น้องให้กดสลับได้
/// รอบ 25: [sideTabs] = จอคอมกว้าง → แท็บย้ายไปคอลัมน์ที่ 2 ข้างแถบซ้าย (หัวหน้าไม่โชว์แท็บซ้ำ)
class SectionScope extends InheritedWidget {
  const SectionScope({
    super.key,
    required this.sections,
    required this.current,
    required this.onSelect,
    this.groupLabel,
    this.sideTabs = false,
    required super.child,
  });

  final List<String> sections;
  final String current;
  final ValueChanged<String> onSelect;
  final String? groupLabel;
  final bool sideTabs;

  static SectionScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SectionScope>();

  @override
  bool updateShouldNotify(SectionScope old) =>
      old.current != current || old.sections.join() != sections.join() || old.sideTabs != sideTabs || old.groupLabel != groupLabel;
}

/// แท็บของหน้าหนึ่ง (รอบ 25) · หน้าแจ้งเอง ([MenuTabs]) → คอลัมน์แท็บของ shell อ่านไปโชว์
class PageTabsEntry {
  const PageTabsEntry({required this.owner, required this.labels, required this.index, required this.select});
  final Object owner;
  final List<String> labels;
  final int index;
  final ValueChanged<int> select;
}

/// ทะเบียนแท็บของทุกหน้า (ชื่อหน้า → แท็บ) · ตัวเดียวทั้งแอปเหมือน [currentTab]
class PageTabs extends ChangeNotifier {
  final _m = <String, PageTabsEntry>{};

  PageTabsEntry? operator [](String section) => _m[section];

  void put(String section, PageTabsEntry e) {
    final old = _m[section];
    _m[section] = e;
    // แจ้งเฉพาะตอนที่เห็นต่างจริง (กัน rebuild วน)
    if (old == null || old.index != e.index || old.labels.join('|') != e.labels.join('|')) notifyListeners();
  }

  void remove(String section, Object owner) {
    if (_m[section]?.owner != owner) return;
    _m.remove(section);
    // เรียกตอนหน้าถูกทิ้ง (ต้นไม้ล็อกอยู่) → แจ้งหลังเฟรมแทน ไม่ให้คอลัมน์ค้างแท็บของหน้าที่หายไป
    WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
  }
}

final pageTabs = PageTabs();

/// การเงิน (รอบ 8D): รายรับ / รายจ่าย · ค่าบริการรายเดือน (ติ๊กตัดเงินแล้ว) · เงินลงทุน → คืนทุน
library;

import 'dart:convert';

enum MoneyKind { income, expense }

class MoneyEntry {
  const MoneyEntry({
    this.id = 0,
    required this.day,
    required this.kind,
    required this.amount,
    required this.category,
    this.note,
    this.projectId,
    this.investmentId,
    this.subscriptionId,
  });

  final int id;
  final DateTime day;
  final MoneyKind kind;

  /// บาท (บวกเสมอ · ประเภทบอกว่าเข้า/ออก)
  final double amount;
  final String category;
  final String? note;

  /// ผูกโปรเจกต์ (รอบ 8E) · ผูกเงินลงทุน (รายรับที่ช่วยคืนทุน) · มาจากค่าบริการ (ติ๊กตัดเงินแล้ว)
  final int? projectId;
  final int? investmentId;
  final int? subscriptionId;

  double get signed => kind == MoneyKind.income ? amount : -amount;

  /// ย้ายหมวด (เปลี่ยนชื่อ / ลบหมวด / ย้ายจาก "อื่น ๆ") · [clearNote] = ล้างโน้ตที่ซ้ำกับชื่อหมวด
  MoneyEntry withCategory(String c, {bool clearNote = false}) => MoneyEntry(
        id: id,
        day: day,
        kind: kind,
        amount: amount,
        category: c,
        note: clearNote ? null : note,
        projectId: projectId,
        investmentId: investmentId,
        subscriptionId: subscriptionId,
      );
}

enum BillCycle { monthly, yearly }

/// ค่าบริการ (Adobe · AI · โดเมน ฯลฯ) · [amount] null = ยังไม่รู้ยอด (ใส่ตอนติ๊ก)
class Subscription {
  const Subscription({
    this.id = 0,
    required this.name,
    this.amount,
    this.cycle = BillCycle.monthly,
    this.billDay = 1,
    this.billMonth,
    this.active = true,
  });

  final int id;
  final String name;
  final double? amount;
  final BillCycle cycle;

  /// วันที่ตัดเงิน (1–31 · เดือนสั้นใช้วันสุดท้าย)
  final int billDay;

  /// รายปี: เดือนที่ตัด (1–12)
  final int? billMonth;
  final bool active;

  /// ต่อเดือน (รายปี ÷ 12)
  double get perMonth => (amount ?? 0) / (cycle == BillCycle.yearly ? 12 : 1);
}

/// เงินลงทุน (อุปกรณ์ · ทุนเริ่มต้นโปรเจกต์) · รายรับที่ผูกไว้ = เงินที่คืนแล้ว
class Investment {
  const Investment({this.id = 0, required this.name, required this.amount, required this.startDay, this.note});
  final int id;
  final String name;
  final double amount;
  final DateTime startDay;
  final String? note;
}

const expenseCategories = ['อาหาร', 'เดินทาง', 'ค่าบริการ', 'อุปกรณ์', 'วัสดุ / ค่าแรง', 'บ้าน', 'อื่น ๆ'];
const incomeCategories = ['งานรับจ้าง', 'งวดงาน', 'ขายของ', 'สปอนเซอร์', 'เงินเดือน', 'อื่น ๆ'];

/// หมวดที่ผู้ใช้ตั้งเอง (รอบ 24) · เก็บใน setting [moneyCatsKey] เป็น JSON {"expense": [...], "income": [...]}
const moneyCatsKey = 'money_categories';

/// ยอดตั้งต้นของเงินสะสม (เงินที่มีก่อนเริ่มจด) · setting
const moneyOpeningKey = 'money_opening';

const otherCategory = 'อื่น ๆ';

class CustomCategories {
  const CustomCategories({this.expense = const [], this.income = const []});
  final List<String> expense;
  final List<String> income;

  List<String> of(MoneyKind k) => k == MoneyKind.income ? income : expense;

  /// หมวดทั้งหมดของประเภทนั้น: ของแอป → ที่ตั้งเอง → "อื่น ๆ" ท้ายสุดเสมอ
  List<String> all(MoneyKind k) {
    final base = k == MoneyKind.income ? incomeCategories : expenseCategories;
    return [
      for (final x in base) if (x != otherCategory) x,
      for (final x in of(k)) if (!base.contains(x)) x,
      otherCategory,
    ];
  }

  CustomCategories withList(MoneyKind k, List<String> list) =>
      k == MoneyKind.income ? CustomCategories(expense: expense, income: list) : CustomCategories(expense: list, income: income);

  String encode() => jsonEncode({'expense': expense, 'income': income});

  static CustomCategories decode(String? raw) {
    if (raw == null || raw.isEmpty) return const CustomCategories();
    try {
      final j = jsonDecode(raw) as Map<String, Object?>;
      List<String> l(String k) => [for (final x in (j[k] as List?) ?? const []) '$x'];
      return CustomCategories(expense: l('expense'), income: l('income'));
    } catch (_) {
      return const CustomCategories();
    }
  }
}

/// งบค่าบริการรวมต่อเดือน (setting)
const subBudgetKey = 'sub_budget';

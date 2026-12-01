/// เว็บ: ปิดเมนูคลิกขวาของเบราว์เซอร์ (1 ธ.ค. 2026 · นัวร์เจอเมนูซ้อน 2 อัน)
/// แอปมีเมนูคลิกขวาของตัวเอง (ดูรายละเอียด · แก้ไข · ลบ) → ถ้าไม่ปิด Chrome จะเปิดเมนูของมันทับอีกอัน
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show BrowserContextMenu;

/// คืน true ถ้าปิดแล้ว · [web] ให้เทสสลับได้ (นอกเว็บไม่มีเมนูเบราว์เซอร์ = ไม่ต้องทำอะไร)
Future<bool> useAppContextMenuOnly({bool web = kIsWeb, Future<void> Function()? disable}) async {
  if (!web) return false;
  try {
    await (disable ?? BrowserContextMenu.disableContextMenu)();
    return true;
  } catch (_) {
    return false; // ปิดไม่ได้ = แค่เห็นเมนูซ้อนเหมือนเดิม ไม่ควรทำให้แอปเปิดไม่ขึ้น
  }
}

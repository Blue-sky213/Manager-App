import 'package:flutter_test/flutter_test.dart';

import 'package:noir_manager/shell/web_context_menu.dart';

void main() {
  test('เว็บ: ปิดเมนูคลิกขวาของเบราว์เซอร์ · คอม/มือถือ: ไม่แตะ · ปิดไม่ได้ก็ไม่พัง', () async {
    var calls = 0;
    Future<void> fake() async => calls++;
    expect(await useAppContextMenuOnly(web: true, disable: fake), isTrue);
    expect(calls, 1);
    expect(await useAppContextMenuOnly(web: false, disable: fake), isFalse);
    expect(calls, 1);
    expect(await useAppContextMenuOnly(web: true, disable: () async => throw StateError('x')), isFalse);
  });
}

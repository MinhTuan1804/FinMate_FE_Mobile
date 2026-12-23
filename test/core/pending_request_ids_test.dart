import 'package:finmate/core/network/pending_request_ids.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dùng lại mã khi lỗi, đổi mã khi đã xong hoặc đã quá hạn', () async {
    var now = DateTime(2026);
    final pending = PendingRequestIds(now: () => now);
    final sent = <String>[];
    Future<void> send({required bool fail}) => pending.run('k', (id) async {
          sent.add(id);
          if (fail) throw Exception('mất mạng');
        }).catchError((Object _) {});

    await send(fail: true);
    await send(fail: true);
    now = now.add(const Duration(minutes: 6));
    await send(fail: false);
    await send(fail: false);

    expect(sent[1], sent[0]);
    expect(sent[2], isNot(sent[1]));
    expect(sent[3], isNot(sent[2]));
  });
}

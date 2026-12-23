import 'package:uuid/uuid.dart';

/// Mã chống trùng cho lệnh ghi chưa có phản hồi thành công: bấm lại đúng lệnh vừa lỗi thì dùng lại mã cũ, server không ghi hai lần.
/// Mã chỉ sống [ttl]: quá lâu mà gửi nội dung giống hệt thì đó là một khoản mới.
class PendingRequestIds {
  PendingRequestIds({this.ttl = const Duration(minutes: 5), DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _now;
  final _ids = <String, ({String id, DateTime at})>{};

  Future<T> run<T>(String key, Future<T> Function(String id) send) async {
    final now = _now();
    var entry = _ids[key];
    if (entry == null || now.difference(entry.at) > ttl) {
      entry = _ids[key] = (id: const Uuid().v4(), at: now);
    }
    final result = await send(entry.id);
    _ids.remove(key);
    return result;
  }
}

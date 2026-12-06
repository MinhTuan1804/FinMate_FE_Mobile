const _groups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};
final _map = {for (final e in _groups.entries) for (final c in e.value.split('')) c: e.key};

/// Nội dung chuyển khoản cho app ngân hàng: bỏ dấu tiếng Việt, chỉ giữ chữ, số, khoảng trắng.
/// Nhiều app ngân hàng mở bằng liên kết sâu bị lỗi hoặc cắt nội dung khi có dấu / ký tự đặc biệt.
String toBankMessage(String input) {
  final out = StringBuffer();
  for (final ch in input.split('')) {
    final lower = ch.toLowerCase();
    final base = _map[lower] ?? lower;
    if (!RegExp(r'^[a-z0-9 ]$').hasMatch(base)) continue;
    out.write(ch == lower ? base : base.toUpperCase());
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

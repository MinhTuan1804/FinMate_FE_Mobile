import 'package:flutter/material.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';

/// Nhãn "Bước x/4" cho chuỗi thiết lập tài khoản mới: thiết lập ban đầu → quyền đọc thông báo → khảo sát → các khoản phải trừ.
/// Chỉ hiện khi người dùng đang đi trong chuỗi này; mở lại từng màn từ Cá nhân thì không hiện.
class FlowStepLabel extends StatelessWidget {
  const FlowStepLabel({super.key, required this.step, required this.title, this.detail});

  static const total = 4;
  final int step;
  final String title;

  /// Phần nhỏ trong bước, vd "phần 1/3".
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        label: 'Bước $step trên $total: $title${detail == null ? '' : ', $detail'}',
        excludeSemantics: true,
        child: Container(
          key: const ValueKey('flow-step-label'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: GlassColors.fieldFill,
            borderRadius: GlassRadius.roundedPill,
            border: Border.all(color: GlassColors.fieldBorder),
          ),
          child: Text(
            'Bước $step/$total · $title${detail == null ? '' : ' ($detail)'}',
            style: GlassTypography.labelCaps(color: GlassColors.slateAnchor),
          ),
        ),
      ),
    );
  }
}

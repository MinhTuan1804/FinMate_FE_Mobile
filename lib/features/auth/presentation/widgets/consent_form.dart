import 'package:flutter/material.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

/// Khung chung của hai màn đồng ý: nội dung cuộn được trên nền kính Glass,
/// ô tick bắt buộc, nút đồng ý chỉ bấm được sau khi tick.
class ConsentForm extends StatefulWidget {
  final String title;
  final List<Widget> content;
  final String checkboxLabel;
  final String acceptLabel;
  final Future<void> Function() onAccept;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const ConsentForm({
    super.key,
    required this.title,
    required this.content,
    required this.checkboxLabel,
    required this.acceptLabel,
    required this.onAccept,
    this.secondaryLabel,
    this.onSecondary,
  });

  static Widget point(BuildContext context, String label, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: text),
            ],
          ),
          style: GlassTypography.bodySm(color: GlassColors.textPrimary),
        ),
      );

  @override
  State<ConsentForm> createState() => _ConsentFormState();
}

class _ConsentFormState extends State<ConsentForm> {
  bool _checked = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onAccept();
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: GlassCard(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title, style: GlassTypography.headlineLg()),
                          const SizedBox(height: 16),
                          ...widget.content,
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _checked,
                      onChanged: _busy ? null : (v) => setState(() => _checked = v ?? false),
                      activeColor: GlassColors.ink,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _busy ? null : () => setState(() => _checked = !_checked),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            widget.checkboxLabel,
                            style: GlassTypography.bodySm(color: GlassColors.textPrimary),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _error!,
                      style: GlassTypography.bodySm(color: GlassColors.danger),
                    ),
                  ),
                const SizedBox(height: 8),
                GlassPrimaryButton(
                  label: widget.acceptLabel,
                  onPressed: _checked && !_busy ? _submit : null,
                  loading: _busy,
                ),
                if (widget.secondaryLabel != null) ...[
                  const SizedBox(height: 12),
                  GlassGhostButton(
                    label: widget.secondaryLabel!,
                    onPressed: _busy ? null : widget.onSecondary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:finmate/shared/widgets/clearable_text_field.dart';
import 'package:finmate/core/format/money.dart';

/// Hỏi phần lãi nằm trong giao dịch sắp gắn vào khoản vay (BR-23). Trả null khi người dùng hủy; 0 khi không có lãi.
Future<BigInt?> askLoanInterest(BuildContext context, {required BigInt amountCents, required String loanTitle}) =>
    showDialog<BigInt>(context: context, builder: (_) => _LoanInterestDialog(amountCents: amountCents, loanTitle: loanTitle));

class _LoanInterestDialog extends StatefulWidget {
  final BigInt amountCents;
  final String loanTitle;

  const _LoanInterestDialog({required this.amountCents, required this.loanTitle});

  @override
  State<_LoanInterestDialog> createState() => _LoanInterestDialogState();
}

class _LoanInterestDialogState extends State<_LoanInterestDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final interest = _controller.text.isEmpty ? BigInt.zero : parseAmountInput(_controller.text, allowZero: true);
    if (interest == null || interest >= widget.amountCents) {
      setState(() => _error = 'Tiền lãi phải nhỏ hơn số tiền của giao dịch.');
    } else {
      Navigator.pop(context, interest);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Ghi vào "${widget.loanTitle}"'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Số tiền ${formatVnd(widget.amountCents)}. Nếu trong đó có tiền lãi, phần lãi không trừ vào dư nợ gốc.'),
            const SizedBox(height: 12),
            ClearableTextField(
              key: const ValueKey('loan-interest-field'),
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              decoration: InputDecoration(labelText: 'Trong đó tiền lãi (nếu biết)', suffixText: '₫', errorText: _error, errorMaxLines: 2),
              onChanged: (_) => setState(() => _error = null),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
          TextButton(key: const ValueKey('loan-interest-confirm'), onPressed: _confirm, child: const Text('Gắn')),
        ],
      );
}

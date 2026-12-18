import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/text_input_rules.dart';

class CompleteOrderDialogResult {
  const CompleteOrderDialogResult({
    required this.paymentPending,
    this.paymentDueDate,
    this.paymentNotes,
  });

  final bool paymentPending;
  final DateTime? paymentDueDate;
  final String? paymentNotes;
}

Future<CompleteOrderDialogResult?> showCompleteOrderDialog(
  BuildContext context, {
  required String orderNumber,
  String notesHintText = 'e.g. Pending ₹12,500',
}) {
  return showDialog<CompleteOrderDialogResult>(
    context: context,
    builder: (_) => _CompleteOrderDialog(
      orderNumber: orderNumber,
      notesHintText: notesHintText,
    ),
  );
}

class _CompleteOrderDialog extends StatefulWidget {
  const _CompleteOrderDialog({
    required this.orderNumber,
    required this.notesHintText,
  });

  final String orderNumber;
  final String notesHintText;

  @override
  State<_CompleteOrderDialog> createState() => _CompleteOrderDialogState();
}

class _CompleteOrderDialogState extends State<_CompleteOrderDialog> {
  var _paymentPending = false;
  var _dueDate = DateTime.now().add(const Duration(days: 7));
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Complete ${widget.orderNumber}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Payment Pending?'),
              subtitle: const Text('Set a payment due date reminder'),
              value: _paymentPending,
              onChanged: (v) => setState(() => _paymentPending = v),
            ),
            if (_paymentPending) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickDueDate,
                icon: const Icon(Icons.calendar_today),
                label: Text(
                  'Due Date: ${DateFormat('dd MMM yyyy').format(_dueDate)}',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                inputFormatters: [TextInputRules.addressOrNotesFormatter],
                decoration: InputDecoration(
                  labelText: 'Payment Notes (Optional)',
                  hintText: widget.notesHintText,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            CompleteOrderDialogResult(
              paymentPending: _paymentPending,
              paymentDueDate: _paymentPending ? _dueDate : null,
              paymentNotes: _paymentPending ? _notesCtrl.text : null,
            ),
          ),
          child: const Text('Complete Order'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goods_cntrl/features/orders/view/widgets/complete_order_dialog.dart';

void main() {
  testWidgets(
    'completing order with payment pending does not throw during dialog dismissal',
    (tester) async {
      CompleteOrderDialogResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showCompleteOrderDialog(
                    context,
                    orderNumber: 'ORD-1001',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Pending 15000');
      await tester.tap(find.text('Complete Order'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(result, isNotNull);
      expect(result!.paymentPending, isTrue);
      expect(result!.paymentDueDate, isNotNull);
      expect(result!.paymentNotes, 'Pending 15000');
    },
  );
}

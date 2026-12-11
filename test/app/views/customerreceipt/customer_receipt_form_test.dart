import 'dart:async';
import 'dart:typed_data';

import 'package:cocoper_mobile/app/controllers/customerreceipt/customer_receipt_controller.dart';
import 'package:cocoper_mobile/app/models/customer_receipt.dart';
import 'package:cocoper_mobile/app/models/lookup_option.dart';
import 'package:cocoper_mobile/app/routes/app_routes.dart';
import 'package:cocoper_mobile/app/views/customerreceipt/editcustomerreceipt_view.dart';
import 'package:cocoper_mobile/app/views/customerreceipt/newcustomerreceipt_view.dart';
import 'package:cocoper_mobile/app/views/customerreceipt/customer_receipt_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  tearDown(Get.reset);

  testWidgets('new receipt loads allocated number and validates required data',
      (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Customer Receipt'), findsOneWidget);
    expect(find.text('CR-104'), findsOneWidget);
    expect(find.text('Payment Screenshot'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Select a customer.'), findsOneWidget);
    expect(find.text('Amount is required.'), findsOneWidget);
    expect(controller.saveCalls, 0);
  });

  testWidgets('customer receipt invoice mode does not offer Advance',
      (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();

    final invoiceModeDropdown = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == 'Invoice Mode',
    );
    await tester.tap(invoiceModeDropdown);
    await tester.pumpAndSettle();

    expect(find.text('Advance'), findsNothing);
    expect(find.text('Cumulative'), findsOneWidget);
    expect(find.text('Invoice by Invoice'), findsNWidgets(2));
  });

  testWidgets('failed auto-number generation can be retried', (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..numberResults = [null, 'CR-105'];

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not generate a receipt number'),
        findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    final numberField = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(numberField.controller?.text, 'CR-105');
    expect(find.textContaining('Could not generate a receipt number'),
        findsNothing);
  });

  testWidgets('new receipt is visible while number generation is pending',
      (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..numberCompleter = Completer<String?>();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pump();

    expect(find.text('New Customer Receipt'), findsOneWidget);
    expect(find.text('Receipt Number'), findsOneWidget);
    expect(controller.numberCall, 1);
    expect(
        tester
            .widgetList<TextFormField>(find.byType(TextFormField))
            .first
            .controller
            ?.text,
        isEmpty);

    controller.numberCompleter!.complete('CR-106');
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .first
          .controller
          ?.text,
      'CR-106',
    );
  });

  testWidgets('late number response does not overwrite manual receipt number',
      (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..numberCompleter = Completer<String?>();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).first, 'MANUAL-01');

    controller.numberCompleter!.complete('CR-107');
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .first
          .controller
          ?.text,
      'MANUAL-01',
    );
  });

  testWidgets('selecting an invoice prefills its remaining balance',
      (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..invoiceRows = const [
        CustomerReceiptInvoice(
          id: 'sale-1',
          number: 'INV-001',
          displayNumber: 'DS-001',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 1000,
        ),
        CustomerReceiptInvoice(
          id: 'sale-2',
          number: 'INV-002',
          displayNumber: 'DS-002',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 500,
        ),
      ]
      ..receiptRows = const [
        CustomerReceipt(
          customerId: 'customer-1',
          invoiceMode: 'Invoice by Invoice',
          invoiceNumber: 'INV-001',
          amount: 250,
        ),
      ];

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme Foods').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-001 · 1000').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .elementAt(2)
          .controller
          ?.text,
      '750',
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.saveCalls, 1);
    expect(controller.savedReceipt?.invoiceNumber, 'INV-001');
    expect(controller.savedReceipt?.amount, 750);
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .elementAt(2)
          .controller
          ?.text,
      '750',
    );
  });

  testWidgets('invoice balance prefill uses whole rupees without overpaying',
      (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..invoiceRows = const [
        CustomerReceiptInvoice(
          id: 'sale-1',
          number: 'INV-001',
          displayNumber: 'RSO-04',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 71750,
        ),
      ]
      ..receiptRows = const [
        CustomerReceipt(
          id: 'previous-receipt',
          customerId: 'customer-1',
          invoiceMode: 'Invoice by Invoice',
          invoiceNumber: 'INV-001',
          amount: 31750.47,
        ),
      ];

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme Foods').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-001 · 71750').last);
    await tester.pumpAndSettle();

    final amountField = tester
        .widgetList<TextFormField>(
          find.byType(TextFormField),
        )
        .elementAt(2);
    expect(amountField.controller?.text, '39999');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.saveCalls, 1);
    expect(controller.savedReceipt?.amount, 39999);
  });

  testWidgets('cumulative receipt loads and prefills customer outstanding',
      (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme Foods').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cumulative').last);
    await tester.pumpAndSettle();

    expect(controller.cumulativeCustomerIds, ['customer-1']);
    expect(controller.cumulativeExcludedReceiptIds, [null]);
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .elementAt(2)
          .controller
          ?.text,
      '39254',
    );
    expect(
      find.text('Total invoices: ₹71750 · Paid: ₹32496 · Outstanding: ₹39254'),
      findsOneWidget,
    );
  });

  testWidgets('cumulative supplier receipt prefills supplier outstanding',
      (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supplier').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('customer-receipt-supplier')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Godavari Suppliers Pvt Ltd').last);
    await tester.pumpAndSettle();

    final invoiceModeDropdown = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == 'Invoice Mode',
    );
    await tester.tap(invoiceModeDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cumulative').last);
    await tester.pumpAndSettle();

    expect(controller.cumulativeSupplierIds, ['supplier-1']);
    final amountField = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .elementAt(2);
    expect(amountField.controller?.text, '39254');
  });

  testWidgets('changing customer or invoice mode updates the amount',
      (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..invoiceRows = const [
        CustomerReceiptInvoice(
          id: 'sale-1',
          number: 'INV-001',
          displayNumber: 'DS-001',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 1000,
        ),
        CustomerReceiptInvoice(
          id: 'sale-2',
          number: 'INV-002',
          displayNumber: 'DS-002',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 200,
        ),
      ];

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme Foods').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-001 · 1000').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-002 · 200').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .elementAt(2)
          .controller
          ?.text,
      '200',
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cumulative').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .elementAt(2)
          .controller
          ?.text,
      '39254',
    );
    expect(find.text('DS-001 · 1000'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invoice by Invoice').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-002 · 200').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other Foods').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .elementAt(2)
          .controller
          ?.text,
      isEmpty,
    );
    expect(find.text('DS-002 · 200'), findsNothing);
  });

  testWidgets('edit receipt loads the selected draft fields', (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.fetchedId, 'receipt-7');
    expect(find.text('Edit Customer Receipt'), findsOneWidget);
    expect(find.text('Acme Foods'), findsOneWidget);
    expect(find.text('Cumulative'), findsOneWidget);
    expect(find.text('UPI'), findsOneWidget);
    expect(controller.cumulativeCustomerIds, ['customer-1']);
    expect(controller.cumulativeExcludedReceiptIds, ['receipt-7']);

    final fieldControllers = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .map((field) => field.controller?.text)
        .toList();
    expect(fieldControllers, contains('CR-103'));
    expect(fieldControllers, contains('750'));
    expect(fieldControllers, contains('Advance payment'));
  });

  testWidgets('edit Retry repeats receipt detail loading', (tester) async {
    final controller = _FakeCustomerReceiptController()..fetchResults = [null];

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Unable to connect'), findsOneWidget);
    expect(controller.fetchCalls, 1);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(controller.fetchCalls, 2);
    expect(find.text('Acme Foods'), findsOneWidget);
    expect(find.text('Edit Customer Receipt'), findsOneWidget);
  });

  testWidgets('edit preserves fields and permits update with replacement files',
      (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: CustomerReceiptFormView(
          isEdit: true,
          receiptId: 'receipt-7',
          attachmentPicker: () async => [
            CustomerReceiptAttachment(
              name: 'replacement.png',
              bytes: Uint8List.fromList([1, 2, 3]),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('confirm replacement'), findsOneWidget);
    expect(
        find.textContaining('Editing is temporarily read-only'), findsNothing);
    expect(find.text('Save Changes'), findsOneWidget);
    expect(controller.saveCalls, 0);

    await tester.enterText(find.byType(TextFormField).last, 'Updated remark');
    final attachmentButton = find.text('Attach File / Upload Attachment');
    await tester.ensureVisible(attachmentButton);
    await tester.tap(attachmentButton);
    await tester.pumpAndSettle();
    expect(find.text('replacement.png'), findsOneWidget);
    await tester
        .tap(find.text('Replace existing attachments with selected files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(controller.saveCalls, 1);
    expect(controller.lastIsEdit, isTrue);
    expect(controller.savedReceipt?.id, 'receipt-7');
    expect(controller.savedReceipt?.remarks, 'Updated remark');
    expect(controller.savedAttachments.single.name, 'replacement.png');
    expect(controller.savedAttachments.single.dataUrl,
        'data:image/png;base64,AQID');
    expect(controller.replaceExistingAttachmentsSaved, isTrue);
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .last
          .controller
          ?.text,
      'Updated remark',
    );
  });

  testWidgets('edit restores the saved invoice number and allows update',
      (tester) async {
    final controller = _FakeCustomerReceiptController()
      ..receipt = const CustomerReceipt(
        id: 'receipt-7',
        receiptNumber: 'CR-103',
        date: '2025-01-15',
        customerId: 'customer-1',
        invoiceMode: 'Invoice by Invoice',
        invoiceNumber: 'INV-001',
        paymentMode: 'UPI',
        amount: 250,
        remarks: 'Existing note',
        status: 'Draft',
        attachmentNamesJson: '[]',
        attachmentFilesJson: '[]',
        hasAttachmentFields: true,
      )
      ..invoiceRows = const [
        CustomerReceiptInvoice(
          id: 'sale-1',
          number: 'INV-001',
          displayNumber: 'DS-001',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 1000,
        ),
        CustomerReceiptInvoice(
          id: 'sale-2',
          number: 'INV-002',
          displayNumber: 'DS-002',
          customerId: 'customer-1',
          customerName: 'Acme Foods',
          total: 500,
        ),
      ]
      ..receiptRows = const [
        CustomerReceipt(
          id: 'receipt-7',
          customerId: 'customer-1',
          invoiceMode: 'Invoice by Invoice',
          invoiceNumber: 'INV-001',
          amount: 250,
        ),
      ];

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('INV-001 · 1000'), findsOneWidget);
    expect(find.text('Select invoice'), findsNothing);
    final fields = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(fields.at(2)).controller?.text, '250');
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Save Changes'),
          )
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-002 · 500').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(fields.at(2)).controller?.text, '500');

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '375');
    await tester.enterText(fields.last, 'Updated note');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(controller.saveCalls, 1);
    expect(controller.lastIsEdit, isTrue);
    expect(controller.savedReceipt?.id, 'receipt-7');
    expect(controller.savedReceipt?.invoiceNumber, 'INV-002');
    expect(controller.savedReceipt?.paymentMode, 'Cash');
    expect(controller.savedReceipt?.amount, 375);
    expect(controller.savedReceipt?.remarks, 'Updated note');
  });

  testWidgets('edit approval leaves the receipt read-only', (
    tester,
  ) async {
    final controller = _FakeCustomerReceiptController()..saveResult = true;
    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
        getPages: [
          GetPage<dynamic>(
            name: Routes.savedCustomerReceipts,
            page: () => const Scaffold(body: Text('Saved Receipts screen')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Save Changes'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).last,
      'Updated before approval',
    );
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Approve Customer Receipt'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.saveCalls, 1);
    expect(controller.savedReceipt?.remarks, 'Updated before approval');
    expect(controller.approvalCalls, 1);
    expect(controller.approvedReceipt?.remarks, 'Updated before approval');
    expect(find.text('Save Changes'), findsNothing);
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Approved · Read-only'), findsOneWidget);
    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).every(
            (field) => !field.enabled,
          ),
      isTrue,
    );
    expect(
      tester
          .widgetList<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .every((field) => field.onChanged == null),
      isTrue,
    );
  });

  testWidgets('edit does not approve when saving changes fails',
      (tester) async {
    final controller = _FakeCustomerReceiptController();
    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.saveCalls, 1);
    expect(controller.approvalCalls, 0);
    expect(find.text('Edit Customer Receipt'), findsOneWidget);
  });

  testWidgets('edit previews attachments returned with camelCase keys', (
    tester,
  ) async {
    final controller = _FakeCustomerReceiptController()
      ..receipt = CustomerReceipt.fromJson({
        'id': 'receipt-7',
        'receipt_no': 'CR-103',
        'receipt_date': '2025-01-15',
        'customer_id': 'customer-1',
        'invoice_mode': 'Cumulative',
        'payment_mode': 'UPI',
        'amount': 250,
        'status': 'Draft',
        'attachmentNames': ['proof.png'],
        'attachmentFiles': ['data:image/png;base64,AQID'],
      });

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Existing attachment(s): proof.png'), findsOneWidget);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('edit restores and previews attachments returned as arrays', (
    tester,
  ) async {
    final controller = _FakeCustomerReceiptController()
      ..receipt = CustomerReceipt.fromJson({
        'id': 'receipt-7',
        'receipt_no': 'CR-103',
        'receipt_date': '2025-01-15',
        'customer_id': 'customer-1',
        'invoice_mode': 'Cumulative',
        'payment_mode': 'UPI',
        'amount': 250,
        'status': 'Draft',
        'attachment_names': ['proof.png'],
        'attachment_files': ['data:image/png;base64,AQID'],
      });

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Existing attachment(s): proof.png'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    await tester.ensureVisible(find.text('View'));
    await tester.tap(find.text('View').last);
    await tester.pumpAndSettle();

    expect(find.text('proof.png'), findsNWidgets(2));
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('edit save stays enabled without requiring new attachments',
      (tester) async {
    final controller = _FakeCustomerReceiptController();
    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const EditCustomerReceiptView(receiptId: 'receipt-7'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Save Changes'),
          )
          .onPressed,
      isNotNull,
    );
    expect(controller.saveCalls, 0);

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(controller.saveCalls, 1);
    expect(controller.lastIsEdit, isTrue);
    expect(controller.savedAttachments, isEmpty);
  });

  testWidgets('supports multiple PDF, JPG, and PNG files and removal',
      (tester) async {
    final controller = _FakeCustomerReceiptController();
    final attachments = [
      CustomerReceiptAttachment(
        name: 'proof.pdf',
        bytes: Uint8List.fromList([1]),
      ),
      CustomerReceiptAttachment(
        name: 'photo.jpg',
        bytes: Uint8List.fromList([2]),
      ),
      CustomerReceiptAttachment(
        name: 'scan.png',
        bytes: Uint8List.fromList([3]),
      ),
    ];
    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: CustomerReceiptFormView(
          isEdit: false,
          attachmentPicker: () async => attachments,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final attachButton = find.text('Attach File / Upload Attachment');
    await tester.ensureVisible(attachButton);
    await tester.tap(attachButton);
    await tester.pumpAndSettle();

    expect(find.text('proof.pdf'), findsOneWidget);
    expect(find.text('photo.jpg'), findsOneWidget);
    expect(find.text('scan.png'), findsOneWidget);
    expect(find.byTooltip('View photo.jpg'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('View photo.jpg'));
    await tester.tap(find.byTooltip('View photo.jpg'));
    await tester.pumpAndSettle();
    expect(find.text('photo.jpg'), findsNWidgets(2));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Close attachment preview'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Remove photo.jpg'));
    await tester.tap(find.byTooltip('Remove photo.jpg'));
    await tester.pumpAndSettle();
    expect(find.text('photo.jpg'), findsNothing);
    expect(find.text('proof.pdf'), findsOneWidget);
    expect(find.text('scan.png'), findsOneWidget);
  });

  testWidgets('unsupported attachment is rejected and cancel is harmless',
      (tester) async {
    final controller = _FakeCustomerReceiptController();
    var shouldReturnUnsupported = true;
    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: CustomerReceiptFormView(
          isEdit: false,
          attachmentPicker: () async => shouldReturnUnsupported
              ? [
                  CustomerReceiptAttachment(
                    name: 'notes.txt',
                    bytes: Uint8List.fromList([1]),
                  ),
                ]
              : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final attachButton = find.text('Attach File / Upload Attachment');
    await tester.ensureVisible(attachButton);
    await tester.tap(attachButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Unsupported file "notes.txt"'), findsOneWidget);
    expect(find.text('notes.txt'), findsNothing);

    shouldReturnUnsupported = false;
    await tester.ensureVisible(attachButton);
    await tester.tap(attachButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Unsupported file "notes.txt"'), findsNothing);
    expect(find.text('New Customer Receipt'), findsOneWidget);
  });

  testWidgets('failed create keeps entered form values on screen',
      (tester) async {
    final controller = _FakeCustomerReceiptController();

    await tester.pumpWidget(
      GetMaterialApp(
        initialBinding: _TestReceiptBinding(controller),
        home: const NewCustomerReceiptView(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme Foods').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cumulative').last);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(2), '125');
    await tester.enterText(fields.at(3), 'Keep this note');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(controller.saveCalls, 1);
    final values = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .map((field) => field.controller?.text)
        .toList();
    expect(values, contains('125'));
    expect(values, contains('Keep this note'));
    expect(find.text('New Customer Receipt'), findsOneWidget);
  });
}

class _TestReceiptBinding extends Bindings {
  _TestReceiptBinding(this.controller);

  final CustomerReceiptController controller;

  @override
  void dependencies() {
    Get.put<CustomerReceiptController>(controller);
  }
}

class _FakeCustomerReceiptController extends CustomerReceiptController {
  int saveCalls = 0;
  int approvalCalls = 0;
  String? fetchedId;
  CustomerReceipt? savedReceipt;
  CustomerReceipt? approvedReceipt;
  bool saveResult = false;
  List<CustomerReceiptAttachment> savedAttachments = [];
  bool? lastIsEdit;
  bool? replaceExistingAttachmentsSaved;
  CustomerReceipt receipt = const CustomerReceipt(
    id: 'receipt-7',
    receiptNumber: 'CR-103',
    date: '2025-01-15',
    customerId: 'customer-1',
    invoiceMode: 'Cumulative',
    paymentMode: 'UPI',
    amount: 750,
    remarks: 'Advance payment',
    status: 'Draft',
  );
  List<String?> numberResults = ['CR-104'];
  int numberCall = 0;
  Completer<String?>? numberCompleter;
  List<CustomerReceiptInvoice> invoiceRows = [];
  List<CustomerReceipt> receiptRows = [];
  List<CustomerReceipt?>? fetchResults;
  int fetchCalls = 0;
  final List<String> cumulativeCustomerIds = [];
  final List<String?> cumulativeExcludedReceiptIds = [];
  final List<String> cumulativeSupplierIds = [];

  @override
  Future<void> loadFormLookups() async {
    customers.assignAll(const [
      LookupOption(id: 'customer-1', label: 'Acme Foods'),
      LookupOption(id: 'customer-2', label: 'Other Foods'),
    ]);
    suppliers.assignAll(const [
      LookupOption(id: 'supplier-1', label: 'Godavari Suppliers Pvt Ltd'),
    ]);
    approvedInvoices.assignAll(invoiceRows);
    receipts.assignAll(receiptRows);
    lookupError.value = '';
  }

  @override
  Future<String?> generateReceiptNumber() async {
    numberCall++;
    if (numberCompleter != null) return numberCompleter!.future;
    if (numberCall > numberResults.length) return null;
    return numberResults[numberCall - 1];
  }

  @override
  Future<String?> generateSupplierReceiptNumber() async => 'SRCP-01';

  @override
  Future<CustomerReceipt?> fetchReceipt(String id) async {
    fetchedId = id;
    fetchCalls++;
    if (fetchResults != null && fetchCalls <= fetchResults!.length) {
      final result = fetchResults![fetchCalls - 1];
      receiptLoadError.value = result == null ? 'Unable to connect.' : '';
      return result;
    }
    return id == receipt.id ? receipt : null;
  }

  @override
  Future<CustomerReceiptCumulative> fetchCustomerReceiptCumulative(
    String customerId, {
    String? excludeReceiptId,
  }) async {
    cumulativeCustomerIds.add(customerId);
    cumulativeExcludedReceiptIds.add(excludeReceiptId);
    return const CustomerReceiptCumulative(
      totalInvoices: 71750,
      paid: 32496,
      outstanding: 39254,
    );
  }

  @override
  Future<CustomerReceiptCumulative> fetchSupplierReceiptCumulative(
    String supplierId,
  ) async {
    cumulativeSupplierIds.add(supplierId);
    return const CustomerReceiptCumulative(
      totalInvoices: 71750,
      paid: 32496,
      outstanding: 39254,
    );
  }

  @override
  Future<bool> saveReceipt(
    CustomerReceipt receipt, {
    required bool isEdit,
    List<CustomerReceiptAttachment> attachments = const [],
    bool replaceExistingAttachments = false,
  }) async {
    saveCalls++;
    savedReceipt = receipt;
    savedAttachments = attachments;
    lastIsEdit = isEdit;
    replaceExistingAttachmentsSaved = replaceExistingAttachments;
    return saveResult;
  }

  @override
  Future<bool> approveReceipt(CustomerReceipt receipt) async {
    approvalCalls++;
    approvedReceipt = receipt;
    return true;
  }
}

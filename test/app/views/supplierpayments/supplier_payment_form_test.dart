import 'dart:convert';

import 'package:cocoper_mobile/app/controllers/supplierpayments/supplier_payment_controller.dart';
import 'package:cocoper_mobile/app/models/lookup_option.dart';
import 'package:cocoper_mobile/app/models/purchase_invoice.dart';
import 'package:cocoper_mobile/app/models/supplier_payment.dart';
import 'package:cocoper_mobile/app/repositories/supplier_payment_repository.dart';
import 'package:cocoper_mobile/app/views/supplierpayments/supplier_payment_form.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

const _pngDataUrl =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l4sAAAAASUVORK5CYII=';

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  testWidgets('edit previews saved attachment and hides actions after approval',
      (tester) async {
    final repository = _SupplierPaymentFormRepository();
    final controller = SupplierPaymentController(repository: repository);
    Get.put<SupplierPaymentController>(controller);

    await tester.pumpWidget(
      const GetMaterialApp(
        home: SupplierPaymentFormView(isEdit: true, paymentId: 'payment-id'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('saved-proof.png'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    final previewButton = find.byTooltip('Preview saved-proof.png');
    await tester.ensureVisible(previewButton);
    await tester.tap(previewButton);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close attachment preview'), findsOneWidget);
    await tester.tap(find.byTooltip('Close attachment preview'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Approve Supplier Payment'), findsOneWidget);
    await tester.tap(find.text('Approve').last);
    await tester.pumpAndSettle();

    expect(repository.approveCalls, 1);
    expect(find.text('Save Changes'), findsNothing);
    expect(find.text('Approve'), findsNothing);
  });

  testWidgets('approved edit starts without actions or an Obx error',
      (tester) async {
    final repository = _SupplierPaymentFormRepository()..approved = true;
    final controller = SupplierPaymentController(repository: repository);
    Get.put<SupplierPaymentController>(controller);

    await tester.pumpWidget(
      const GetMaterialApp(
        home: SupplierPaymentFormView(isEdit: true, paymentId: 'payment-id'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Save Changes'), findsNothing);
    expect(find.text('Approve'), findsNothing);
  });

  testWidgets('new cumulative payment defaults amount to outstanding balance',
      (tester) async {
    final repository = _SupplierPaymentFormRepository();
    final controller = SupplierPaymentController(repository: repository);
    Get.put<SupplierPaymentController>(controller);

    await tester.pumpWidget(
      const GetMaterialApp(home: SupplierPaymentFormView(isEdit: false)),
    );
    await tester.pumpAndSettle();

    final dropdowns = find.byType(DropdownButtonFormField<String>);
    await tester.tap(dropdowns.at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ABC Supplier').last);
    await tester.pumpAndSettle();

    await tester.tap(dropdowns.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cumulative').last);
    await tester.pumpAndSettle();

    final amountField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('supplier-payment-amount')),
    );
    expect(amountField.controller?.text, '900');
    expect(
      find.text('Total invoices: ₹1500 · Paid: ₹600 · Outstanding: ₹900'),
      findsOneWidget,
    );
  });

  testWidgets('new supplier payment allows empty remarks', (tester) async {
    final repository = _SupplierPaymentFormRepository();
    final controller = SupplierPaymentController(repository: repository);
    Get.put<SupplierPaymentController>(controller);

    await tester.pumpWidget(
      const GetMaterialApp(home: SupplierPaymentFormView(isEdit: false)),
    );
    await tester.pumpAndSettle();

    final remarksField =
        tester.widgetList<TextFormField>(find.byType(TextFormField)).last;
    expect(remarksField.validator?.call(''), isNull);
  });

  testWidgets('invoice-by-invoice mode allows selecting a posted invoice',
      (tester) async {
    final repository = _SupplierPaymentFormRepository()
      ..purchaseInvoiceRows = const [
        PurchaseInvoice(
          id: 'purchase-invoice-id',
          supplierId: 'supplier-id',
          invoiceNumber: 'PI-POSTED',
          status: 'Posted',
          outstandingAmount: 500,
        ),
      ];
    final controller = SupplierPaymentController(repository: repository);
    Get.put<SupplierPaymentController>(controller);

    await tester.pumpWidget(
      const GetMaterialApp(home: SupplierPaymentFormView(isEdit: false)),
    );
    await tester.pumpAndSettle();

    final dropdowns = find.byType(DropdownButtonFormField<String>);
    await tester.tap(dropdowns.at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ABC Supplier').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Advance'), findsNothing);
    await tester.tap(find.text('Cumulative').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invoice by Invoice').last);
    await tester.pumpAndSettle();

    final invoiceDropdown = find.byKey(
      const ValueKey('supplier-payment-purchase-invoice-supplier-id'),
    );
    await tester.tap(invoiceDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PI-POSTED · Outstanding ₹500').last);
    await tester.pumpAndSettle();

    expect(find.text('PI-POSTED · Outstanding ₹500'), findsOneWidget);
  });

  testWidgets('editing a legacy advance payment has no selectable Advance',
      (tester) async {
    final repository = _SupplierPaymentFormRepository()
      ..paymentInvoiceMode = 'Advance';
    final controller = SupplierPaymentController(repository: repository);
    Get.put<SupplierPaymentController>(controller);

    await tester.pumpWidget(
      const GetMaterialApp(
        home: SupplierPaymentFormView(isEdit: true, paymentId: 'payment-id'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final invoiceModeDropdown = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == 'Invoice Mode',
    );
    await tester.tap(invoiceModeDropdown);
    await tester.pumpAndSettle();

    expect(find.text('Advance'), findsNothing);
    expect(find.text('Advance (existing)'), findsOneWidget);
  });
}

class _SupplierPaymentFormRepository extends SupplierPaymentRepository {
  int approveCalls = 0;
  bool approved = false;
  String paymentInvoiceMode = 'Cumulative';
  List<PurchaseInvoice> purchaseInvoiceRows = const [];

  SupplierPayment get _payment => SupplierPayment(
        id: 'payment-id',
        paymentNumber: 'SP-12',
        supplierId: 'supplier-id',
        supplierName: 'ABC Supplier',
        date: '2026-11-02',
        invoiceMode: paymentInvoiceMode,
        paymentMode: 'UPI',
        amount: 5000,
        remarks: 'Payment made',
        attachmentNamesJson: jsonEncode(['saved-proof.png']),
        attachmentFilesJson: jsonEncode([_pngDataUrl]),
        hasAttachmentFields: true,
        approved: approved,
      );

  @override
  Future<List<SupplierPayment>> fetchSupplierPayments() async => [_payment];

  @override
  Future<List<PurchaseInvoice>> fetchPurchaseInvoices() async =>
      purchaseInvoiceRows;

  @override
  Future<List<LookupOption>> fetchSuppliers() async => const [
        LookupOption(id: 'supplier-id', label: 'ABC Supplier'),
      ];

  @override
  Future<List<LookupOption>> fetchCustomers() async => const [];

  @override
  Future<List<CustomerPaymentInvoice>> fetchCustomerInvoices() async =>
      const [];

  @override
  Future<String> fetchNextPaymentNumber() async => 'SP-13';

  @override
  Future<SupplierPaymentCumulative> fetchSupplierPaymentCumulative(
    String supplierId,
  ) async =>
      const SupplierPaymentCumulative(
        totalInvoices: 1500,
        paid: 600,
        outstanding: 900,
      );

  @override
  Future<dio.Response<dynamic>?> approveSupplierPayment(String id) async {
    approveCalls++;
    approved = true;
    return dio.Response<dynamic>(
      requestOptions: dio.RequestOptions(path: 'supplier-payments/$id/approve'),
      statusCode: 200,
      data: {
        'success': true,
        'data': {'id': id, 'approved': true},
      },
    );
  }
}

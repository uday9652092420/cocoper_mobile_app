import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;

import '../../helpers/flutter_toast.dart';
import '../../helpers/shared_preferences.dart';
import '../../models/customer_receipt.dart';
import '../../models/lookup_option.dart';
import '../../models/purchase_invoice.dart';
import '../../services/api_service.dart';
import '../../services/endpoints.dart';

const _maxReceiptRequestBytes = 15 * 1024 * 1024;

class CustomerReceiptController extends GetxController {
  final receipts = <CustomerReceipt>[].obs;
  final customers = <LookupOption>[].obs;
  final suppliers = <LookupOption>[].obs;
  final supplierInvoices = <PurchaseInvoice>[].obs;
  final approvedInvoices = <CustomerReceiptInvoice>[].obs;
  final searchQuery = ''.obs;
  final isLoadingList = false.obs;
  final isLoadingForm = false.obs;
  final isSaving = false.obs;
  final hasListError = false.obs;
  final listError = ''.obs;
  final lookupError = ''.obs;
  final receiptLoadError = ''.obs;
  Future<void>? _listRequest;
  bool _hasLoadedReceipts = false;

  Future<void> loadCustomers() async {
    try {
      final response = await ApiService.get(EndPoints.customers);
      final rows = _extractList(response?.data);
      if (response?.statusCode != 200 || rows == null) {
        lookupError.value =
            _message(response?.data, 'Unable to load customers.');
        return;
      }

      customers.assignAll(
        rows
            .map(LookupOption.fromDynamic)
            .where((option) => option.id.isNotEmpty),
      );
      lookupError.value = '';
    } catch (error) {
      lookupError.value = 'Unable to load customers: $error';
    }
  }

  Future<void> loadSuppliers() async {
    try {
      final response = await ApiService.get(EndPoints.suppliers);
      final rows = _extractList(response?.data);
      if (response?.statusCode != 200 || rows == null) {
        lookupError.value =
            _message(response?.data, 'Unable to load suppliers.');
        return;
      }
      suppliers.assignAll(
        rows
            .map(LookupOption.fromDynamic)
            .where((option) => option.id.isNotEmpty),
      );
      lookupError.value = '';
    } catch (error) {
      lookupError.value = 'Unable to load suppliers: $error';
    }
  }

  Future<void> loadSupplierInvoices() async {
    try {
      final response = await ApiService.get(EndPoints.purchaseInvoices);
      final rows = _extractList(response?.data);
      if (response?.statusCode != 200 || rows == null) {
        lookupError.value =
            _message(response?.data, 'Unable to load supplier invoices.');
        return;
      }
      supplierInvoices.assignAll(
        rows
            .whereType<Map<dynamic, dynamic>>()
            .map((row) => PurchaseInvoice.fromJson(
                  Map<String, dynamic>.from(row),
                ))
            .where((invoice) =>
                invoice.id.isNotEmpty &&
                invoice.status.trim().toLowerCase() == 'approved'),
      );
      lookupError.value = '';
    } catch (error) {
      lookupError.value = 'Unable to load supplier invoices: $error';
    }
  }

  List<CustomerReceipt> get filteredReceipts {
    final query = searchQuery.value.trim().toLowerCase();
    if (query.isEmpty) return receipts.toList();
    return receipts.where((receipt) {
      final party = partyName(receipt).toLowerCase();
      return receipt.receiptNumber.toLowerCase().contains(query) ||
          party.contains(query) ||
          receipt.invoiceNumber.toLowerCase().contains(query) ||
          receipt.remarks.toLowerCase().contains(query);
    }).toList();
  }

  String customerName(String id) {
    for (final customer in customers) {
      if (customer.id == id) return customer.label;
    }
    return id;
  }

  String partyName(CustomerReceipt receipt) {
    if (receipt.partyType == 'Supplier') {
      if (receipt.supplierName.isNotEmpty) return receipt.supplierName;
      for (final supplier in suppliers) {
        if (supplier.id == receipt.supplierId) return supplier.label;
      }
      return receipt.supplierId;
    }
    return customerName(receipt.customerId);
  }

  Future<void> loadCustomerReceipts() {
    final runningRequest = _listRequest;
    if (runningRequest != null) return runningRequest;
    final request = _performLoadCustomerReceipts();
    _listRequest = request;
    return request.whenComplete(() {
      if (identical(_listRequest, request)) _listRequest = null;
    });
  }

  Future<void> _performLoadCustomerReceipts() async {
    isLoadingList.value = true;
    hasListError.value = false;
    listError.value = '';
    try {
      final response = await ApiService.get(EndPoints.customerReceipts);
      final customerRows = _extractList(response?.data);
      final supplierResponse = await ApiService.get(EndPoints.supplierReceipts);
      final supplierRows = _extractList(supplierResponse?.data);
      if (response?.statusCode != 200 || customerRows == null) {
        hasListError.value = true;
        listError.value = _message(
          response?.data,
          'Unable to load customer receipts.',
        );
        return;
      }
      final combined = <CustomerReceipt>[
        ...customerRows
            .whereType<Map<dynamic, dynamic>>()
            .map((row) => CustomerReceipt.fromJson(
                  Map<String, dynamic>.from(row),
                ))
            .map((receipt) => receipt.partyType.isEmpty
                ? CustomerReceipt(
                    id: receipt.id,
                    receiptNumber: receipt.receiptNumber,
                    date: receipt.date,
                    partyType: 'Customer',
                    customerId: receipt.customerId,
                    invoiceMode: receipt.invoiceMode,
                    invoiceNumber: receipt.invoiceNumber,
                    paymentMode: receipt.paymentMode,
                    remarks: receipt.remarks,
                    status: receipt.status,
                    amount: receipt.amount,
                    attachmentNamesJson: receipt.attachmentNamesJson,
                    attachmentFilesJson: receipt.attachmentFilesJson,
                    hasAttachmentFields: receipt.hasAttachmentFields,
                  )
                : receipt),
      ];
      if (supplierResponse?.statusCode == 200 && supplierRows != null) {
        combined.addAll(
          supplierRows
              .whereType<Map<dynamic, dynamic>>()
              .map((row) => CustomerReceipt.fromJson(
                    Map<String, dynamic>.from(row),
                  ))
              .map((receipt) => receipt.partyType == 'Supplier'
                  ? receipt
                  : CustomerReceipt(
                      id: receipt.id,
                      receiptNumber: receipt.receiptNumber,
                      date: receipt.date,
                      partyType: 'Supplier',
                      supplierId: receipt.supplierId,
                      supplierName: receipt.supplierName,
                      invoiceMode: receipt.invoiceMode,
                      invoiceNumber: receipt.invoiceNumber,
                      paymentMode: receipt.paymentMode,
                      remarks: receipt.remarks,
                      status: receipt.status,
                      amount: receipt.amount,
                      attachmentNamesJson: receipt.attachmentNamesJson,
                      attachmentFilesJson: receipt.attachmentFilesJson,
                      hasAttachmentFields: receipt.hasAttachmentFields,
                    )),
        );
      }
      receipts.assignAll(combined);
      _hasLoadedReceipts = true;
    } catch (error) {
      hasListError.value = true;
      listError.value = 'Unable to load customer receipts: $error';
    } finally {
      isLoadingList.value = false;
    }
  }

  Future<void> loadFormLookups() async {
    if (isLoadingForm.value) return;
    isLoadingForm.value = true;
    lookupError.value = '';
    try {
      await loadCustomers();
      await loadSuppliers();
      await loadSupplierInvoices();
      if (lookupError.value.isNotEmpty) return;

      final salesResponse = await ApiService.get(EndPoints.directSales);
      final salesRows = _extractList(salesResponse?.data);
      if (salesResponse?.statusCode != 200 || salesRows == null) {
        lookupError.value = _message(
          salesResponse?.data,
          'Unable to load approved invoices.',
        );
        return;
      }
      approvedInvoices.assignAll(
        salesRows
            .whereType<Map<dynamic, dynamic>>()
            .map((row) => Map<String, dynamic>.from(row))
            .where(_isApprovedSale)
            .map(CustomerReceiptInvoice.fromSaleJson)
            .where((invoice) => invoice.number.isNotEmpty),
      );
      if (!_hasLoadedReceipts || hasListError.value) {
        await loadCustomerReceipts();
      }
      if (hasListError.value) {
        lookupError.value = listError.value.isNotEmpty
            ? listError.value
            : 'Unable to load receipts.';
      }
    } catch (error) {
      lookupError.value = 'Unable to load receipt form options: $error';
    } finally {
      isLoadingForm.value = false;
    }
  }

  Future<CustomerReceiptCumulative> fetchCustomerReceiptCumulative(
    String customerId, {
    String? excludeReceiptId,
  }) async {
    final response = await ApiService.get(
      EndPoints.customerReceiptCumulative(customerId),
      queryParameters: {
        if (excludeReceiptId != null && excludeReceiptId.trim().isNotEmpty)
          'excludeReceiptId': excludeReceiptId,
      },
    );
    if (!_isSuccessful(response)) {
      throw Exception(
        _message(response?.data, 'Unable to load the customer balance.'),
      );
    }
    final body = response!.data;
    final data = body is Map && body['success'] == true ? body['data'] : null;
    if (data is! Map) {
      throw const FormatException(
        'The server returned an invalid cumulative customer receipt response.',
      );
    }
    return CustomerReceiptCumulative.fromJson(Map<String, dynamic>.from(data));
  }

  Future<CustomerReceiptCumulative> fetchSupplierReceiptCumulative(
    String supplierId,
  ) async {
    final response = await ApiService.get(
      EndPoints.supplierPaymentCumulative(supplierId),
    );
    if (!_isSuccessful(response)) {
      throw Exception(
        _message(response?.data, 'Unable to load the supplier balance.'),
      );
    }
    final body = response!.data;
    final data = body is Map && body['success'] == true ? body['data'] : null;
    if (data is! Map) {
      throw const FormatException(
        'The server returned an invalid cumulative supplier balance response.',
      );
    }
    return CustomerReceiptCumulative.fromJson(Map<String, dynamic>.from(data));
  }

  Future<String?> generateReceiptNumber() async {
    try {
      final response =
          await ApiService.get(EndPoints.nextCustomerReceiptNumber);
      if (response?.statusCode != 200) {
        errorToast(
          _message(response?.data, 'Unable to generate receipt number.'),
        );
        return null;
      }

      final number = parseReceiptNumberResponse(response?.data);
      if (number != null) return number;
      if (response?.data is Map && response?.data['success'] == false) {
        errorToast(
            _message(response?.data, 'Unable to generate receipt number.'));
      } else {
        errorToast('Unable to read the allocated receipt number.');
      }
    } catch (error) {
      errorToast('Unable to generate receipt number: $error');
    }
    return null;
  }

  Future<String?> generateSupplierReceiptNumber() async {
    try {
      final response =
          await ApiService.get(EndPoints.nextSupplierReceiptNumber);
      if (response?.statusCode != 200) {
        errorToast(_message(
          response?.data,
          'Unable to generate supplier receipt number.',
        ));
        return null;
      }
      final number = parseReceiptNumberResponse(response?.data);
      if (number != null) return number;
      errorToast('Unable to read the allocated supplier receipt number.');
    } catch (error) {
      errorToast('Unable to generate supplier receipt number: $error');
    }
    return null;
  }

  static String? parseReceiptNumberResponse(dynamic data) {
    if (data is! Map || data['success'] != true) return null;
    final payload = data['data'];
    final value = payload is String
        ? payload
        : payload is Map
            ? payload['receipt_no']
            : null;
    final number = value?.toString().trim() ?? '';
    return number.isEmpty ? null : number;
  }

  Future<CustomerReceipt?> fetchReceipt(String id) async {
    return fetchPartyReceipt(id, partyType: 'Customer');
  }

  Future<CustomerReceipt?> fetchPartyReceipt(
    String id, {
    required String partyType,
  }) async {
    receiptLoadError.value = '';
    if (id.trim().isEmpty) {
      receiptLoadError.value = 'The receipt ID is missing.';
      return null;
    }
    try {
      final response = partyType == 'Supplier'
          ? await ApiService.get('${EndPoints.supplierReceipts}/$id')
          : await getCustomerReceiptRequest(id);
      if (response == null) {
        receiptLoadError.value =
            'Unable to connect while loading this receipt. Check your '
            'connection and retry.';
        return null;
      }
      if (response.statusCode == 404) {
        return await _findListedReceiptAfterDetailNotFound(id);
      }
      if (response.statusCode == 401) {
        receiptLoadError.value =
            'Your session has expired. Sign in again and retry.';
        return null;
      }
      if (response.statusCode == 403) {
        receiptLoadError.value =
            _message(response.data, 'You do not have access to this receipt.');
        return null;
      }
      if (response.statusCode == null || response.statusCode! >= 500) {
        receiptLoadError.value = _message(
          response.data,
          'The server could not load this receipt. Please retry.',
        );
        return null;
      }
      if (response.statusCode != 200) {
        receiptLoadError.value = _message(
          response.data,
          'Unable to load customer receipt (HTTP ${response.statusCode}).',
        );
        return null;
      }
      if (response.data is Map && response.data['success'] == false) {
        receiptLoadError.value = _message(
          response.data,
          'The server could not load this receipt.',
        );
        return null;
      }

      dynamic data = response.data;
      while (data is Map && data['data'] is Map) {
        data = data['data'];
      }
      if (data is! Map) {
        receiptLoadError.value =
            'The server returned an invalid receipt detail response.';
        return null;
      }

      final receipt = CustomerReceipt.fromJson(
        Map<String, dynamic>.from(data),
        fallbackId: id,
      );
      if (receipt.id != id) {
        receiptLoadError.value =
            'The server returned details for a different receipt.';
        return null;
      }
      if (receipt.receiptNumber.isEmpty ||
          receipt.customerId.isEmpty ||
          receipt.date.isEmpty) {
        receiptLoadError.value =
            'The server returned incomplete receipt details. Please retry.';
        return null;
      }
      return receipt;
    } catch (error) {
      receiptLoadError.value =
          'Unable to read customer receipt details. Please retry.';
      return null;
    }
  }

  Future<CustomerReceipt?> _findListedReceiptAfterDetailNotFound(
    String id,
  ) async {
    await loadCustomerReceipts();
    if (hasListError.value) {
      receiptLoadError.value =
          'The receipt detail request returned HTTP 404, but the receipt '
          'listing could not verify whether this receipt exists: '
          '${listError.value}';
      return null;
    }
    for (final receipt in receipts) {
      if (receipt.id == id) return receipt;
    }
    receiptLoadError.value = 'This customer receipt was not found (404).';
    return null;
  }

  Future<String> getReceiptOrganizationId() => SharedPrefsHelper.getString(
        SharedPrefsHelper.organizationId,
      );

  Future<Response<dynamic>?> createCustomerReceiptRequest(
    Map<String, dynamic> body,
  ) =>
      ApiService.post(EndPoints.customerReceipts, body);

  Future<Response<dynamic>?> getCustomerReceiptRequest(String id) =>
      ApiService.get(EndPoints.customerReceipt(id));

  Future<Response<dynamic>?> updateCustomerReceiptRequest(
    String id,
    Map<String, dynamic> body,
  ) =>
      ApiService.put(EndPoints.customerReceipt(id), body);

  void showReceiptSaveError(String message) => errorToast(message);

  void showReceiptSaveSuccess(bool isEdit) => successToast(
        isEdit
            ? 'Customer receipt updated successfully.'
            : 'Customer receipt saved successfully.',
      );

  Future<bool> saveReceipt(
    CustomerReceipt receipt, {
    required bool isEdit,
    List<CustomerReceiptAttachment> attachments = const [],
    bool replaceExistingAttachments = false,
  }) async {
    if (isSaving.value) return false;
    final validationError = validate(receipt);
    if (validationError != null) {
      showReceiptSaveError(validationError);
      return false;
    }
    isSaving.value = true;
    try {
      CustomerReceipt? latest;
      if (isEdit) {
        if (receipt.id.isEmpty) {
          showReceiptSaveError(
            'The receipt ID is missing; changes cannot be saved.',
          );
          return false;
        }
        latest = receipt.partyType == 'Supplier'
            ? await fetchPartyReceipt(
                receipt.id,
                partyType: 'Supplier',
              )
            : await fetchReceipt(receipt.id);
        if (latest == null) {
          showReceiptSaveError(
            receiptLoadError.value.isNotEmpty
                ? receiptLoadError.value
                : 'This receipt is no longer available.',
          );
          return false;
        }
        if (latest.status.trim().toLowerCase() != 'draft') {
          showReceiptSaveError('Only a Draft receipt can be edited.');
          return false;
        }
        if (attachments.isEmpty && !latest.hasAttachmentFields) {
          showReceiptSaveError(
            'Existing attachment data is unavailable. Select files and '
            'confirm replacement before saving.',
          );
          return false;
        }
        if (attachments.isNotEmpty &&
            !latest.hasAttachmentFields &&
            !replaceExistingAttachments) {
          showReceiptSaveError(
            'Existing attachments cannot be verified. Confirm replacement '
            'before saving.',
          );
          return false;
        }
      }

      final organizationId = await getReceiptOrganizationId();
      if (organizationId.isEmpty) {
        showReceiptSaveError(
          'Organization is not available. Please sign in again.',
        );
        return false;
      }

      String? namesJson = latest?.attachmentNamesJson;
      String? filesJson = latest?.attachmentFilesJson;
      if (attachments.isNotEmpty) {
        final names = attachments.map((attachment) => attachment.name).toList();
        final files =
            attachments.map((attachment) => attachment.dataUrl).toList();
        if (isEdit && !replaceExistingAttachments) {
          final existingNames = _decodeAttachmentArray(
            latest!.attachmentNamesJson,
            'attachment_names',
          );
          final existingFiles = _decodeAttachmentArray(
            latest.attachmentFilesJson,
            'attachment_files',
          );
          if (existingNames.length != existingFiles.length) {
            showReceiptSaveError(
              'Existing attachment data is incomplete. Confirm replacement '
              'or contact support before saving.',
            );
            return false;
          }
          names.insertAll(0, existingNames);
          files.insertAll(0, existingFiles);
        }
        namesJson = jsonEncode(names);
        filesJson = jsonEncode(files);
      }
      final body = receipt.toRequestJson(
        organizationId: organizationId,
        attachmentNamesJson: namesJson,
        attachmentFilesJson: filesJson,
      );
      if (utf8.encode(jsonEncode(body)).length > _maxReceiptRequestBytes) {
        showReceiptSaveError(
          'Receipt attachments make the request exceed the server limit. '
          'Remove some files or explicitly replace existing attachments.',
        );
        return false;
      }
      final response = receipt.partyType == 'Supplier'
          ? (isEdit
              ? await ApiService.put(
                  '${EndPoints.supplierReceipts}/${receipt.id}',
                  body,
                )
              : await ApiService.post(EndPoints.supplierReceipts, body))
          : (isEdit
              ? await updateCustomerReceiptRequest(receipt.id, body)
              : await createCustomerReceiptRequest(body));
      if (!_isSuccessful(response)) {
        showReceiptSaveError(_message(
          response?.data,
          isEdit
              ? 'Unable to update customer receipt.'
              : 'Unable to save customer receipt.',
        ));
        return false;
      }
      await loadCustomerReceipts();
      showReceiptSaveSuccess(isEdit);
      return true;
    } catch (error) {
      showReceiptSaveError(
        'Unable to ${isEdit ? 'update' : 'save'} customer receipt: $error',
      );
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  List<String> _decodeAttachmentArray(String? value, String field) {
    if (value == null || value.trim().isEmpty) return [];
    final decoded = jsonDecode(value);
    if (decoded is! List || decoded.any((item) => item is! String)) {
      throw FormatException('Invalid existing $field attachment data.');
    }
    return decoded.cast<String>();
  }

  Future<bool> deleteReceipt(CustomerReceipt receipt) async {
    if (isSaving.value) return false;
    if (receipt.id.isEmpty || receipt.status.trim().toLowerCase() != 'draft') {
      errorToast('Only a Draft receipt can be deleted.');
      return false;
    }
    isSaving.value = true;
    try {
      final latest = receipt.partyType == 'Supplier'
          ? await fetchPartyReceipt(
              receipt.id,
              partyType: 'Supplier',
            )
          : await fetchReceipt(receipt.id);
      if (latest == null || latest.status.trim().toLowerCase() != 'draft') {
        errorToast('This receipt is no longer an editable Draft.');
        return false;
      }
      final response = receipt.partyType == 'Supplier'
          ? await ApiService.delete(
              '${EndPoints.supplierReceipts}/${receipt.id}',
            )
          : await ApiService.delete(
              EndPoints.customerReceipt(receipt.id),
            );
      if (!_isSuccessful(response)) {
        errorToast(
            _message(response?.data, 'Unable to delete customer receipt.'));
        return false;
      }
      await loadCustomerReceipts();
      successToast('Customer receipt deleted successfully.');
      return true;
    } catch (error) {
      errorToast('Unable to delete customer receipt: $error');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> approveReceipt(CustomerReceipt receipt) async {
    if (isSaving.value ||
        receipt.id.isEmpty ||
        receipt.status.trim().toLowerCase() != 'draft') {
      return false;
    }
    isSaving.value = true;
    try {
      final latest = receipt.partyType == 'Supplier'
          ? await fetchPartyReceipt(
              receipt.id,
              partyType: 'Supplier',
            )
          : await fetchReceipt(receipt.id);
      if (latest == null) {
        errorToast(
          hasListError.value
              ? 'Unable to verify the latest receipt.'
              : 'This receipt is no longer available.',
        );
        return false;
      }
      if (latest.status.trim().toLowerCase() != 'draft') {
        errorToast('Only a Draft receipt can be approved.');
        return false;
      }
      final response = receipt.partyType == 'Supplier'
          ? await ApiService.post(
              '${EndPoints.supplierReceipts}/${receipt.id}/approve',
              null,
            )
          : await ApiService.post(
              EndPoints.customerReceiptApproval(receipt.id),
              null,
            );
      if (!_isSuccessful(response)) {
        errorToast(
          _message(response?.data, 'Unable to approve customer receipt.'),
        );
        return false;
      }
      await loadCustomerReceipts();
      successToast('Customer receipt approved successfully.');
      return true;
    } catch (error) {
      errorToast('Unable to approve customer receipt: $error');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  static String? validate(CustomerReceipt receipt) {
    if (receipt.receiptNumber.trim().isEmpty) {
      return 'Receipt number is required.';
    }
    final date = DateTime.tryParse(receipt.date);
    if (date == null ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(receipt.date) ||
        date.toIso8601String().substring(0, 10) != receipt.date) {
      return 'Enter a valid receipt date.';
    }
    if (!const {'Customer', 'Supplier'}.contains(receipt.partyType)) {
      return 'Select a party type.';
    }
    if (receipt.partyType == 'Customer' && receipt.customerId.trim().isEmpty) {
      return 'Select a customer.';
    }
    if (receipt.partyType == 'Supplier' && receipt.supplierId.trim().isEmpty) {
      return 'Select a supplier.';
    }
    if (!const {'Invoice by Invoice', 'Cumulative', 'Advance'}
        .contains(receipt.invoiceMode)) {
      return 'Select an invoice mode.';
    }
    if (receipt.invoiceMode == 'Invoice by Invoice' &&
        receipt.invoiceNumber.trim().isEmpty) {
      return 'Select an invoice.';
    }
    if (receipt.paymentMode != 'Cash' && receipt.paymentMode != 'UPI') {
      return 'Select a supported payment mode.';
    }
    if (!receipt.amount.isFinite || receipt.amount <= 0) {
      return 'Amount must be greater than zero.';
    }
    if (receipt.amount != receipt.amount.roundToDouble()) {
      return 'Amount must be a whole number of rupees.';
    }
    return null;
  }

  bool _isApprovedSale(Map<String, dynamic> sale) {
    return sale['approved'] == true;
  }

  List<CustomerReceiptInvoice> invoicesForCustomer(
    String customerId, {
    String? excludingReceiptId,
  }) =>
      resolveCustomerInvoiceBalances(
        customerId,
        approvedInvoices,
        receipts,
        excludingReceiptId: excludingReceiptId,
      ).where((invoice) => invoice.outstanding > 0.01).toList();

  CustomerReceiptInvoice? invoiceForCustomer(
      String customerId, String invoiceNumber,
      {String? excludingReceiptId}) {
    for (final invoice in invoicesForCustomer(
      customerId,
      excludingReceiptId: excludingReceiptId,
    )) {
      if (invoice.number == invoiceNumber) return invoice;
    }
    return null;
  }

  static List<CustomerReceiptInvoice> resolveCustomerInvoiceBalances(
      String customerId,
      List<CustomerReceiptInvoice> allSales,
      List<CustomerReceipt> allReceipts,
      {String? excludingReceiptId}) {
    final customerSales = allSales
        .where((sale) => sale.customerId == customerId && sale.approved)
        .toList()
      ..sort((a, b) {
        final dateOrder = _sortDate(a.invoiceDate).compareTo(
          _sortDate(b.invoiceDate),
        );
        if (dateOrder != 0) return dateOrder;
        final createdOrder = _sortDate(a.createdAt).compareTo(
          _sortDate(b.createdAt),
        );
        if (createdOrder != 0) return createdOrder;
        return a.id.compareTo(b.id);
      });

    var remainingCumulative = allReceipts
        .where((receipt) =>
            receipt.customerId == customerId &&
            receipt.invoiceMode == 'Cumulative' &&
            receipt.id != excludingReceiptId)
        .fold<double>(0, (sum, receipt) => sum + receipt.amount);

    return customerSales.map((sale) {
      final invoiceKeys = {
        sale.displayNumber,
        sale.number,
        sale.id,
      }..removeWhere((value) => value.isEmpty);
      final directPaid = allReceipts
          .where((receipt) =>
              receipt.customerId == customerId &&
              receipt.id != excludingReceiptId &&
              receipt.invoiceNumber.isNotEmpty &&
              invoiceKeys.contains(receipt.invoiceNumber))
          .fold<double>(0, (sum, receipt) => sum + receipt.amount);

      var outstanding =
          (sale.total - directPaid).clamp(0.0, double.infinity).toDouble();
      final applied = remainingCumulative.clamp(0.0, outstanding).toDouble();
      outstanding =
          (outstanding - applied).clamp(0.0, double.infinity).toDouble();
      remainingCumulative = (remainingCumulative - applied)
          .clamp(0.0, double.infinity)
          .toDouble();

      return sale.withBalance(
        paid: (sale.total - outstanding).clamp(0.0, double.infinity).toDouble(),
        outstanding: outstanding,
      );
    }).toList();
  }

  static DateTime _sortDate(String value) =>
      DateTime.tryParse(value) ?? DateTime.utc(1970);

  List<dynamic>? _extractList(dynamic data) {
    if (data is List) return data;
    if (data is Map) {
      if (data['success'] == false) return null;
      final value = data['data'];
      if (value is List) return value;
      if (value is Map && value['success'] == false) return null;
      if (value is Map && value['data'] is List) {
        return value['data'] as List<dynamic>;
      }
    }
    return null;
  }

  bool _isSuccessful(dynamic response) =>
      response != null &&
      (response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204) &&
      !(response.data is Map && response.data['success'] == false);

  String _message(dynamic data, String fallback) {
    if (data is Map) {
      final message = data['message'] ?? data['error'];
      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString().trim();
      }
    }
    return fallback;
  }
}

class CustomerReceiptInvoice {
  final String id;
  final String number;
  final String displayNumber;
  final String customerId;
  final String customerName;
  final String invoiceDate;
  final String createdAt;
  final double total;
  final double paid;
  final double outstanding;
  final bool approved;

  const CustomerReceiptInvoice({
    required this.number,
    required this.customerId,
    required this.customerName,
    this.id = '',
    this.displayNumber = '',
    this.invoiceDate = '',
    this.createdAt = '',
    this.total = 0,
    this.paid = 0,
    this.outstanding = 0,
    this.approved = true,
  });

  factory CustomerReceiptInvoice.fromSaleJson(Map<String, dynamic> json) {
    final customer = json['customer'] is Map
        ? Map<String, dynamic>.from(json['customer'] as Map)
        : const <String, dynamic>{};
    final storedNumber = (json['invoice_no'] ?? '').toString().trim();
    final id = (json['id'] ?? json['_id'] ?? '').toString().trim();
    final displayNumber =
        (json['directSaleNo'] ?? json['direct_sale_no'] ?? storedNumber)
            .toString()
            .trim();
    return CustomerReceiptInvoice(
      id: id,
      number: storedNumber,
      displayNumber: displayNumber,
      customerId:
          (json['customer_id'] ?? json['customerId'] ?? customer['id'] ?? '')
              .toString()
              .trim(),
      customerName:
          (json['customer_name'] ?? customer['name'] ?? '').toString().trim(),
      invoiceDate: (json['invoiceDate'] ??
              json['invoice_date'] ??
              json['sale_date'] ??
              '')
          .toString()
          .trim(),
      createdAt: (json['createdAt'] ?? '').toString().trim(),
      total: _invoiceAmount(
        json['invoiceTotal'] ?? json['invoice_total'] ?? json['total_amount'],
      ),
      approved: json['approved'] == true,
    );
  }

  CustomerReceiptInvoice withBalance({
    required double paid,
    required double outstanding,
  }) =>
      CustomerReceiptInvoice(
        id: id,
        number: number,
        displayNumber: displayNumber,
        customerId: customerId,
        customerName: customerName,
        invoiceDate: invoiceDate,
        createdAt: createdAt,
        total: total,
        paid: paid,
        outstanding: outstanding,
        approved: approved,
      );

  static double _invoiceAmount(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}

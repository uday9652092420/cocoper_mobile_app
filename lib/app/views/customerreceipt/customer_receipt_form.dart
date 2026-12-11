import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../controllers/customerreceipt/customer_receipt_controller.dart';
import '../../models/customer_receipt.dart';
import '../../models/purchase_invoice.dart';
import 'customer_receipt_attachment_preview.dart';
import '../../theme/app_theme.dart';

const _kInk = AppColors.textDefaultLight;
const _kMuted = AppColors.textLightGrayLight;
const _kLine = AppColors.borderLightGrayLight;
const _kGreen = AppColors.primaryLight;
const _maxAttachmentBytes = 10 * 1024 * 1024;

class CustomerReceiptFormView extends StatefulWidget {
  const CustomerReceiptFormView({
    super.key,
    required this.isEdit,
    this.receiptId = '',
    this.attachmentPicker,
  });

  final bool isEdit;
  final String receiptId;
  final Future<List<CustomerReceiptAttachment>?> Function()? attachmentPicker;

  @override
  State<CustomerReceiptFormView> createState() =>
      _CustomerReceiptFormViewState();
}

class _CustomerReceiptFormViewState extends State<CustomerReceiptFormView> {
  final CustomerReceiptController _controller =
      Get.find<CustomerReceiptController>();
  final _formKey = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _date = TextEditingController();
  final _amount = TextEditingController();
  final _remarks = TextEditingController();
  final _invoiceNumber = TextEditingController();
  String _partyType = 'Customer';
  String? _customerId;
  String? _supplierId;
  String _invoiceMode = 'Invoice by Invoice';
  String _paymentMode = 'Cash';
  CustomerReceipt? _receipt;
  CustomerReceiptCumulative? _cumulativeSummary;
  bool _isReadOnly = false;
  bool _loading = true;
  bool _loadingCumulative = false;
  bool _prefillCumulativeAmount = false;
  String? _loadError;
  String? _cumulativeError;
  int _cumulativeRequest = 0;
  String? _numberError;
  bool _isGeneratingNumber = false;
  bool _hasUserEditedNumber = false;
  bool _isPickingAttachments = false;
  bool _replaceExistingAttachments = false;
  final List<CustomerReceiptAttachment> _attachments = [];
  String? _attachmentError;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    if (widget.isEdit) {
      await _controller.loadFormLookups();
      if (!mounted) return;
      if (_controller.lookupError.value.isNotEmpty) {
        setState(() {
          _loading = false;
          _loadError = _controller.lookupError.value;
        });
        return;
      }
      final listedParty = _controller.receipts
          .where((item) => item.id == widget.receiptId)
          .map((item) => item.partyType)
          .firstWhere(
            (partyType) => partyType.isNotEmpty,
            orElse: () => 'Customer',
          );
      final receipt = listedParty == 'Supplier'
          ? await _controller.fetchPartyReceipt(
              widget.receiptId,
              partyType: 'Supplier',
            )
          : await _controller.fetchReceipt(widget.receiptId);
      if (!mounted) return;
      if (receipt == null) {
        setState(() {
          _loading = false;
          _loadError = _controller.receiptLoadError.value.isNotEmpty
              ? _controller.receiptLoadError.value
              : 'This receipt is no longer available.';
        });
        return;
      }
      if (receipt.status.trim().toLowerCase() != 'draft') {
        setState(() {
          _loading = false;
          _loadError = 'Only Draft customer receipts can be edited.';
        });
        return;
      }
      if (!const {'Invoice by Invoice', 'Cumulative'}
              .contains(receipt.invoiceMode) ||
          !const {'Cash', 'UPI'}.contains(receipt.paymentMode)) {
        setState(() {
          _loading = false;
          _loadError =
              'This receipt uses an unsupported mode and cannot be edited.';
        });
        return;
      }
      if (!_controller.customers
          .any((customer) => customer.id == receipt.customerId)) {
        setState(() {
          _loading = false;
          _loadError =
              'The receipt customer is unavailable in the current customer list.';
        });
        return;
      }
      if (receipt.invoiceMode == 'Invoice by Invoice' &&
          !_controller.approvedInvoices.any((invoice) =>
              invoice.number == receipt.invoiceNumber &&
              (invoice.customerId.isEmpty ||
                  invoice.customerId == receipt.customerId))) {
        setState(() {
          _loading = false;
          _loadError =
              'The receipt invoice is unavailable in the approved invoice list.';
        });
        return;
      }
      _receipt = receipt;
      _number.text = receipt.receiptNumber;
      _date.text = _displayDate(receipt.date);
      _amount.text = receipt.amount == receipt.amount.roundToDouble()
          ? receipt.amount.toInt().toString()
          : receipt.amount.toString();
      _remarks.text = receipt.remarks;
      _invoiceNumber.text = receipt.invoiceNumber;
      _partyType = receipt.partyType.isEmpty ? 'Customer' : receipt.partyType;
      _customerId = receipt.customerId.isEmpty ? null : receipt.customerId;
      _supplierId = receipt.supplierId.isEmpty ? null : receipt.supplierId;
      _invoiceMode = receipt.invoiceMode;
      _paymentMode = receipt.paymentMode;
    } else {
      _date.text = DateFormat('dd/MM/yyyy').format(DateTime.now());
      if (!mounted) return;
      setState(() => _loading = false);
      unawaited(_loadNewReceiptLookups());
      unawaited(_generateReceiptNumber());
      return;
    }
    if (mounted) {
      setState(() => _loading = false);
      if (_invoiceMode == 'Cumulative' && _selectedPartyId != null) {
        unawaited(_loadCumulativeBalance(_selectedPartyId!));
      }
    }
  }

  Future<void> _loadNewReceiptLookups() async {
    await _controller.loadFormLookups();
    if (mounted) setState(() {});
  }

  Future<void> _retryLookups() async {
    if (_controller.isLoadingForm.value) return;
    await _loadNewReceiptLookups();
  }

  Future<void> _generateReceiptNumber() async {
    if (_isGeneratingNumber) return;
    setState(() {
      _isGeneratingNumber = true;
      _numberError = null;
    });
    final number = _partyType == 'Supplier'
        ? await _controller.generateSupplierReceiptNumber()
        : await _controller.generateReceiptNumber();
    if (!mounted) return;
    setState(() {
      _isGeneratingNumber = false;
      if (number == null) {
        _numberError = 'Could not generate a receipt number. Retry or enter '
            'one manually.';
      } else if (!_hasUserEditedNumber) {
        _number.text = number;
        _numberError = null;
      } else {
        _numberError = null;
      }
    });
  }

  @override
  void dispose() {
    _number.dispose();
    _date.dispose();
    _amount.dispose();
    _remarks.dispose();
    _invoiceNumber.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title =
        widget.isEdit ? 'Edit Customer Receipt' : 'New Customer Receipt';
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: Text(title),
        foregroundColor: _kInk,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () => Get.back<void>(),
            child: const Text('Close'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _kGreen))
          : _loadError != null
              ? _buildLoadError()
              : _buildForm(),
    );
  }

  Widget _buildLoadError() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: _kMuted, size: 36),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(onPressed: _initialize, child: const Text('Retry')),
            ],
          ),
        ),
      );

  Widget _buildForm() => Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: _kLine),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_controller.isLoadingForm.value ||
                            _controller.lookupError.value.isNotEmpty) ...[
                          _lookupStatus(),
                          const SizedBox(height: 14),
                        ],
                        if (_isReadOnly) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.fieldFill,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _kLine),
                            ),
                            child: const Text(
                              'Approved · Read-only',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _kMuted,
                              ),
                            ),
                          ),
                        ],
                        _twoFields(
                          _receiptNumberField(),
                          _input(
                            'Date',
                            _date,
                            required: true,
                            readOnly: true,
                            onTap: _isReadOnly ? null : _pickDate,
                            suffixIcon:
                                const Icon(Icons.calendar_today_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _partyTypeField(),
                        const SizedBox(height: 8),
                        _twoFields(
                          _partyField(),
                          _dropdown(
                            'Invoice Mode',
                            _invoiceMode,
                            const [
                              'Invoice by Invoice',
                              'Cumulative',
                            ],
                            (value) {
                              setState(() {
                                _invoiceMode = value!;
                                _invoiceNumber.clear();
                                _amount.clear();
                                _clearCumulativeBalance();
                                _prefillCumulativeAmount =
                                    _invoiceMode == 'Cumulative';
                              });
                              if (_invoiceMode == 'Cumulative' &&
                                  _selectedPartyId != null) {
                                unawaited(
                                  _loadCumulativeBalance(_selectedPartyId!),
                                );
                              }
                            },
                          ),
                        ),
                        if (!_controller.isLoadingForm.value &&
                            _controller.customers.isEmpty) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'No customers are available.',
                            style: TextStyle(fontSize: 12, color: _kMuted),
                          ),
                        ],
                        const SizedBox(height: 14),
                        if (_invoiceMode == 'Invoice by Invoice') ...[
                          _invoiceField(),
                          if (!_controller.isLoadingForm.value &&
                              _controller
                                  .invoicesForCustomer(_customerId ?? '')
                                  .isEmpty) ...[
                            const SizedBox(height: 6),
                            const Text(
                              'No approved invoices are available for this '
                              'customer.',
                              style: TextStyle(fontSize: 12, color: _kMuted),
                            ),
                          ],
                          const SizedBox(height: 14),
                        ],
                        if (widget.isEdit &&
                            _receipt?.hasAttachmentFields != true) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF7E6),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFEAD6A7),
                              ),
                            ),
                            child: const Text(
                              'The receipt details do not include attachment '
                              'data. To protect existing files, confirm '
                              'replacement after selecting the files to save.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF765B1B),
                              ),
                            ),
                          ),
                        ],
                        _twoFields(
                          _dropdown(
                            'Payment Mode',
                            _paymentMode,
                            const ['Cash', 'UPI'],
                            (value) => setState(() => _paymentMode = value!),
                          ),
                          _input(
                            'Amount',
                            _amount,
                            required: true,
                            numeric: true,
                            prefixText: '₹ ',
                            onChanged: (_) => _prefillCumulativeAmount = false,
                          ),
                        ),
                        if (_invoiceMode == 'Cumulative') _cumulativeBalance(),
                        const SizedBox(height: 14),
                        _attachmentSection(),
                        const SizedBox(height: 14),
                        _input('Remarks', _remarks, maxLines: 2),
                      ],
                    ),
                  ),
                ),
              ),
              _buildSaveButton(),
            ],
          ),
        ),
      );

  Widget _partyTypeField() => RadioGroup<String>(
        groupValue: _partyType,
        onChanged: (value) {
          if (!_isReadOnly && value != null && value.isNotEmpty) {
            _onPartyTypeChanged(value);
          }
        },
        child: Row(
          children: [
            _partyRadio('Customer'),
            const SizedBox(width: 20),
            _partyRadio('Supplier'),
          ],
        ),
      );

  Widget _partyRadio(String value) => InkWell(
        onTap: _isReadOnly ? null : () => _onPartyTypeChanged(value),
        borderRadius: BorderRadius.circular(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Radio<String>(value: value, activeColor: _kGreen),
            Text(value, style: const TextStyle(color: _kInk)),
          ],
        ),
      );

  void _onPartyTypeChanged(String partyType) {
    if (partyType == _partyType) return;
    setState(() {
      _partyType = partyType;
      _customerId = null;
      _supplierId = null;
      _invoiceNumber.clear();
      _amount.clear();
      _clearCumulativeBalance();
    });
    unawaited(_generateReceiptNumber());
  }

  Widget _partyField() =>
      _partyType == 'Supplier' ? _supplierField() : _customerField();

  Widget _customerField() => DropdownButtonFormField<String>(
        initialValue: _customerId,
        isExpanded: true,
        decoration: _decoration('Customer'),
        hint: const Text('Select customer'),
        items: [
          for (final customer in _controller.customers)
            DropdownMenuItem(
              value: customer.id,
              child: Text(customer.label, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _isReadOnly || _controller.isLoadingForm.value
            ? null
            : _onCustomerChanged,
        validator: (value) =>
            (value?.isNotEmpty ?? false) ? null : 'Select a customer.',
      );

  Widget _supplierField() => DropdownButtonFormField<String>(
        key: const ValueKey('customer-receipt-supplier'),
        initialValue: _supplierId,
        isExpanded: true,
        decoration: _decoration('Supplier'),
        hint: const Text('Select supplier'),
        items: [
          for (final supplier in _controller.suppliers)
            DropdownMenuItem(
              value: supplier.id,
              child: Text(supplier.label, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _isReadOnly ? null : _onSupplierChanged,
        validator: (value) =>
            _partyType == 'Supplier' && (value?.isNotEmpty ?? false)
                ? null
                : _partyType == 'Supplier'
                    ? 'Select a supplier.'
                    : null,
      );

  Widget _receiptNumberField() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _input(
            'Receipt Number',
            _number,
            required: true,
            onChanged: (_) => _hasUserEditedNumber = true,
            suffixIcon: _isGeneratingNumber
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          if (_numberError != null && !widget.isEdit) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _numberError!,
                    style: const TextStyle(
                      color: Color(0xFFB3261E),
                      fontSize: 11,
                    ),
                  ),
                ),
                TextButton(
                  onPressed:
                      _isGeneratingNumber ? null : _generateReceiptNumber,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(40, 32),
                  ),
                  child: _isGeneratingNumber
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Retry'),
                ),
              ],
            ),
          ],
        ],
      );

  void _onCustomerChanged(String? customerId) {
    setState(() {
      _customerId = customerId;
      _invoiceNumber.clear();
      _amount.clear();
      _clearCumulativeBalance();
      _prefillCumulativeAmount =
          _invoiceMode == 'Cumulative' && customerId != null;
    });
    if (_invoiceMode == 'Cumulative' && customerId != null) {
      unawaited(_loadCumulativeBalance(customerId));
    }
  }

  void _onSupplierChanged(String? supplierId) {
    setState(() {
      _supplierId = supplierId;
      _invoiceNumber.clear();
      _amount.clear();
      _clearCumulativeBalance();
      _prefillCumulativeAmount =
          _invoiceMode == 'Cumulative' && supplierId != null;
    });
    if (_invoiceMode == 'Cumulative' && supplierId != null) {
      unawaited(_loadCumulativeBalance(supplierId));
    }
  }

  void _clearCumulativeBalance() {
    _cumulativeRequest++;
    _cumulativeSummary = null;
    _loadingCumulative = false;
    _cumulativeError = null;
  }

  String? get _selectedPartyId =>
      _partyType == 'Customer' ? _customerId : _supplierId;

  String? get _excludedReceiptId {
    if (!widget.isEdit || _receipt?.customerId != _customerId) return null;
    return _receipt?.id;
  }

  String get _supplierName {
    for (final supplier in _controller.suppliers) {
      if (supplier.id == _supplierId) return supplier.label;
    }
    return _receipt?.supplierName ?? '';
  }

  Future<void> _loadCumulativeBalance(String partyId) async {
    final partyType = _partyType;
    final request = ++_cumulativeRequest;
    setState(() {
      _cumulativeSummary = null;
      _loadingCumulative = true;
      _cumulativeError = null;
    });
    try {
      final summary = partyType == 'Customer'
          ? await _controller.fetchCustomerReceiptCumulative(
              partyId,
              excludeReceiptId: _excludedReceiptId,
            )
          : await _controller.fetchSupplierReceiptCumulative(partyId);
      if (!mounted ||
          request != _cumulativeRequest ||
          partyId != _selectedPartyId ||
          partyType != _partyType ||
          _invoiceMode != 'Cumulative') {
        return;
      }
      setState(() {
        _cumulativeSummary = summary;
        _loadingCumulative = false;
        if (_prefillCumulativeAmount) {
          _amount.text = _wholeRupeeAmount(summary.outstanding);
          _prefillCumulativeAmount = false;
        }
      });
    } catch (error) {
      if (!mounted ||
          request != _cumulativeRequest ||
          partyId != _selectedPartyId ||
          partyType != _partyType ||
          _invoiceMode != 'Cumulative') {
        return;
      }
      setState(() {
        _loadingCumulative = false;
        _cumulativeError =
            'Unable to load the ${partyType.toLowerCase()} balance: $error';
      });
    }
  }

  Widget _cumulativeBalance() {
    final summary = _cumulativeSummary;
    if (_loadingCumulative) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Loading ${_partyType.toLowerCase()} balance…',
            style: const TextStyle(fontSize: 12, color: _kMuted),
          ),
        ),
      );
    }
    if (_cumulativeError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1F0),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFF1C7C4)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.error_outline,
                color: Color(0xFFB3261E),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _cumulativeError!,
                  style: const TextStyle(fontSize: 12, color: _kMuted),
                ),
              ),
              if (_selectedPartyId != null)
                TextButton(
                  onPressed: () => _loadCumulativeBalance(_selectedPartyId!),
                  child: const Text('Retry'),
                ),
            ],
          ),
        ),
      );
    }
    if (summary == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        'Total invoices: ₹${_formatAmount(summary.totalInvoices)} · '
        'Paid: ₹${_formatAmount(summary.paid)} · '
        'Outstanding: ₹${_formatAmount(summary.outstanding)}',
        style: const TextStyle(fontSize: 12, color: _kMuted),
      ),
    );
  }

  Widget _invoiceField() {
    if (_partyType == 'Supplier') return _supplierInvoiceField();
    final invoices = _controller.invoicesForCustomer(
      _customerId ?? '',
      excludingReceiptId: widget.isEdit ? _receipt?.id : null,
    );
    if (widget.isEdit &&
        _invoiceNumber.text.isNotEmpty &&
        invoices.every((invoice) => invoice.number != _invoiceNumber.text)) {
      CustomerReceiptInvoice? original;
      for (final invoice in _controller.approvedInvoices) {
        if (invoice.number == _invoiceNumber.text &&
            invoice.customerId == _customerId) {
          original = invoice;
          break;
        }
      }
      if (original != null) invoices.add(original);
    }
    return DropdownButtonFormField<String>(
      key: ValueKey('invoice-$_customerId-$_invoiceMode'),
      initialValue: _invoiceNumber.text.isEmpty ? null : _invoiceNumber.text,
      isExpanded: true,
      decoration: _decoration('Invoice No'),
      hint: const Text('Select invoice'),
      items: [
        for (final invoice in invoices)
          DropdownMenuItem(
            value: invoice.number,
            child: Text(
              '${invoice.number} · ${_formatAmount(invoice.total)}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _isReadOnly || _controller.isLoadingForm.value
          ? null
          : (value) => setState(() {
                _invoiceNumber.text = value ?? '';
                final invoice = value == null
                    ? null
                    : _controller.invoiceForCustomer(
                        _customerId ?? '',
                        value,
                        excludingReceiptId: widget.isEdit ? _receipt?.id : null,
                      );
                _amount.text = invoice == null
                    ? ''
                    : _wholeRupeeAmount(invoice.outstanding);
              }),
      validator: (value) {
        if (value?.isNotEmpty != true) return 'Select an invoice.';
        if (_controller.invoiceForCustomer(
              _customerId ?? '',
              value!,
              excludingReceiptId: widget.isEdit ? _receipt?.id : null,
            ) ==
            null) {
          return 'Select an unpaid invoice for this customer.';
        }
        return null;
      },
    );
  }

  Widget _supplierInvoiceField() {
    final invoices = _controller.supplierInvoices
        .where((invoice) =>
            invoice.supplierId == _supplierId && invoice.outstandingAmount > 0)
        .toList(growable: false);
    final selectedAvailable = _invoiceNumber.text.isNotEmpty &&
        invoices.any((invoice) => invoice.invoiceNumber == _invoiceNumber.text);
    return DropdownButtonFormField<String>(
      key: ValueKey('supplier-receipt-invoice-$_supplierId'),
      initialValue: selectedAvailable ? _invoiceNumber.text : null,
      isExpanded: true,
      decoration: _decoration('Supplier Invoice'),
      hint: Text(
        _supplierId == null
            ? 'Select a supplier first'
            : 'Select supplier invoice',
      ),
      items: [
        for (final invoice in invoices)
          DropdownMenuItem(
            value: invoice.invoiceNumber,
            child: Text(
              '${invoice.invoiceNumber} · Outstanding '
              '₹${_formatAmount(invoice.outstandingAmount)}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _isReadOnly
          ? null
          : (value) => setState(() {
                _invoiceNumber.text = value ?? '';
                PurchaseInvoice? invoice;
                for (final item in invoices) {
                  if (item.invoiceNumber == value) {
                    invoice = item;
                    break;
                  }
                }
                _amount.text = invoice == null
                    ? ''
                    : _wholeRupeeAmount(invoice.outstandingAmount);
              }),
      validator: (value) =>
          value == null || value.isEmpty ? 'Select a supplier invoice.' : null,
    );
  }

  Widget _attachmentSection() {
    final currentReceipt = _receipt;
    final existingNames = currentReceipt?.hasAttachmentFields == true
        ? CustomerReceiptAttachment.attachmentNamesFromJson(
            currentReceipt?.attachmentNamesJson,
          )
        : null;
    final existingAttachments = currentReceipt?.hasAttachmentFields == true
        ? CustomerReceiptAttachment.attachmentsFromJson(
            namesJson: currentReceipt?.attachmentNamesJson,
            filesJson: currentReceipt?.attachmentFilesJson,
          )
        : const <CustomerReceiptAttachment>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('Payment Screenshot'),
        const SizedBox(height: 6),
        if (existingNames != null && existingNames.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.fieldFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kLine),
            ),
            child: Text(
              'Existing attachment(s): $existingNames',
              style: const TextStyle(fontSize: 12, color: _kMuted),
            ),
          ),
        ],
        for (final attachment in existingAttachments)
          _existingAttachmentTile(attachment),
        if (widget.isEdit &&
            (existingNames?.isNotEmpty == true ||
                _receipt?.hasAttachmentFields != true ||
                ((_receipt?.attachmentNamesJson?.isNotEmpty ?? false) &&
                    existingNames == null) ||
                (_receipt?.attachmentFilesJson?.isNotEmpty ?? false) &&
                    existingNames == null)) ...[
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _replaceExistingAttachments,
              onChanged: _isReadOnly
                  ? null
                  : (value) => setState(
                        () => _replaceExistingAttachments = value ?? false,
                      ),
              title: const Text(
                'Replace existing attachments with selected files',
                style: TextStyle(fontSize: 12, color: _kInk),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ),
        ],
        OutlinedButton.icon(
          onPressed:
              _isReadOnly || _isPickingAttachments ? null : _pickAttachments,
          icon: _isPickingAttachments
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.attach_file),
          label: Text(_isPickingAttachments
              ? 'Opening files…'
              : _attachments.isEmpty
                  ? 'Attach File / Upload Attachment'
                  : 'Add Files'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _kInk,
            side: const BorderSide(color: _kLine),
            minimumSize: const Size(double.infinity, 46),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'PDF, JPG, JPEG, or PNG · up to 10 MB total',
          style: TextStyle(fontSize: 11, color: _kMuted),
        ),
        if (widget.isEdit && _attachments.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            _replaceExistingAttachments
                ? 'Selected files will replace the existing attachments.'
                : 'Selected files will be added to the existing attachments.',
            style: const TextStyle(fontSize: 11, color: _kMuted),
          ),
        ],
        if (_attachments.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (var index = 0; index < _attachments.length; index++)
            _attachmentTile(index),
        ],
        if (_attachmentError != null) ...[
          const SizedBox(height: 6),
          Text(
            _attachmentError!,
            style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _attachmentTile(int index) {
    final attachment = _attachments[index];
    final extension = attachment.name.split('.').last.toLowerCase();
    final icon = extension == 'pdf'
        ? Icons.picture_as_pdf_outlined
        : Icons.image_outlined;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.fieldFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kLine),
      ),
      child: Row(
        children: [
          Icon(icon, color: _kGreen, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              attachment.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: _kInk),
            ),
          ),
          IconButton(
            tooltip: 'View ${attachment.name}',
            onPressed: () => showCustomerReceiptAttachmentPreview(
              context,
              attachment,
            ),
            icon: const Icon(Icons.visibility_outlined, size: 19),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            tooltip: 'Remove ${attachment.name}',
            onPressed: _isReadOnly
                ? null
                : () => setState(() {
                      _attachments.removeAt(index);
                      _attachmentError = null;
                    }),
            icon: const Icon(Icons.close, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _existingAttachmentTile(CustomerReceiptAttachment attachment) {
    final isPdf = attachment.name.toLowerCase().endsWith('.pdf');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.fieldFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kLine),
      ),
      child: Row(
        children: [
          Icon(
            isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
            color: _kGreen,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              attachment.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: _kInk),
            ),
          ),
          TextButton.icon(
            onPressed: () => showCustomerReceiptAttachmentPreview(
              context,
              attachment,
            ),
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('View'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAttachments() async {
    if (_isPickingAttachments) return;
    setState(() {
      _isPickingAttachments = true;
      _attachmentError = null;
    });
    try {
      final picked = widget.attachmentPicker != null
          ? await widget.attachmentPicker!.call()
          : await _pickDeviceAttachments();
      if (!mounted || picked == null || picked.isEmpty) return;

      for (final attachment in picked) {
        if (CustomerReceiptAttachment.mimeTypeForName(attachment.name) ==
            null) {
          setState(() {
            _attachmentError =
                'Unsupported file "${attachment.name}". Choose a PDF, JPG, '
                'JPEG, or PNG file.';
          });
          return;
        }
        if (attachment.bytes.isEmpty) {
          setState(() {
            _attachmentError =
                'Could not read "${attachment.name}". Choose the file again.';
          });
          return;
        }
      }

      final newTotal = [
        ..._attachments,
        ...picked,
      ].fold<int>(0, (total, file) => total + file.bytes.length);
      if (newTotal > _maxAttachmentBytes) {
        setState(() {
          _attachmentError =
              'Selected attachments exceed the 10 MB total size limit.';
        });
        return;
      }
      setState(() {
        _attachments.addAll(picked);
        _attachmentError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _attachmentError = 'Unable to select attachments: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _isPickingAttachments = false);
      }
    }
  }

  Future<List<CustomerReceiptAttachment>?> _pickDeviceAttachments() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      allowMultiple: true,
      withReadStream: true,
    );
    if (result == null) return null;
    final selectedSize = result.files.fold<int>(
      0,
      (total, file) => total + file.size,
    );
    final currentlySelectedSize = _attachments.fold<int>(
      0,
      (total, file) => total + file.bytes.length,
    );
    if (currentlySelectedSize + selectedSize > _maxAttachmentBytes) {
      throw const FormatException(
        'Selected attachments exceed the 10 MB total size limit.',
      );
    }
    final files = <CustomerReceiptAttachment>[];
    for (final file in result.files) {
      final bytes = file.bytes ?? await _readPickedFile(file);
      if (currentlySelectedSize +
              files.fold<int>(0, (total, item) => total + item.bytes.length) +
              bytes.length >
          _maxAttachmentBytes) {
        throw const FormatException(
          'Selected attachments exceed the 10 MB total size limit.',
        );
      }
      files.add(CustomerReceiptAttachment(name: file.name, bytes: bytes));
    }
    return files;
  }

  Future<Uint8List> _readPickedFile(PlatformFile file) async {
    final stream = file.readStream;
    if (stream == null) {
      return file.xFile.readAsBytes();
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      builder.add(chunk);
      if (builder.length > _maxAttachmentBytes) {
        throw const FormatException(
          'Selected attachments exceed the 10 MB total size limit.',
        );
      }
    }
    return builder.takeBytes();
  }

  Widget _lookupStatus() {
    final loading = _controller.isLoadingForm.value;
    final message = loading
        ? 'Loading customers and eligible invoices…'
        : _controller.lookupError.value;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: loading ? AppColors.fieldFill : const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kLine),
      ),
      child: Row(
        children: [
          if (loading)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.error_outline, color: Color(0xFFB3261E), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: _kMuted),
            ),
          ),
          if (!loading)
            TextButton(
              onPressed: _retryLookups,
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  Widget _dropdown(
    String label,
    String current,
    List<String> values,
    ValueChanged<String?> onChanged,
  ) =>
      DropdownButtonFormField<String>(
        initialValue: current,
        isExpanded: true,
        decoration: _decoration(label),
        items: [
          for (final value in values)
            DropdownMenuItem(value: value, child: Text(value)),
        ],
        onChanged: _isReadOnly ? null : onChanged,
      );

  Widget _input(
    String label,
    TextEditingController controller, {
    bool required = false,
    bool readOnly = false,
    bool numeric = false,
    int maxLines = 1,
    VoidCallback? onTap,
    ValueChanged<String>? onChanged,
    Widget? suffixIcon,
    String? prefixText,
  }) =>
      TextFormField(
        controller: controller,
        onChanged: onChanged,
        enabled: !_isReadOnly,
        readOnly: readOnly || _isReadOnly,
        maxLines: maxLines,
        onTap: onTap,
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        inputFormatters:
            numeric ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: _decoration(label).copyWith(
          suffixIcon: suffixIcon,
          prefixText: prefixText,
        ),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (required && text.isEmpty) return '$label is required.';
          if (numeric && text.isNotEmpty) {
            final amount = double.tryParse(text);
            if (amount == null || !amount.isFinite || amount <= 0) {
              return 'Enter an amount greater than zero.';
            }
            if (amount != amount.roundToDouble()) {
              return 'Amount must be a whole number of rupees.';
            }
          }
          return null;
        },
      );

  Widget _fieldLabel(String label) => Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      );

  Widget _twoFields(Widget first, Widget second) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return Column(
        children: [
          first,
          const SizedBox(height: 14),
          second,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    );
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFFAFBFA),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kLine),
        ),
      );

  Widget _buildSaveButton() {
    if (_isReadOnly) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Obx(
        () {
          final isSaving = _controller.isSaving.value;
          final saveDisabled =
              isSaving || (_replaceExistingAttachments && _attachments.isEmpty);
          Widget button({
            required String label,
            required VoidCallback? onPressed,
            bool primary = false,
          }) =>
              SizedBox(
                width: double.infinity,
                child: primary
                    ? ElevatedButton(
                        onPressed: onPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: isSaving && label != 'Approve'
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(label),
                      )
                    : OutlinedButton(
                        onPressed: onPressed,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0E8F86),
                          side: const BorderSide(color: Color(0xFF0E8F86)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(label),
                      ),
              );

          return Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            color: Colors.white,
            child: widget.isEdit
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      button(
                        label: isSaving ? 'Saving…' : 'Save Changes',
                        onPressed: saveDisabled ? null : _save,
                        primary: true,
                      ),
                      const SizedBox(height: 8),
                      button(
                        label: isSaving ? 'Approving…' : 'Approve',
                        onPressed: isSaving ? null : _confirmApprove,
                      ),
                    ],
                  )
                : button(
                    label: isSaving ? 'Saving…' : 'Save',
                    onPressed: saveDisabled ? null : _save,
                    primary: true,
                  ),
          );
        },
      ),
    );
  }

  Future<void> _confirmApprove() async {
    final receipt = _receipt;
    if (receipt == null || _controller.isSaving.value) return;
    if (_formKey.currentState?.validate() != true) return;
    final editedReceipt = _receiptFromForm();
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('Approve Customer Receipt'),
        content: Text('Approve ${receipt.receiptNumber}?'),
        actions: [
          TextButton(
            onPressed: () => Get.back<bool>(result: false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Get.back<bool>(result: true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final saved = await _persistReceipt(editedReceipt);
    if (!saved || !mounted) return;
    final approved = await _controller.approveReceipt(editedReceipt);
    if (approved && mounted) {
      setState(() => _isReadOnly = true);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await _persistReceipt(_receiptFromForm());
    if (saved && mounted) Get.back<void>();
  }

  Future<bool> _persistReceipt(CustomerReceipt receipt) =>
      _controller.saveReceipt(
        receipt,
        isEdit: widget.isEdit,
        attachments: _attachments,
        replaceExistingAttachments: _replaceExistingAttachments,
      );

  CustomerReceipt _receiptFromForm() {
    final amount = int.parse(_amount.text.trim()).toDouble();
    final date = DateFormat('dd/MM/yyyy').parseStrict(_date.text.trim());
    return CustomerReceipt(
      id: _receipt?.id ?? '',
      receiptNumber: _number.text.trim(),
      date: DateFormat('yyyy-MM-dd').format(date),
      partyType: _partyType,
      customerId: _customerId ?? '',
      supplierId: _partyType == 'Supplier' ? (_supplierId ?? '') : '',
      supplierName: _supplierName,
      invoiceMode: _invoiceMode,
      invoiceNumber: _invoiceMode == 'Invoice by Invoice'
          ? _invoiceNumber.text.trim()
          : '',
      paymentMode: _paymentMode,
      remarks: _remarks.text.trim(),
      amount: amount,
      status: _receipt?.status ?? 'Draft',
      attachmentNamesJson: _receipt?.attachmentNamesJson,
      attachmentFilesJson: _receipt?.attachmentFilesJson,
      hasAttachmentFields: _receipt?.hasAttachmentFields ?? false,
    );
  }

  Future<void> _pickDate() async {
    final current = DateFormat('dd/MM/yyyy').parseStrict(_date.text);
    final selected = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 10),
    );
    if (selected != null && mounted) {
      _date.text = DateFormat('dd/MM/yyyy').format(selected);
    }
  }

  String _displayDate(String date) {
    final parsed = DateTime.tryParse(date);
    return parsed == null ? date : DateFormat('dd/MM/yyyy').format(parsed);
  }

  String _formatAmount(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();

  String _wholeRupeeAmount(double value) => (value + 1e-9).floor().toString();
}

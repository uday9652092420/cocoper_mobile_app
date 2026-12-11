import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../controllers/supplierpayments/supplier_payment_controller.dart';
import '../../custome_widgets/custome_confirmation_dialog.dart';
import '../../models/lookup_option.dart';
import '../../models/purchase_invoice.dart';
import '../../models/supplier_payment.dart';
import '../../theme/app_theme.dart';

const _ink = AppColors.textDefaultLight;
const _muted = AppColors.textLightGrayLight;
const _line = AppColors.borderLightGrayLight;
const _green = AppColors.primaryLight;
const _maxAttachmentBytes = 10 * 1024 * 1024;

class SupplierPaymentFormView extends StatefulWidget {
  const SupplierPaymentFormView({
    super.key,
    required this.isEdit,
    this.paymentId = '',
  });

  final bool isEdit;
  final String paymentId;

  @override
  State<SupplierPaymentFormView> createState() =>
      _SupplierPaymentFormViewState();
}

class _SupplierPaymentFormViewState extends State<SupplierPaymentFormView> {
  final SupplierPaymentController _controller =
      Get.find<SupplierPaymentController>();
  final _formKey = GlobalKey<FormState>();
  final _paymentNumber = TextEditingController();
  final _date = TextEditingController();
  final _amount = TextEditingController();
  final _remarks = TextEditingController();
  String _partyType = 'Supplier';
  String? _supplierId;
  String? _customerId;
  String? _invoiceId;
  String _invoiceMode = 'Invoice by Invoice';
  String _paymentMode = 'Cash';
  SupplierPayment? _existingPayment;
  SupplierPaymentCumulative? _cumulativeSummary;
  bool _loading = true;
  bool _loadingCumulative = false;
  String? _loadError;
  String? _cumulativeError;
  int _cumulativeRequest = 0;
  bool _replaceAttachments = false;
  bool _pickingAttachments = false;
  String? _attachmentError;
  final List<SupplierPaymentAttachment> _attachments = [];

  @override
  void initState() {
    super.initState();
    _date.text = DateFormat('dd/MM/yyyy').format(DateTime.now());
    unawaited(_initialize());
  }

  @override
  void dispose() {
    _paymentNumber.dispose();
    _date.dispose();
    _amount.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });

    await _controller.loadLookups();
    if (!mounted) return;
    if (_controller.lookupError.value.isNotEmpty) {
      setState(() {
        _loading = false;
        _loadError = _controller.lookupError.value;
      });
      return;
    }

    if (widget.isEdit) {
      final payment =
          await _controller.loadSupplierPaymentById(widget.paymentId);
      if (!mounted) return;
      if (payment == null) {
        setState(() {
          _loading = false;
          _loadError = _controller.detailError.value.isNotEmpty
              ? _controller.detailError.value
              : 'Supplier payment is unavailable.';
        });
        return;
      }
      _existingPayment = payment;
      _paymentNumber.text = payment.paymentNumber;
      final date = DateTime.tryParse(payment.date);
      _date.text =
          date == null ? payment.date : DateFormat('dd/MM/yyyy').format(date);
      _amount.text = _formatAmount(payment.amount);
      _remarks.text = payment.remarks;
      _partyType = payment.partyType;
      _supplierId = payment.supplierId.isEmpty ? null : payment.supplierId;
      _customerId = payment.customerId.isEmpty ? null : payment.customerId;
      _invoiceId = payment.partyType == 'Customer'
          ? (payment.customerInvoiceId.isEmpty
              ? null
              : payment.customerInvoiceId)
          : (payment.purchaseInvoiceId.isEmpty
              ? null
              : payment.purchaseInvoiceId);
      _invoiceMode = payment.invoiceMode;
      _paymentMode = payment.paymentMode;
    } else {
      final number = await _controller.generatePaymentNumber();
      if (!mounted) return;
      _paymentNumber.text = number ?? '';
      if (number == null) {
        setState(() {
          _loading = false;
          _loadError = 'Payment number could not be generated. Retry to load '
              'the payment form.';
        });
        return;
      }
    }

    if (mounted) {
      setState(() => _loading = false);
      if (_invoiceMode == 'Cumulative' && _selectedPartyId != null) {
        unawaited(_loadCumulativeBalance(_selectedPartyId!));
      }
    }
  }

  Future<void> _retry() async {
    if (_controller.isLoadingLookups.value ||
        _controller.isLoadingDetail.value) {
      return;
    }
    await _initialize();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: Text(
          widget.isEdit ? 'Edit Supplier Payment' : 'New Supplier Payment',
        ),
        foregroundColor: _ink,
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
          ? const Center(child: CircularProgressIndicator(color: _green))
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
              const Icon(Icons.error_outline, color: _muted, size: 36),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(onPressed: _retry, child: const Text('Retry')),
            ],
          ),
        ),
      );

  Widget _buildForm() => Form(
        key: _formKey,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: _line),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _twoFields(
                              _textField(
                                'Payment Number',
                                _paymentNumber,
                                readOnly: true,
                                suffixIcon: widget.isEdit
                                    ? null
                                    : const Icon(Icons.auto_awesome_outlined),
                              ),
                              _textField(
                                'Payment Date',
                                _date,
                                readOnly: true,
                                onTap: _pickDate,
                                suffixIcon:
                                    const Icon(Icons.calendar_today_outlined),
                              ),
                            ),
                            const SizedBox(height: 14),
                            _partyTypeField(),
                            const SizedBox(height: 8),
                            _twoFields(_partyField(), _invoiceModeField()),
                            const SizedBox(height: 14),
                            if (_invoiceMode == 'Invoice by Invoice') ...[
                              _invoiceField(),
                              const SizedBox(height: 14),
                            ],
                            _twoFields(_paymentModeField(), _amountField()),
                            if (_invoiceMode == 'Cumulative')
                              _cumulativeBalance(),
                            const SizedBox(height: 14),
                            _attachmentSection(),
                            const SizedBox(height: 14),
                            _textField(
                              'Remarks',
                              _remarks,
                              maxLines: 3,
                              isRequired: false,
                            ),
                            if (_controller.lookupError.value.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _inlineError(
                                _controller.lookupError.value,
                                onRetry: _retry,
                              ),
                            ],
                          ],
                        ),
                      ),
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
        onChanged: (selected) {
          if (widget.isEdit && _existingPayment?.approved == true) return;
          if (selected != null && selected.isNotEmpty) {
            _onPartyTypeChanged(selected);
          }
        },
        child: Row(
          children: [
            _partyRadio('Supplier'),
            const SizedBox(width: 20),
            _partyRadio('Customer'),
          ],
        ),
      );

  Widget _partyRadio(String value) => InkWell(
        onTap: widget.isEdit && _existingPayment?.approved == true
            ? null
            : () => _onPartyTypeChanged(value),
        borderRadius: BorderRadius.circular(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Radio<String>(
              value: value,
              activeColor: _green,
            ),
            Text(value, style: const TextStyle(color: _ink)),
          ],
        ),
      );

  Widget _partyField() =>
      _partyType == 'Customer' ? _customerField() : _supplierField();

  Widget _supplierField() {
    final suppliers = _controller.suppliers.toList();
    if (_supplierId != null &&
        suppliers.every((supplier) => supplier.id != _supplierId)) {
      suppliers.add(
        LookupOption(
          id: _supplierId!,
          label: _existingPayment?.supplierName.isNotEmpty == true
              ? _existingPayment!.supplierName
              : _supplierId!,
        ),
      );
    }
    return DropdownButtonFormField<String>(
      key: const ValueKey('supplier-payment-supplier'),
      initialValue: _supplierId,
      isExpanded: true,
      decoration: _decoration('Supplier'),
      hint: const Text('Select supplier'),
      items: [
        for (final supplier in suppliers)
          DropdownMenuItem(
            value: supplier.id,
            child: Text(supplier.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _onSupplierChanged,
      validator: (value) =>
          _partyType == 'Supplier' && (value == null || value.isEmpty)
              ? 'Select a supplier.'
              : null,
    );
  }

  Widget _customerField() {
    final customers = _controller.customers.toList();
    if (_customerId != null &&
        customers.every((customer) => customer.id != _customerId)) {
      customers.add(
        LookupOption(
          id: _customerId!,
          label: _existingPayment?.customerName.isNotEmpty == true
              ? _existingPayment!.customerName
              : _customerId!,
        ),
      );
    }
    return DropdownButtonFormField<String>(
      key: const ValueKey('supplier-payment-customer'),
      initialValue: _customerId,
      isExpanded: true,
      decoration: _decoration('Customer'),
      hint: const Text('Select customer'),
      items: [
        for (final customer in customers)
          DropdownMenuItem(
            value: customer.id,
            child: Text(customer.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _onCustomerChanged,
      validator: (value) =>
          _partyType == 'Customer' && (value == null || value.isEmpty)
              ? 'Select a customer.'
              : null,
    );
  }

  void _onPartyTypeChanged(String partyType) {
    if (partyType == _partyType ||
        (widget.isEdit && _existingPayment?.approved == true)) {
      return;
    }
    setState(() {
      _partyType = partyType;
      _supplierId = null;
      _customerId = null;
      _invoiceId = null;
      _amount.clear();
      _clearCumulativeLookup();
    });
  }

  Widget _invoiceModeField() {
    final legacyAdvance = widget.isEdit && _invoiceMode == 'Advance';
    return DropdownButtonFormField<String>(
      initialValue: legacyAdvance ? null : _invoiceMode,
      isExpanded: true,
      decoration: _decoration('Invoice Mode'),
      hint: legacyAdvance ? const Text('Advance (existing)') : null,
      items: const [
        DropdownMenuItem(
          value: 'Invoice by Invoice',
          child: Text('Invoice by Invoice'),
        ),
        DropdownMenuItem(value: 'Cumulative', child: Text('Cumulative')),
      ],
      onChanged: (value) {
        if (value == null) return;
        setState(() {
          _invoiceMode = value;
          if (value != 'Invoice by Invoice') _invoiceId = null;
          if (!widget.isEdit) _amount.clear();
          if (value != 'Cumulative') _clearCumulativeLookup();
        });
        final partyId = _selectedPartyId;
        if (value == 'Cumulative' && partyId != null) {
          _loadCumulativeBalance(partyId);
        }
      },
    );
  }

  void _onSupplierChanged(String? supplierId) {
    setState(() {
      _supplierId = supplierId;
      _invoiceId = null;
      if (!widget.isEdit) _amount.clear();
      _clearCumulativeLookup();
    });
    if (_invoiceMode == 'Cumulative' && supplierId != null) {
      _loadCumulativeBalance(supplierId);
    }
  }

  void _onCustomerChanged(String? customerId) {
    setState(() {
      _customerId = customerId;
      _invoiceId = null;
      if (!widget.isEdit) _amount.clear();
      _clearCumulativeLookup();
    });
    if (_invoiceMode == 'Cumulative' && customerId != null) {
      _loadCumulativeBalance(customerId);
    }
  }

  String? get _selectedPartyId =>
      _partyType == 'Customer' ? _customerId : _supplierId;

  void _clearCumulativeLookup() {
    _cumulativeRequest++;
    _cumulativeSummary = null;
    _loadingCumulative = false;
    _cumulativeError = null;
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
          ? _controller.customerCumulative(
              partyId,
              editing: widget.isEdit ? _existingPayment : null,
            )
          : await _controller.fetchSupplierPaymentCumulative(partyId);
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
        if (!widget.isEdit) {
          _amount.text = _formatAmount(summary.outstanding);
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
        _cumulativeError = 'Unable to load the supplier balance: $error';
      });
    }
  }

  Widget _cumulativeBalance() {
    final summary = _cumulativeSummary;
    if (_loadingCumulative) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Loading supplier balance…',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
        ),
      );
    }
    if (_cumulativeError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _inlineError(
          _cumulativeError!,
          onRetry: _selectedPartyId == null
              ? null
              : () => _loadCumulativeBalance(_selectedPartyId!),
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
        style: const TextStyle(fontSize: 12, color: _muted),
      ),
    );
  }

  Widget _invoiceField() {
    if (_partyType == 'Customer') return _customerInvoiceField();
    final editing =
        _existingPayment?.partyType == 'Supplier' ? _existingPayment : null;
    final invoices = _controller.invoicesForSupplier(
      _supplierId ?? '',
      editing: editing,
    );
    final selectedAvailable = _invoiceId != null &&
        invoices.any((invoice) => invoice.id == _invoiceId);
    return DropdownButtonFormField<String>(
      key: ValueKey('supplier-payment-purchase-invoice-$_supplierId'),
      initialValue: selectedAvailable ? _invoiceId : null,
      isExpanded: true,
      decoration: _decoration('Purchase Invoice (optional)'),
      hint: Text(
        _supplierId == null ? 'Select a supplier first' : 'Select invoice',
      ),
      items: [
        for (final invoice in invoices)
          DropdownMenuItem(
            value: invoice.id,
            child: Text(
              '${invoice.invoiceNumber} · Outstanding ₹'
              '${_formatAmount(_controller.outstandingForInvoice(
                invoice,
                editing: editing,
              ))}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (!selectedAvailable && _invoiceId != null)
          DropdownMenuItem(
            value: _invoiceId,
            child: Text(
              _existingPayment?.purchaseInvoiceId == _invoiceId
                  ? _invoiceLabel(_invoiceId!)
                  : _invoiceId!,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _supplierId == null
          ? null
          : (value) => setState(() => _invoiceId = value),
      validator: (_) => null,
    );
  }

  Widget _customerInvoiceField() {
    final editing =
        _existingPayment?.partyType == 'Customer' ? _existingPayment : null;
    final invoices = _controller.invoicesForCustomer(
      _customerId ?? '',
      editing: editing,
    );
    final selectedAvailable = _invoiceId != null &&
        invoices.any((invoice) => invoice.id == _invoiceId);
    return DropdownButtonFormField<String>(
      key: ValueKey('supplier-payment-customer-invoice-$_customerId'),
      initialValue: selectedAvailable ? _invoiceId : null,
      isExpanded: true,
      decoration: _decoration('Customer Invoice'),
      hint: Text(
        _customerId == null ? 'Select a customer first' : 'Select invoice',
      ),
      items: [
        for (final invoice in invoices)
          DropdownMenuItem(
            value: invoice.id,
            child: Text(
              '${invoice.number} · Outstanding ₹'
              '${_formatAmount(_controller.outstandingForCustomerInvoice(
                invoice,
                editing: editing,
              ))}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (!selectedAvailable && _invoiceId != null)
          DropdownMenuItem(
            value: _invoiceId,
            child: Text(
              _customerInvoiceLabel(_invoiceId!),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _customerId == null
          ? null
          : (value) => setState(() => _invoiceId = value),
      validator: (value) =>
          value == null || value.isEmpty ? 'Select a customer invoice.' : null,
    );
  }

  String _invoiceLabel(String id) {
    for (final invoice in _controller.purchaseInvoices) {
      if (invoice.id == id) {
        return invoice.invoiceNumber.isEmpty ? id : invoice.invoiceNumber;
      }
    }
    return id;
  }

  String _customerInvoiceLabel(String id) {
    for (final invoice in _controller.customerInvoices) {
      if (invoice.id == id || invoice.number == id) return invoice.number;
    }
    return id;
  }

  Widget _paymentModeField() => DropdownButtonFormField<String>(
        initialValue: _paymentMode,
        isExpanded: true,
        decoration: _decoration('Payment Mode'),
        items: const [
          DropdownMenuItem(value: 'Cash', child: Text('Cash')),
          DropdownMenuItem(value: 'Bank', child: Text('Bank')),
          DropdownMenuItem(value: 'UPI', child: Text('UPI')),
        ],
        onChanged: (value) {
          if (value != null) setState(() => _paymentMode = value);
        },
      );

  Widget _amountField() {
    final available = _partyType == 'Customer'
        ? _selectedCustomerInvoice == null
            ? null
            : _controller.outstandingForCustomerInvoice(
                _selectedCustomerInvoice!,
                editing: _existingPayment?.partyType == 'Customer'
                    ? _existingPayment
                    : null,
              )
        : _selectedInvoice == null
            ? null
            : _controller.outstandingForInvoice(
                _selectedInvoice!,
                editing: _existingPayment?.partyType == 'Supplier'
                    ? _existingPayment
                    : null,
              );
    return TextFormField(
      key: const ValueKey('supplier-payment-amount'),
      controller: _amount,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
      ],
      decoration: _decoration('Amount').copyWith(
        prefixText: '₹ ',
        helperText: _invoiceMode == 'Invoice by Invoice' && available != null
            ? 'Available balance: ₹${_formatAmount(available)}'
            : _invoiceMode == 'Cumulative' && _cumulativeSummary != null
                ? 'Outstanding balance: '
                    '₹${_formatAmount(_cumulativeSummary!.outstanding)}'
                : null,
      ),
      validator: (value) {
        final amount = double.tryParse(value?.trim() ?? '');
        if (amount == null || !amount.isFinite || amount <= 0) {
          return 'Enter an amount greater than zero.';
        }
        if (available != null && amount > available + 0.01) {
          return 'Amount exceeds the available invoice balance.';
        }
        return null;
      },
    );
  }

  PurchaseInvoice? get _selectedInvoice {
    if (_partyType != 'Supplier') return null;
    for (final invoice in _controller.purchaseInvoices) {
      if (invoice.id == _invoiceId) return invoice;
    }
    return null;
  }

  CustomerPaymentInvoice? get _selectedCustomerInvoice {
    if (_partyType != 'Customer') return null;
    for (final invoice in _controller.customerInvoices) {
      if (invoice.id == _invoiceId) return invoice;
    }
    return null;
  }

  Widget _attachmentSection() {
    final existingAttachments = _existingAttachments;
    final hasData = existingAttachments?.isNotEmpty == true;
    final hasInvalidData = widget.isEdit &&
        _existingPayment?.hasAttachmentFields == true &&
        existingAttachments == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Attachment',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
        if (widget.isEdit &&
            _existingPayment?.canSafelyPreserveAttachments != true) ...[
          const SizedBox(height: 8),
          _inlineError(
            'Existing attachment fields were not returned. Saving is blocked '
            'to prevent accidental file loss.',
          ),
        ] else if (hasInvalidData) ...[
          const SizedBox(height: 6),
          _inlineError('Saved attachment data cannot be previewed.'),
        ] else if (widget.isEdit && hasData) ...[
          const SizedBox(height: 6),
          for (var index = 0; index < existingAttachments!.length; index++)
            Material(
              color: Colors.transparent,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                onTap: () => _previewAttachment(existingAttachments[index]),
                leading: Icon(
                  existingAttachments[index].name.toLowerCase().endsWith('.pdf')
                      ? Icons.picture_as_pdf_outlined
                      : Icons.image_outlined,
                  color: _green,
                ),
                title: Text(
                  existingAttachments[index].name,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Preview ${existingAttachments[index].name}',
                  onPressed: () =>
                      _previewAttachment(existingAttachments[index]),
                  icon: const Icon(Icons.visibility_outlined, color: _green),
                ),
              ),
            ),
        ] else if (widget.isEdit) ...[
          const SizedBox(height: 6),
          const Text(
            'No existing attachments.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
        ],
        if (widget.isEdit) ...[
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _replaceAttachments,
              onChanged: (value) =>
                  setState(() => _replaceAttachments = value ?? false),
              title: const Text(
                'Replace existing attachments with selected files',
                style: TextStyle(fontSize: 13, color: _ink),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ),
        ],
        OutlinedButton.icon(
          onPressed: _pickingAttachments ? null : _pickAttachments,
          icon: _pickingAttachments
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.attach_file),
          label: Text(_pickingAttachments
              ? 'Opening files…'
              : _attachments.isEmpty
                  ? 'Choose PDF or image files'
                  : 'Add files'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _ink,
            side: const BorderSide(color: _line),
            minimumSize: const Size(double.infinity, 46),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'PDF, JPG, JPEG, or PNG · up to 10 MB total',
          style: TextStyle(fontSize: 11, color: _muted),
        ),
        if (widget.isEdit && _attachments.isNotEmpty && !_replaceAttachments)
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              'Selected files will not be uploaded unless replacement is '
              'confirmed.',
              style: TextStyle(fontSize: 11, color: _muted),
            ),
          ),
        for (var index = 0; index < _attachments.length; index++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            onTap: () => _previewAttachment(_attachments[index]),
            leading: Icon(
              _attachments[index].name.toLowerCase().endsWith('.pdf')
                  ? Icons.picture_as_pdf_outlined
                  : Icons.image_outlined,
              color: _green,
            ),
            title: Text(
              _attachments[index].name,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Preview ${_attachments[index].name}',
                  onPressed: () => _previewAttachment(_attachments[index]),
                  icon: const Icon(Icons.visibility_outlined, color: _green),
                ),
                IconButton(
                  tooltip: 'Remove ${_attachments[index].name}',
                  onPressed: () => setState(() {
                    _attachments.removeAt(index);
                    _attachmentError = null;
                  }),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        if (_attachmentError != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              _attachmentError!,
              style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
            ),
          ),
      ],
    );
  }

  List<SupplierPaymentAttachment>? get _existingAttachments {
    final payment = _existingPayment;
    if (payment == null || !payment.hasAttachmentFields) return null;
    if (payment.attachmentNamesJson == null &&
        payment.attachmentFilesJson == null) {
      return [];
    }
    final names = SupplierPaymentAttachment.decodeStringArray(
        payment.attachmentNamesJson);
    final files = SupplierPaymentAttachment.decodeStringArray(
        payment.attachmentFilesJson);
    if (names == null || files == null || names.length != files.length) {
      return null;
    }

    try {
      return [
        for (var index = 0; index < names.length; index++)
          SupplierPaymentAttachment(
            name: names[index],
            bytes: _decodeAttachmentDataUrl(files[index]),
          ),
      ];
    } on FormatException {
      return null;
    }
  }

  Uint8List _decodeAttachmentDataUrl(String value) {
    final comma = value.indexOf(',');
    if (!value.startsWith('data:') || comma < 0) {
      throw const FormatException('Invalid attachment data URL.');
    }
    return Uint8List.fromList(base64Decode(value.substring(comma + 1)));
  }

  Future<void> _pickAttachments() async {
    if (_pickingAttachments) return;
    setState(() {
      _pickingAttachments = true;
      _attachmentError = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        allowMultiple: true,
        withReadStream: true,
      );
      if (!mounted || result == null) return;
      final existingSize =
          _attachments.fold<int>(0, (sum, file) => sum + file.bytes.length);
      final pickedSize =
          result.files.fold<int>(0, (sum, file) => sum + file.size);
      if (existingSize + pickedSize > _maxAttachmentBytes) {
        throw const FormatException(
          'Selected attachments exceed the 10 MB total size limit.',
        );
      }
      final selected = <SupplierPaymentAttachment>[];
      for (final file in result.files) {
        if (SupplierPaymentAttachment.mimeTypeForName(file.name) == null) {
          throw FormatException('Unsupported attachment type: ${file.name}');
        }
        final bytes = file.bytes ?? await _readFile(file);
        if (bytes.isEmpty) {
          throw FormatException('Could not read ${file.name}.');
        }
        selected.add(SupplierPaymentAttachment(name: file.name, bytes: bytes));
      }
      setState(() => _attachments.addAll(selected));
    } catch (error) {
      if (mounted) setState(() => _attachmentError = error.toString());
    } finally {
      if (mounted) setState(() => _pickingAttachments = false);
    }
  }

  Future<void> _previewAttachment(SupplierPaymentAttachment attachment) =>
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          child: SizedBox(
            width: 900,
            height: MediaQuery.sizeOf(context).height * 0.84,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          attachment.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close attachment preview',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: attachment.name.toLowerCase().endsWith('.pdf')
                      ? SfPdfViewer.memory(attachment.bytes)
                      : InteractiveViewer(
                          child: Image.memory(
                            attachment.bytes,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Text('Unable to preview this image.'),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      );

  Future<Uint8List> _readFile(PlatformFile file) async {
    final stream = file.readStream;
    if (stream == null) return file.xFile.readAsBytes();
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

  Widget _buildSaveButton() {
    if (widget.isEdit && _existingPayment?.approved == true) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Obx(
        () {
          final isSaving = _controller.isSaving.value;
          final canSave = !isSaving &&
              (!widget.isEdit ||
                  _existingPayment?.canSafelyPreserveAttachments == true) &&
              (!_replaceAttachments || _attachments.isNotEmpty);
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            color: Colors.white,
            child: widget.isEdit
                ? Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: canSave ? _save : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Save Changes'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isSaving ? null : _confirmApprove,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _green,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('Approve'),
                        ),
                      ),
                    ],
                  )
                : ElevatedButton(
                    onPressed: canSave ? _save : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save Payment'),
                  ),
          );
        },
      ),
    );
  }

  Future<void> _confirmApprove() async {
    final payment = _existingPayment;
    if (payment == null || payment.approved) return;
    final confirmed = await Get.dialog<bool>(
      CustomConfirmationDialog(
        header: 'Approve Supplier Payment',
        body:
            'Are you sure you want to approve ${payment.paymentNumber.isEmpty ? 'this payment' : payment.paymentNumber}?',
        yesText: 'Approve',
        noText: 'Cancel',
        onYes: () => Get.back<bool>(result: true),
        onNo: () => Get.back<bool>(result: false),
      ),
    );
    if (confirmed != true || !mounted) return;
    final approved = await _controller.approveSupplierPayment(payment);
    if (approved && mounted) {
      setState(() => _existingPayment = payment.withApproved(true));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final date = DateFormat('dd/MM/yyyy').parseStrict(_date.text.trim());
    final payment = SupplierPayment(
      id: _existingPayment?.id ?? '',
      paymentNumber: _paymentNumber.text.trim(),
      partyType: _partyType,
      supplierId: _partyType == 'Supplier' ? (_supplierId ?? '') : '',
      supplierName: _supplierName,
      customerId: _partyType == 'Customer' ? (_customerId ?? '') : '',
      customerName: _customerName,
      date: DateFormat('yyyy-MM-dd').format(date),
      invoiceMode: _invoiceMode,
      paymentMode: _paymentMode,
      amount: double.parse(_amount.text.trim()),
      purchaseInvoiceId:
          _partyType == 'Supplier' && _invoiceMode == 'Invoice by Invoice'
              ? (_invoiceId ?? '')
              : '',
      customerInvoiceId:
          _partyType == 'Customer' && _invoiceMode == 'Invoice by Invoice'
              ? (_invoiceId ?? '')
              : '',
      bankAccountId: _existingPayment?.bankAccountId ?? '',
      journalId: _existingPayment?.journalId ?? '',
      remarks: _remarks.text.trim(),
      attachmentNamesJson: _existingPayment?.attachmentNamesJson,
      attachmentFilesJson: _existingPayment?.attachmentFilesJson,
      hasAttachmentFields: _existingPayment?.hasAttachmentFields ?? false,
      approved: _existingPayment?.approved ?? false,
    );
    final saved = widget.isEdit
        ? await _controller.updateSupplierPayment(
            payment,
            existingPayment: _existingPayment!,
            replaceAttachments: _replaceAttachments,
            attachments: _attachments,
          )
        : await _controller.createSupplierPayment(
            payment,
            attachments: _attachments,
          );
    if (saved && mounted) Get.back<bool>(result: true);
  }

  String get _supplierName {
    if (_partyType != 'Supplier') return '';
    for (final supplier in _controller.suppliers) {
      if (supplier.id == _supplierId) return supplier.label;
    }
    return _existingPayment?.supplierName ?? '';
  }

  String get _customerName {
    if (_partyType != 'Customer') return '';
    for (final customer in _controller.customers) {
      if (customer.id == _customerId) return customer.label;
    }
    return _existingPayment?.customerName ?? '';
  }

  Future<void> _pickDate() async {
    final current =
        DateFormat('dd/MM/yyyy').tryParseStrict(_date.text) ?? DateTime.now();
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

  Widget _textField(
    String label,
    TextEditingController controller, {
    bool isRequired = true,
    bool readOnly = false,
    int maxLines = 1,
    VoidCallback? onTap,
    Widget? suffixIcon,
  }) =>
      TextFormField(
        controller: controller,
        readOnly: readOnly,
        maxLines: maxLines,
        onTap: onTap,
        decoration: _decoration(label).copyWith(suffixIcon: suffixIcon),
        validator: isRequired
            ? (value) => value == null || value.trim().isEmpty
                ? '$label is required.'
                : null
            : null,
      );

  Widget _twoFields(Widget first, Widget second) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return Column(
        children: [first, const SizedBox(height: 14), second],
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

  Widget _inlineError(String message, {VoidCallback? onRetry}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1F0),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFF1C7C4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFB3261E), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 12, color: _muted),
              ),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFFAFBFA),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _line),
        ),
      );

  static String _formatAmount(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
}

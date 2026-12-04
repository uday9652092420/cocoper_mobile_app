import 'dart:convert';
import 'dart:typed_data';

class SupplierPaymentCumulative {
  final double totalInvoices;
  final double paid;
  final double outstanding;

  const SupplierPaymentCumulative({
    required this.totalInvoices,
    required this.paid,
    required this.outstanding,
  });

  factory SupplierPaymentCumulative.fromJson(Map<String, dynamic> json) {
    return SupplierPaymentCumulative(
      totalInvoices: _amount(json['totalInvoices'], 'totalInvoices'),
      paid: _amount(json['paid'], 'paid'),
      outstanding: _amount(json['outstanding'], 'outstanding'),
    );
  }

  static double _amount(dynamic value, String field) {
    final amount = value is num ? value.toDouble() : double.tryParse('$value');
    if (amount == null || !amount.isFinite || amount < 0) {
      throw FormatException(
          'The cumulative supplier payment $field is invalid.');
    }
    return amount;
  }
}

class SupplierPayment {
  final String id;
  final String paymentNumber;
  final String partyType;
  final String supplierId;
  final String supplierName;
  final String customerId;
  final String customerName;
  final String date;
  final String invoiceMode;
  final String paymentMode;
  final double amount;
  final String purchaseInvoiceId;
  final String customerInvoiceId;
  final String bankAccountId;
  final String journalId;
  final String remarks;
  final String? attachmentNamesJson;
  final String? attachmentFilesJson;
  final bool hasAttachmentFields;
  final bool approved;
  final String organizationId;

  const SupplierPayment({
    this.id = '',
    this.paymentNumber = '',
    this.partyType = 'Supplier',
    this.supplierId = '',
    this.supplierName = '',
    this.customerId = '',
    this.customerName = '',
    this.date = '',
    this.invoiceMode = '',
    this.paymentMode = '',
    this.amount = 0,
    this.purchaseInvoiceId = '',
    this.customerInvoiceId = '',
    this.bankAccountId = '',
    this.journalId = '',
    this.remarks = '',
    this.attachmentNamesJson,
    this.attachmentFilesJson,
    this.hasAttachmentFields = false,
    this.approved = false,
    this.organizationId = '',
  });

  bool get canSafelyPreserveAttachments {
    if (!hasAttachmentFields) return false;
    final names = attachmentNamesJson;
    final files = attachmentFilesJson;
    if (names == null && files == null) return true;
    if (names == null || files == null) return false;
    if (names.isEmpty && files.isEmpty) return true;
    final parsedNames = SupplierPaymentAttachment.decodeStringArray(names);
    final parsedFiles = SupplierPaymentAttachment.decodeStringArray(files);
    return parsedNames != null &&
        parsedFiles != null &&
        parsedNames.length == parsedFiles.length;
  }

  SupplierPayment withApproved(bool value) => SupplierPayment(
        id: id,
        paymentNumber: paymentNumber,
        partyType: partyType,
        supplierId: supplierId,
        supplierName: supplierName,
        customerId: customerId,
        customerName: customerName,
        date: date,
        invoiceMode: invoiceMode,
        paymentMode: paymentMode,
        amount: amount,
        purchaseInvoiceId: purchaseInvoiceId,
        customerInvoiceId: customerInvoiceId,
        bankAccountId: bankAccountId,
        journalId: journalId,
        remarks: remarks,
        attachmentNamesJson: attachmentNamesJson,
        attachmentFilesJson: attachmentFilesJson,
        hasAttachmentFields: hasAttachmentFields,
        approved: value,
        organizationId: organizationId,
      );

  factory SupplierPayment.fromJson(Map<String, dynamic> json) {
    final customerId = _text(json['customerId'] ?? json['customer_id']);
    final supplierId = _text(json['supplierId'] ?? json['supplier_id']);
    return SupplierPayment(
      id: _text(json['id']),
      paymentNumber: _text(json['paymentNumber']),
      partyType: _text(json['partyType'] ?? json['party_type']).isNotEmpty
          ? _text(json['partyType'] ?? json['party_type'])
          : customerId.isNotEmpty
              ? 'Customer'
              : 'Supplier',
      supplierId: supplierId,
      supplierName: _text(json['supplierName']),
      customerId: customerId,
      customerName: _text(json['customerName'] ?? json['customer_name']),
      date: _date(json['date']),
      invoiceMode: _text(json['invoiceMode']),
      paymentMode: _text(json['paymentMode']),
      amount: _number(json['amount']),
      purchaseInvoiceId: _text(json['purchaseInvoiceId']),
      customerInvoiceId: _text(json['customerInvoiceId']),
      bankAccountId: _text(json['bankAccountId']),
      journalId: _text(json['journalId']),
      remarks: _text(json['remarks']),
      attachmentNamesJson: json['attachmentNames']?.toString(),
      attachmentFilesJson: json['attachmentFiles']?.toString(),
      hasAttachmentFields: json.containsKey('attachmentNames') &&
          json.containsKey('attachmentFiles'),
      approved: _bool(json['approved']),
      organizationId: _text(json['organizationId']),
    );
  }

  Map<String, dynamic> toRequestJson({
    required String organizationId,
    String? attachmentNamesJson,
    String? attachmentFilesJson,
  }) =>
      <String, dynamic>{
        'paymentNumber': paymentNumber,
        'partyType': partyType,
        'supplierId': partyType == 'Supplier' ? _nullable(supplierId) : null,
        'supplierName':
            partyType == 'Supplier' ? _nullable(supplierName) : null,
        'customerId': partyType == 'Customer' ? _nullable(customerId) : null,
        'customerName':
            partyType == 'Customer' ? _nullable(customerName) : null,
        'date': date,
        'invoiceMode': invoiceMode,
        'paymentMode': paymentMode,
        'amount': amount,
        'purchaseInvoiceId': partyType == 'Supplier' &&
                invoiceMode == 'Invoice by Invoice' &&
                purchaseInvoiceId.isNotEmpty
            ? purchaseInvoiceId
            : null,
        'customerInvoiceId': partyType == 'Customer' &&
                invoiceMode == 'Invoice by Invoice' &&
                customerInvoiceId.isNotEmpty
            ? customerInvoiceId
            : null,
        'bankAccountId': _nullable(bankAccountId),
        'journalId': _nullable(journalId),
        'remarks': remarks,
        'attachmentNames': attachmentNamesJson ?? this.attachmentNamesJson,
        'attachmentFiles': attachmentFilesJson ?? this.attachmentFilesJson,
        'organizationId': organizationId,
      };

  static String? _nullable(String value) => value.isEmpty ? null : value;

  static String _text(dynamic value) => value?.toString().trim() ?? '';

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _bool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    return value?.toString().trim().toLowerCase() == 'true';
  }

  static DateTime? parseBusinessDate(Object? value) {
    final text = _text(value);
    if (text.isEmpty) return null;
    final parsed = DateTime.tryParse(text);
    if (parsed != null) {
      return parsed.isUtc ? parsed.add(_backendDateOffset) : parsed;
    }
    final parts = text.split('/');
    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null) {
        final candidate = DateTime(year, month, day);
        if (candidate.year == year &&
            candidate.month == month &&
            candidate.day == day) {
          return candidate;
        }
      }
    }
    return null;
  }

  static String _date(dynamic value) {
    final text = _text(value);
    final businessDate = parseBusinessDate(value);
    if (businessDate == null) return text;
    return '${businessDate.year.toString().padLeft(4, '0')}-'
        '${businessDate.month.toString().padLeft(2, '0')}-'
        '${businessDate.day.toString().padLeft(2, '0')}';
  }

  static const Duration _backendDateOffset = Duration(hours: 2);
}

class CustomerPaymentInvoice {
  final String id;
  final String number;
  final String customerId;
  final String customerName;
  final String date;
  final double total;
  final bool approved;

  const CustomerPaymentInvoice({
    required this.id,
    required this.number,
    required this.customerId,
    required this.customerName,
    required this.date,
    required this.total,
    required this.approved,
  });

  factory CustomerPaymentInvoice.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] is Map
        ? Map<String, dynamic>.from(json['customer'] as Map)
        : const <String, dynamic>{};
    final id = _text(json['id'] ?? json['_id']);
    return CustomerPaymentInvoice(
      id: id,
      number: _text(
        json['invoice_no'] ?? json['directSaleNo'] ?? json['invoiceNo'] ?? id,
      ),
      customerId: _text(
        json['customerId'] ?? json['customer_id'] ?? customer['id'],
      ),
      customerName: _text(
        json['customerName'] ?? json['customer_name'] ?? customer['name'],
      ),
      date: _text(json['invoiceDate'] ?? json['invoice_date'] ?? json['date']),
      total: _number(
        json['invoiceTotal'] ??
            json['invoice_total'] ??
            json['total_amount'] ??
            json['total'],
      ),
      approved: json['approved'] == true,
    );
  }

  static String _text(dynamic value) => value?.toString().trim() ?? '';

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}

class SupplierPaymentAttachment {
  final String name;
  final Uint8List bytes;

  const SupplierPaymentAttachment({
    required this.name,
    required this.bytes,
  });

  String get dataUrl {
    final mimeType = mimeTypeForName(name);
    if (mimeType == null) {
      throw FormatException('Unsupported attachment type: $name');
    }
    return 'data:$mimeType;base64,${base64Encode(bytes)}';
  }

  static String? mimeTypeForName(String name) {
    switch (name.split('.').last.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      default:
        return null;
    }
  }

  static List<String>? decodeStringArray(String? value) {
    if (value == null || value.isEmpty) return null;
    try {
      final decoded = jsonDecode(value);
      if (decoded is! List || decoded.any((item) => item is! String)) {
        return null;
      }
      return decoded.cast<String>();
    } on FormatException {
      return null;
    }
  }
}

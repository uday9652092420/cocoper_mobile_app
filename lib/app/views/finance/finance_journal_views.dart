import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../custome_widgets/custome_confirmation_dialog.dart';
import '../../helpers/flutter_toast.dart';
import '../../models/finance_journal.dart';
import '../../routes/app_routes.dart';
import '../../services/finance_journal_service.dart';
import '../../services/mobile_app_permissions.dart';
import '../../theme/app_theme.dart';

const _ink = AppColors.textDefaultLight;
const _muted = AppColors.textLightGrayLight;
const _formMuted = Color(0xFF4F5B55);
const _green = AppColors.primaryLight;
const _kLine = AppColors.borderLightGrayLight;
final _journalAmountPattern = RegExp(r'^\d{1,16}(?:\.\d{0,2})?$');

String _displayDate(String value) {
  final date = DateTime.tryParse(value);
  return date == null ? value : DateFormat('dd/MM/yyyy').format(date);
}

String _formatAmount(double value) => NumberFormat.currency(
      locale: Get.locale?.toString() ?? 'en_IN',
      name: 'INR',
      symbol: '₹',
      decimalDigits: 2,
    ).format(value);

String _formatCurrencyUnits(BigInt units) => NumberFormat.currency(
      locale: Get.locale?.toString() ?? 'en_IN',
      name: 'INR',
      symbol: '₹',
      decimalDigits: 2,
    ).format(double.parse(_formatAmountUnits(units)));

BigInt? _parseJournalAmountUnits(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return BigInt.zero;
  if (!_journalAmountPattern.hasMatch(value)) return null;
  return parseFinanceAmountUnits(
    value.endsWith('.') ? value.substring(0, value.length - 1) : value,
  );
}

String _journalAmountText(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '0';
  return value.endsWith('.') ? value.substring(0, value.length - 1) : value;
}

String _sourceTypeLabel(String sourceType) {
  final words = sourceType
      .trim()
      .replaceAll(RegExp(r'[-_]'), ' ')
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty);
  final label = words
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');
  return label.isEmpty ? 'Journal Entry' : label;
}

double _journalAmount(FinanceJournal journal) {
  if (journal.amount != 0) return journal.amount;
  return journal.debit != 0 ? journal.debit : journal.credit;
}

String _formatAmountUnits(BigInt units) {
  final whole = units ~/ BigInt.from(10000);
  final fraction = ((units % BigInt.from(10000)) ~/ BigInt.from(100))
      .toString()
      .padLeft(2, '0');
  return '$whole.$fraction';
}

String _csvCell(String value) {
  final safeValue =
      RegExp(r'^[\t\r\n ]*[=+\-@]').hasMatch(value) ? "'$value" : value;
  return '"${safeValue.replaceAll('"', '""')}"';
}

class FinanceJournalListView extends StatefulWidget {
  const FinanceJournalListView({
    super.key,
    required this.sourceType,
    this.includeAllSources = false,
    this.service,
  });

  final String sourceType;
  final bool includeAllSources;
  final FinanceJournalService? service;

  @override
  State<FinanceJournalListView> createState() => _FinanceJournalListViewState();
}

class _FinanceJournalListViewState extends State<FinanceJournalListView> {
  static const _pageSize = 15;
  late final FinanceJournalService _service;
  final _search = TextEditingController();
  List<FinanceJournal> _journals = const [];
  List<FinanceBranch> _assignedBranches = const [];
  bool _loading = true;
  String _error = '';
  String _branchLoadError = '';
  String _query = '';
  String _statusFilter = 'All';
  String _branchFilter = '';
  DateTimeRange? _dateRange;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? FinanceJournalService();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final journals = await _service.fetchJournals(
        sourceType: widget.includeAllSources ? null : widget.sourceType,
      );
      var assignedBranches = const <FinanceBranch>[];
      var branchLoadError = '';
      try {
        assignedBranches = (await _service.fetchBranches()).branches;
      } on FinanceJournalApiException catch (error) {
        branchLoadError = error.message;
      } on FormatException catch (error) {
        branchLoadError = error.message;
      } catch (_) {
        branchLoadError =
            'Unable to load branch names. Branch filtering is unavailable.';
      }
      if (!mounted) return;
      setState(() {
        _journals = journals;
        _assignedBranches = assignedBranches;
        _branchLoadError = branchLoadError;
        _currentPage = 1;
        if (!_branches.any((branch) => branch.key == _branchFilter)) {
          _branchFilter = '';
        }
      });
    } on FinanceJournalApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Unable to load finance entries. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _canCreate =>
      MobileAppPermissions.current?.isFinanceElevated == true ||
      MobileAppPermissions.current?.hasFinancePermission('create') == true;

  String get _title =>
      widget.sourceType == 'petty-cash' ? 'Petty Cash' : 'Journal Entries';

  List<FinanceJournal> get _filteredJournals {
    final query = _query.trim().toLowerCase();
    return _journals.where((journal) {
      if (_statusFilter != 'All' && journal.status != _statusFilter) {
        return false;
      }
      if (_branchFilter.isNotEmpty && journal.branchId != _branchFilter) {
        return false;
      }
      if (_dateRange != null) {
        final date = DateTime.tryParse(journal.date);
        if (date == null ||
            date.isBefore(DateTime(
              _dateRange!.start.year,
              _dateRange!.start.month,
              _dateRange!.start.day,
            )) ||
            date.isAfter(DateTime(
              _dateRange!.end.year,
              _dateRange!.end.month,
              _dateRange!.end.day,
              23,
              59,
              59,
              999,
            ))) {
          return false;
        }
      }
      if (query.isEmpty) return true;
      final searchable = <String>[
        journal.voucherNumber,
        journal.reference,
        journal.description,
        journal.status,
        _branchNameFor(journal),
        _displayDate(journal.date),
        ...journal.lines.expand((line) => [
              line.accountCode,
              line.accountName,
              line.narration,
            ]),
      ];
      return searchable.any((value) => value.toLowerCase().contains(query));
    }).toList(growable: false);
  }

  List<FinanceJournal> get _visibleJournals {
    final entries = _filteredJournals;
    final start = (_currentPage - 1) * _pageSize;
    if (start >= entries.length) return const [];
    return entries.skip(start).take(_pageSize).toList(growable: false);
  }

  int get _pageCount => (_filteredJournals.length / _pageSize).ceil();

  List<MapEntry<String, String>> get _branches {
    final branches = <String, String>{};
    for (final branch in _assignedBranches) {
      if (branch.id.isNotEmpty && branch.name.isNotEmpty) {
        branches[branch.id] = branch.name;
      }
    }
    for (final journal in _journals) {
      if (journal.branchId.isNotEmpty && journal.branchName.isNotEmpty) {
        branches.putIfAbsent(journal.branchId, () => journal.branchName);
      }
    }
    return branches.entries.toList()
      ..sort((left, right) => left.value.compareTo(right.value));
  }

  String _branchNameFor(FinanceJournal journal) {
    for (final branch in _assignedBranches) {
      if (branch.id == journal.branchId) return branch.name;
    }
    return journal.branchName;
  }

  List<String> get _statuses => [
        'All',
        ..._journals
            .map((journal) => journal.status)
            .where((status) => status.isNotEmpty)
            .toSet()
            .toList()
          ..sort(),
      ];

  Future<void> _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      initialDateRange: _dateRange,
    );
    if (!mounted || range == null) return;
    setState(() {
      _dateRange = range;
      _currentPage = 1;
    });
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _statusFilter = 'All';
      _branchFilter = '';
      _dateRange = null;
      _currentPage = 1;
    });
  }

  Future<void> _shareCsv() async {
    final journals = _filteredJournals;
    if (journals.isEmpty) {
      await errorToast('There are no finance entries to share.');
      return;
    }
    final rows = <List<String>>[
      [
        'Date',
        'Voucher',
        'Branch',
        'Reference',
        'Description',
        'Status',
        'Debit',
        'Credit',
        'Amount',
      ],
      for (final journal in journals)
        [
          _displayDate(journal.date),
          journal.voucherNumber,
          _branchNameFor(journal),
          journal.reference,
          journal.description,
          journal.status,
          journal.debit.toStringAsFixed(4),
          journal.credit.toStringAsFixed(4),
          _journalAmount(journal).toStringAsFixed(4),
        ],
    ];
    final csv =
        '\uFEFF${rows.map((row) => row.map(_csvCell).join(',')).join('\n')}';
    try {
      await SharePlus.instance.share(
        ShareParams(text: csv, subject: '$_title CSV'),
      );
    } on Exception {
      await errorToast('Unable to share finance entries.');
    }
  }

  Future<void> _createEntry() async {
    if (!_canCreate) {
      await errorToast(
        'Your account does not have permission to create finance entries.',
      );
      return;
    }
    final changed = await Get.toNamed<dynamic>(
      Routes.financeJournalForm,
      arguments: {'sourceType': widget.sourceType},
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppGradients.pageBackground,
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Get.back<void>(),
                      icon: const Icon(Icons.arrow_back_ios_new, color: _ink),
                    ),
                    Expanded(
                      child: Text(
                        _title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Share filtered entries as CSV',
                      onPressed: _shareCsv,
                      icon: const Icon(Icons.ios_share, color: _green),
                    ),
                    IconButton(
                      tooltip: widget.sourceType == 'petty-cash'
                          ? 'New Petty Cash'
                          : 'New Journal Entry',
                      onPressed: _createEntry,
                      icon: const Icon(Icons.add_circle_outline, color: _green),
                    ),
                  ],
                ),
              ),
              _filters(),
              Expanded(
                child: RefreshIndicator(
                  color: _green,
                  onRefresh: _load,
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(color: _green),
                        )
                      : _error.isNotEmpty
                          ? _errorState()
                          : _filteredJournals.isEmpty
                              ? _emptyState(
                                  hasFilters: _journals.isNotEmpty,
                                )
                              : ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                  itemCount: _visibleJournals.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (_, index) =>
                                      _journalCard(_visibleJournals[index]),
                                ),
                ),
              ),
              if (!_loading && _error.isEmpty && _filteredJournals.isNotEmpty)
                _pagination(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(
          children: [
            TextField(
              controller: _search,
              onChanged: (value) => setState(() {
                _query = value;
                _currentPage = 1;
              }),
              decoration: InputDecoration(
                hintText: 'Search voucher, branch, or description',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(() {
                          _search.clear();
                          _query = '';
                          _currentPage = 1;
                        }),
                        icon: const Icon(Icons.close),
                      ),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kLine),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kLine),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_branchLoadError.isNotEmpty && _branches.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Branch names are unavailable: $_branchLoadError',
                    style: const TextStyle(
                      color: AppColors.errorLight,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _statusFilter,
                    isExpanded: true,
                    decoration: _filterDecoration(Icons.filter_alt_outlined),
                    items: _statuses
                        .map((status) => DropdownMenuItem<String>(
                              value: status,
                              child: Text(
                                status == 'All' ? 'All statuses' : status,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (value) => setState(() {
                      _statusFilter = value ?? 'All';
                      _currentPage = 1;
                    }),
                  ),
                ),
                if (_branches.isNotEmpty) const SizedBox(width: 8),
                if (_branches.isNotEmpty)
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _branches.any(
                        (branch) => branch.key == _branchFilter,
                      )
                          ? _branchFilter
                          : '',
                      isExpanded: true,
                      decoration:
                          _filterDecoration(Icons.account_tree_outlined),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text(
                            'All branches',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ..._branches.map((branch) => DropdownMenuItem(
                              value: branch.key,
                              child: Text(
                                branch.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                      ],
                      onChanged: (value) => setState(() {
                        _branchFilter = value ?? '';
                        _currentPage = 1;
                      }),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      foregroundColor: _ink,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: _kLine),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _pickDateRange,
                    icon: const Icon(Icons.date_range, size: 18),
                    label: Text(
                      _dateRange == null
                          ? 'All dates'
                          : '${_displayDate(DateFormat('yyyy-MM-dd').format(_dateRange!.start))} – '
                              '${_displayDate(DateFormat('yyyy-MM-dd').format(_dateRange!.end))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (_hasActiveFilters)
                  IconButton(
                    tooltip: 'Clear filters',
                    onPressed: _clearFilters,
                    icon: const Icon(Icons.filter_alt_off_outlined),
                  ),
              ],
            ),
          ],
        ),
      );

  InputDecoration _filterDecoration(IconData icon) => InputDecoration(
        prefixIcon: Icon(icon, size: 18),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _green),
        ),
      );

  bool get _hasActiveFilters =>
      _query.isNotEmpty ||
      _statusFilter != 'All' ||
      _branchFilter.isNotEmpty ||
      _dateRange != null;

  Widget _pagination() {
    final pageCount = _pageCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous page',
            onPressed: _currentPage <= 1
                ? null
                : () => setState(() => _currentPage -= 1),
            icon: const Icon(Icons.chevron_left),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
          ),
          Expanded(
            child: Text(
              'Page $_currentPage of $pageCount · ${_filteredJournals.length} entries',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: _currentPage >= pageCount
                ? null
                : () => setState(() => _currentPage += 1),
            icon: const Icon(Icons.chevron_right),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  Widget _emptyState({required bool hasFilters}) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: <Widget>[
          const SizedBox(height: 100),
          const Icon(Icons.receipt_long_outlined, size: 44, color: _muted),
          const SizedBox(height: 12),
          Text(
            hasFilters
                ? 'No entries match these filters.'
                : 'No finance entries found.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          if (hasFilters)
            TextButton(
              onPressed: _clearFilters,
              child: const Text('Clear filters'),
            ),
        ],
      );

  Widget _errorState() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 80),
          const Icon(Icons.error_outline, size: 44, color: _muted),
          const SizedBox(height: 12),
          Text(_error, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ],
      );

  Widget _journalCard(FinanceJournal journal) => Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          onTap: () async {
            final changed = await Get.toNamed<dynamic>(
              Routes.financeJournalDetail,
              arguments: {
                'sourceType': journal.sourceType.isEmpty
                    ? widget.sourceType
                    : journal.sourceType,
                'journalId': journal.id,
              },
            );
            if (changed == true) await _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        journal.voucherNumber.isEmpty
                            ? 'Finance entry'
                            : journal.voucherNumber,
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _status(journal.status),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _displayDate(journal.date),
                  style: const TextStyle(color: _muted),
                ),
                Text(
                  _sourceTypeLabel(
                    journal.sourceType.isEmpty
                        ? widget.sourceType
                        : journal.sourceType,
                  ),
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                if (journal.reference.isNotEmpty)
                  Text(
                    'Reference: ${journal.reference}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted),
                  ),
                if (journal.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(journal.description,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 8),
                Text(
                  '₹${_formatAmount(_journalAmount(journal))}',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _status(String status) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: switch (status) {
            'Posted' => const Color(0xFFE7F3E4),
            'Reversed' => const Color(0xFFEAF0F8),
            _ => const Color(0xFFFBEBDD),
          },
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Text(
          status.isEmpty ? 'Draft' : status,
          style: TextStyle(
            color: switch (status) {
              'Posted' => AppColors.successLight,
              'Reversed' => AppColors.textLightGrayLight,
              _ => AppColors.warningLight,
            },
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class FinanceJournalFormView extends StatefulWidget {
  const FinanceJournalFormView({
    super.key,
    required this.sourceType,
    this.journalId,
    this.service,
  });

  final String sourceType;
  final String? journalId;
  final FinanceJournalService? service;

  @override
  State<FinanceJournalFormView> createState() => _FinanceJournalFormViewState();
}

class _FinanceJournalFormViewState extends State<FinanceJournalFormView> {
  late final FinanceJournalService _service;
  final _formKey = GlobalKey<FormState>();
  final _date = TextEditingController();
  final _reference = TextEditingController();
  final _description = TextEditingController();
  final _voucher = TextEditingController();
  final List<_JournalLineEditor> _lines = [];
  List<FinanceAccount> _accounts = const [];
  List<FinanceBranch> _branches = const [];
  String _organizationName = '';
  String _branchId = '';
  late String _journalType;
  bool _loading = true;
  String _error = '';
  bool _saving = false;

  bool get _isEdit => widget.journalId != null && widget.journalId!.isNotEmpty;
  bool get _isPettyCash => widget.sourceType == 'petty-cash';
  String get _entryLabel => _isPettyCash ? 'Petty cash entry' : 'Journal entry';

  List<FinanceAccount> get _lineAccounts => _accounts
      .where(
        (account) =>
            account.isActive &&
            account.subType.trim().toLowerCase() == 'account',
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? FinanceJournalService();
    _journalType = widget.sourceType;
    unawaited(_initialize());
  }

  @override
  void dispose() {
    _date.dispose();
    _reference.dispose();
    _description.dispose();
    _voucher.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      final results = await Future.wait<dynamic>([
        _service.fetchAccounts(),
        _service.fetchBranches(),
        if (_isEdit) _service.fetchJournal(widget.journalId!)
      ]);
      var index = 0;
      _accounts = results[index++] as List<FinanceAccount>;
      final branchResult = results[index++] as ({
        List<FinanceBranch> branches,
        String defaultBranchId,
        String organizationName,
      });
      _branches = branchResult.branches;
      _branchId = branchResult.defaultBranchId;
      _organizationName = branchResult.organizationName;
      _date.text = DateFormat('dd/MM/yyyy').format(DateTime.now());

      if (_isEdit) {
        final journal = results[index] as FinanceJournal;
        if (journal.status != 'Draft') {
          throw const FinanceJournalApiException(
            'Only draft journal entries can be edited.',
          );
        }
        if (journal.sourceType.isNotEmpty &&
            journal.sourceType != widget.sourceType) {
          throw const FinanceJournalApiException(
            'This entry does not match the selected finance module.',
          );
        }
        _journalType =
            journal.sourceType.isEmpty ? widget.sourceType : journal.sourceType;
        _voucher.text = journal.voucherNumber;
        _reference.text = journal.reference;
        _description.text = journal.description;
        final date = DateTime.tryParse(journal.date);
        _date.text =
            date == null ? journal.date : DateFormat('dd/MM/yyyy').format(date);
        if (journal.branchId.isNotEmpty) _branchId = journal.branchId;
        for (final line in journal.lines) {
          _lines.add(_JournalLineEditor(
            accounts: _lineAccounts,
            initialAccountId: line.accountId,
            debit: line.debit,
            credit: line.credit,
            costCenter: line.costCenter,
            narration: line.narration,
            taxCategoryId: line.taxCategoryId,
            taxableAmount: line.taxableAmount,
            taxAmount: line.taxAmount,
          ));
        }
      }
      if (_lines.isEmpty) {
        _lines.add(
          _JournalLineEditor(
            accounts: _lineAccounts,
          ),
        );
      }
      if (_branchId.isEmpty && _branches.isNotEmpty) {
        _branchId = _branches.first.id;
      }
    } on FinanceJournalApiException catch (error) {
      _error = error.message;
    } on FormatException catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'Unable to load journal form.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_branchId.isEmpty) {
      await errorToast('Select a branch.');
      return;
    }
    BigInt totalDebit = BigInt.zero;
    BigInt totalCredit = BigInt.zero;
    final lines = <Map<String, dynamic>>[];
    for (final line in _lines) {
      final accountId = line.accountId;
      final debit = _journalAmountText(line.debit.text);
      final credit = _journalAmountText(line.credit.text);
      final debitUnits = _parseJournalAmountUnits(debit);
      final creditUnits = _parseJournalAmountUnits(credit);
      if (debitUnits == null || creditUnits == null) {
        await errorToast('Enter valid amounts with up to 2 decimal places.');
        return;
      }
      if (_isPettyCash &&
          debitUnits == BigInt.zero &&
          creditUnits == BigInt.zero) {
        continue;
      }
      if (accountId == null || accountId.isEmpty) {
        await errorToast('Select an account for every line with an amount.');
        return;
      }
      final taxableAmount = line.taxableAmount.text.trim();
      final taxAmount = line.taxAmount.text.trim();
      final taxableUnits = parseFinanceAmountUnits(taxableAmount);
      final taxUnits = parseFinanceAmountUnits(taxAmount);
      if (taxableUnits == null || taxUnits == null) {
        await errorToast(
          'Enter valid tax amounts with up to 4 decimal places.',
        );
        return;
      }
      if (debitUnits == BigInt.zero && creditUnits == BigInt.zero) {
        await errorToast('Every line needs a debit or credit amount.');
        return;
      }
      if (!_isPettyCash &&
          debitUnits > BigInt.zero &&
          creditUnits > BigInt.zero) {
        await errorToast('A line cannot contain both debit and credit.');
        return;
      }
      totalDebit += debitUnits;
      totalCredit += creditUnits;
      final journalLine = <String, dynamic>{
        'accountId': accountId,
        'branchId': _branchId,
        if (line.costCenter.text.trim().isNotEmpty)
          'costCenter': line.costCenter.text.trim(),
        'narration': line.narration.text.trim(),
        if (line.taxCategoryId.isNotEmpty) 'taxCategoryId': line.taxCategoryId,
        if (taxableAmount.isNotEmpty && taxableUnits != BigInt.zero)
          'taxableAmount': taxableAmount,
        if (taxAmount.isNotEmpty && taxUnits != BigInt.zero)
          'taxAmount': taxAmount,
      };
      if (_isPettyCash &&
          debitUnits > BigInt.zero &&
          creditUnits > BigInt.zero) {
        lines
          ..add({
            ...journalLine,
            'debit': debit,
            'credit': '0',
          })
          ..add({
            ...journalLine,
            'debit': '0',
            'credit': credit,
          });
      } else {
        lines.add({
          ...journalLine,
          'debit': debit,
          'credit': credit,
        });
      }
    }
    if (lines.isEmpty) {
      await errorToast('Add at least one line with a debit or credit amount.');
      return;
    }
    if (lines.length < 2) {
      await errorToast('A journal entry needs at least two lines.');
      return;
    }
    if (totalDebit == BigInt.zero || totalDebit != totalCredit) {
      await errorToast('Total debit must equal total credit.');
      return;
    }
    final date = DateFormat('yyyy-MM-dd').format(
      DateFormat('dd/MM/yyyy').parse(_date.text),
    );
    final payload = <String, dynamic>{
      'date': date,
      'journalType': _journalType,
      'branchId': _branchId,
      'reference': _reference.text.trim(),
      'description': _description.text.trim(),
      'lines': lines,
    };
    setState(() => _saving = true);
    try {
      var successMessage = '$_entryLabel saved.';
      if (_isEdit) {
        await _service.updateJournal(widget.journalId!, payload);
      } else {
        final created = await _service.createJournal(
          payload,
          journalType: _journalType,
        );
        successMessage = '$_entryLabel saved as ${created.voucherNumber}.';
      }
      if (_isEdit) successMessage = '$_entryLabel updated.';
      await successToast(successMessage);
      if (mounted) Get.back(result: true);
    } on FinanceJournalApiException catch (error) {
      await errorToast(error.message);
    } catch (_) {
      await errorToast('Unable to save journal entry.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(bodyColor: _ink, displayColor: _ink),
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          labelStyle: const TextStyle(color: _ink),
          floatingLabelStyle: const TextStyle(color: _ink),
          hintStyle: const TextStyle(color: _ink),
          helperStyle: const TextStyle(color: _ink),
        ),
      ),
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        appBar: AppBar(
          title: Text(
            _isPettyCash
                ? (_isEdit ? 'Edit Petty Cash' : 'New Petty Cash')
                : (_isEdit ? 'Edit Journal Entry' : 'New Journal Entry'),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back<void>(),
              child: const Text('Close'),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _green))
            : _error.isNotEmpty
                ? _loadError()
                : Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 820),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _fieldCard(),
                                    const SizedBox(height: 12),
                                    ..._lineCards(),
                                    const SizedBox(height: 8),
                                    _totalsCard(),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: () => setState(
                                        () => _lines.add(
                                          _JournalLineEditor(
                                            accounts: _lineAccounts,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Add line'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        _bottomSave(),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _loadError() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40, color: _muted),
              const SizedBox(height: 12),
              Text(_error, textAlign: TextAlign.center),
              TextButton(
                onPressed: _initialize,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );

  Widget _fieldCard() => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final branchField = FormField<String>(
                    initialValue: _branchId.isEmpty ? null : _branchId,
                    validator: (value) =>
                        value == null || value.isEmpty ? 'Required' : null,
                    builder: (field) {
                      FinanceBranch? selectedBranch;
                      for (final branch in _branches) {
                        if (branch.id == field.value) {
                          selectedBranch = branch;
                          break;
                        }
                      }
                      return InkWell(
                        onTap: _branches.isEmpty
                            ? null
                            : () async {
                                final branchId =
                                    await showModalBottomSheet<String>(
                                  context: context,
                                  isScrollControlled: true,
                                  builder: (context) => _FinanceBranchPicker(
                                    branches: _branches,
                                  ),
                                );
                                if (branchId != null && mounted) {
                                  setState(() => _branchId = branchId);
                                  field.didChange(branchId);
                                }
                              },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Branch',
                            errorText: field.errorText,
                            suffixIcon: const Icon(Icons.arrow_drop_down),
                          ),
                          child: Text(
                            selectedBranch?.name ?? 'Select branch',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      );
                    },
                  );
                  final dateField = TextFormField(
                    controller: _date,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: _isPettyCash ? 'Date' : 'Entry date',
                    ),
                    onTap: _pickDate,
                  );
                  if (constraints.maxWidth < 480) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        branchField,
                        const SizedBox(height: 12),
                        dateField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: branchField),
                      const SizedBox(width: 12),
                      Expanded(child: dateField),
                    ],
                  );
                },
              ),
              if (_isPettyCash) ...[
                if (_organizationName.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration:
                        const InputDecoration(labelText: 'Business unit'),
                    child: Text(_organizationName),
                  ),
                ],
                const SizedBox(height: 12),
                const InputDecorator(
                  decoration: InputDecoration(labelText: 'Status'),
                  child: Text('Draft'),
                ),
              ],
              const SizedBox(height: 12),
              if (!_isPettyCash) ...[
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Voucher number',
                    helperText:
                        _isEdit ? null : 'Generated by the server when saved',
                    border: const OutlineInputBorder(),
                  ),
                  child: Text(
                    _voucher.text.isEmpty ? 'Assigned on save' : _voucher.text,
                    style: TextStyle(
                      color: _voucher.text.isEmpty ? _formMuted : _ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _reference,
                decoration: const InputDecoration(labelText: 'Reference'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
      );

  Future<void> _pickDate() async {
    final initial =
        DateFormat('dd/MM/yyyy').tryParse(_date.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null) {
      setState(
        () => _date.text = DateFormat('dd/MM/yyyy').format(picked),
      );
    }
  }

  List<Widget> _lineCards() => [
        for (var i = 0; i < _lines.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _JournalLineCard(
            index: i,
            editor: _lines[i],
            pettyCash: _isPettyCash,
            onSelectAccount: () => _pickAccount(_lines[i]),
            onAmountsChanged: () => setState(() {}),
            onRemove: _lines.length > (_isPettyCash ? 1 : 2)
                ? () => setState(() {
                      _lines[i].dispose();
                      _lines.removeAt(i);
                    })
                : null,
          ),
        ],
      ];

  Future<String?> _pickAccount(_JournalLineEditor editor) async {
    final accountId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _FinanceAccountPicker(accounts: editor.accounts),
    );
    if (accountId != null && mounted) {
      setState(() => editor.accountId = accountId);
    }
    return accountId;
  }

  BigInt _sumAmounts(Iterable<TextEditingController> fields) =>
      fields.fold<BigInt>(
        BigInt.zero,
        (total, field) =>
            total + (_parseJournalAmountUnits(field.text) ?? BigInt.zero),
      );

  BigInt get _totalDebitUnits => _sumAmounts(_lines.map((line) => line.debit));

  BigInt get _totalCreditUnits =>
      _sumAmounts(_lines.map((line) => line.credit));

  Widget _totalsCard() {
    final debit = _totalDebitUnits;
    final credit = _totalCreditUnits;
    final difference = debit >= credit ? debit - credit : credit - debit;
    final balanced = debit > BigInt.zero && debit == credit;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _totalRow('Debit total', debit),
            const SizedBox(height: 8),
            _totalRow('Credit total', credit),
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    balanced ? 'Balanced' : 'Difference',
                    style: TextStyle(
                      color: balanced ? _green : AppColors.errorLight,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  _formatCurrencyUnits(difference),
                  style: TextStyle(
                    color: balanced ? _green : AppColors.errorLight,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, BigInt amount) => Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: _formMuted)),
          ),
          Text(
            _formatCurrencyUnits(amount),
            style: const TextStyle(
              color: _ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );

  Widget _bottomSave() => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          color: Colors.white,
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _isEdit
                          ? 'Save Changes'
                          : _isPettyCash
                              ? 'Save Petty Cash'
                              : 'Save Entry',
                    ),
            ),
          ),
        ),
      );
}

class _JournalLineEditor {
  _JournalLineEditor({
    required this.accounts,
    this.initialAccountId,
    String debit = '',
    String credit = '',
    String costCenter = '',
    String narration = '',
    this.taxCategoryId = '',
    String taxableAmount = '0',
    String taxAmount = '0',
  })  : debit = TextEditingController(text: debit),
        credit = TextEditingController(text: credit),
        costCenter = TextEditingController(text: costCenter),
        narration = TextEditingController(text: narration),
        taxableAmount = TextEditingController(text: taxableAmount),
        taxAmount = TextEditingController(text: taxAmount),
        accountId = initialAccountId;

  final List<FinanceAccount> accounts;
  final String? initialAccountId;
  String? accountId;
  final TextEditingController debit;
  final TextEditingController credit;
  final TextEditingController costCenter;
  final TextEditingController narration;
  final TextEditingController taxableAmount;
  final TextEditingController taxAmount;
  String taxCategoryId;

  void dispose() {
    debit.dispose();
    credit.dispose();
    costCenter.dispose();
    narration.dispose();
    taxableAmount.dispose();
    taxAmount.dispose();
  }
}

class _FinanceBranchPicker extends StatefulWidget {
  const _FinanceBranchPicker({required this.branches});

  final List<FinanceBranch> branches;

  @override
  State<_FinanceBranchPicker> createState() => _FinanceBranchPickerState();
}

class _FinanceBranchPickerState extends State<_FinanceBranchPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final branches = widget.branches.where((branch) {
      return branch.name.toLowerCase().contains(query) ||
          branch.code.toLowerCase().contains(query);
    }).toList(growable: false);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: Column(
            children: [
              TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Search branches',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: branches.isEmpty
                    ? const Center(child: Text('No matching branches.'))
                    : ListView.builder(
                        itemCount: branches.length,
                        itemBuilder: (context, index) {
                          final branch = branches[index];
                          return ListTile(
                            title: Text(
                              branch.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle:
                                branch.code.isEmpty ? null : Text(branch.code),
                            onTap: () => Navigator.of(context).pop(branch.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FinanceAccountPicker extends StatefulWidget {
  const _FinanceAccountPicker({required this.accounts});

  final List<FinanceAccount> accounts;

  @override
  State<_FinanceAccountPicker> createState() => _FinanceAccountPickerState();
}

class _FinanceAccountPickerState extends State<_FinanceAccountPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final accounts = widget.accounts.where((account) {
      return account.label.toLowerCase().contains(query) ||
          account.accountType.toLowerCase().contains(query);
    }).toList(growable: false);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: Column(
            children: [
              TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Search accounts',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: accounts.isEmpty
                    ? const Center(child: Text('No matching accounts.'))
                    : ListView.builder(
                        itemCount: accounts.length,
                        itemBuilder: (context, index) {
                          final account = accounts[index];
                          return ListTile(
                            title: Text(account.label),
                            subtitle: Text(account.accountType),
                            onTap: () => Navigator.of(context).pop(account.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalLineCard extends StatelessWidget {
  const _JournalLineCard({
    required this.index,
    required this.editor,
    required this.pettyCash,
    required this.onSelectAccount,
    required this.onAmountsChanged,
    this.onRemove,
  });

  final int index;
  final _JournalLineEditor editor;
  final bool pettyCash;
  final Future<String?> Function() onSelectAccount;
  final VoidCallback onAmountsChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Line ${index + 1}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove line',
                    onPressed: onRemove,
                    icon: const Icon(Icons.remove_circle_outline,
                        color: AppColors.errorLight),
                  ),
              ],
            ),
            FormField<String>(
              initialValue: editor.accountId,
              validator: (value) {
                final hasAmount =
                    (_parseJournalAmountUnits(editor.debit.text) ??
                                BigInt.zero) >
                            BigInt.zero ||
                        (_parseJournalAmountUnits(editor.credit.text) ??
                                BigInt.zero) >
                            BigInt.zero;
                if (pettyCash && !hasAmount) return null;
                return value == null || value.isEmpty
                    ? 'Select an account'
                    : null;
              },
              builder: (field) {
                FinanceAccount? selectedAccount;
                for (final account in editor.accounts) {
                  if (account.id == field.value) {
                    selectedAccount = account;
                    break;
                  }
                }
                return InkWell(
                  onTap: () async {
                    final accountId = await onSelectAccount();
                    if (accountId != null) field.didChange(accountId);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Account',
                      errorText: field.errorText,
                      suffixIcon: const Icon(Icons.search),
                    ),
                    child: Text(
                      selectedAccount?.label ?? 'Search accounts',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selectedAccount == null ? _formMuted : _ink,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: editor.costCenter,
              decoration: const InputDecoration(
                labelText: 'Cost center (optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: editor.narration,
              decoration: const InputDecoration(labelText: 'Narration'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _amountField(
                    editor.debit,
                    'Debit amount',
                    onAmountsChanged,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _amountField(
                    editor.credit,
                    'Credit amount',
                    onAmountsChanged,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountField(
    TextEditingController controller,
    String label,
    VoidCallback onChanged,
  ) =>
      TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => onChanged(),
        inputFormatters: [
          TextInputFormatter.withFunction((oldValue, newValue) =>
              newValue.text.isEmpty ||
                      _journalAmountPattern.hasMatch(newValue.text)
                  ? newValue
                  : oldValue),
        ],
        decoration: InputDecoration(labelText: label),
      );
}

class FinanceJournalDetailView extends StatefulWidget {
  const FinanceJournalDetailView({
    super.key,
    required this.sourceType,
    required this.journalId,
    this.service,
  });

  final String sourceType;
  final String journalId;
  final FinanceJournalService? service;

  @override
  State<FinanceJournalDetailView> createState() =>
      _FinanceJournalDetailViewState();
}

class _FinanceJournalDetailViewState extends State<FinanceJournalDetailView> {
  late final FinanceJournalService _service;
  FinanceJournal? _journal;
  bool _loading = true;
  bool _busy = false;
  bool _changed = false;
  String _error = '';
  bool get _isPettyCash => widget.sourceType == 'petty-cash';
  String get _entryLabel => _isPettyCash ? 'Petty cash entry' : 'Journal entry';

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? FinanceJournalService();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final journal = await _service.fetchJournal(widget.journalId);
      if (mounted) setState(() => _journal = journal);
    } on FinanceJournalApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to load journal entry.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _postJournal(FinanceJournal journal) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      try {
        await _service.postJournal(journal.id);
      } on FinanceJournalApiException catch (error) {
        if (error.code != 'BUDGET_LIMIT_EXCEEDED') rethrow;
        if (!await _confirmBudgetExceeded(error)) return;
        await _service.postJournal(
          journal.id,
          confirmBudgetExceeded: true,
        );
      }
      _changed = true;
      await successToast('$_entryLabel posted.');
      await _load();
    } on FinanceJournalApiException catch (error) {
      await errorToast(error.message);
    } catch (_) {
      await errorToast('Unable to post $_entryLabel.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmBudgetExceeded(
    FinanceJournalApiException error,
  ) async {
    final details = error.details;
    final detailsText = details is Map
        ? details.entries.map((entry) => '${entry.key}: ${entry.value}').join(
              '\n',
            )
        : details?.toString() ?? '';
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Budget limit exceeded'),
            content: Text(
              [
                error.message,
                if (detailsText.isNotEmpty) detailsText,
              ].join('\n\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Post anyway'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _reverseJournal(FinanceJournal original) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await _service.reverseJournal(original.id);
      _changed = true;
      await _load();
      if (mounted) await _showReversalResult(original, result);
    } on FinanceJournalApiException catch (error) {
      await errorToast(error.message);
    } catch (_) {
      await errorToast('Unable to reverse $_entryLabel.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showReversalResult(
    FinanceJournal original,
    Map<String, dynamic> result,
  ) async {
    final originalData = _resultJournal(
      result,
      const ['original', 'originalJournal', 'originalEntry'],
    );
    final reversalData = _resultJournal(
      result,
      const ['reversal', 'reversalJournal', 'reversalEntry'],
    );
    final originalVoucher = _resultText(
          originalData,
          const ['voucherNumber', 'voucher_number'],
        ) ??
        _resultText(
          result,
          const ['originalVoucherNumber', 'original_voucher_number'],
        ) ??
        original.voucherNumber;
    final originalStatus = _resultText(originalData, const ['status']) ??
        _resultText(result, const ['originalStatus', 'original_status']) ??
        'Reversed';
    final reversalVoucher = _resultText(
          reversalData,
          const ['voucherNumber', 'voucher_number'],
        ) ??
        _resultText(
          result,
          const ['reversalVoucherNumber', 'reversal_voucher_number'],
        ) ??
        'Not returned by server';
    final reversalStatus = _resultText(reversalData, const ['status']) ??
        _resultText(result, const ['reversalStatus', 'reversal_status']) ??
        'Posted';
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reversal completed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Original: $originalVoucher · $originalStatus'),
            const SizedBox(height: 8),
            Text('Reversal: $reversalVoucher · $reversalStatus'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic>? _resultJournal(
    Map<String, dynamic> result,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = result[key];
      if (value is Map) return Map<String, dynamic>.from(value);
    }
    return null;
  }

  String? _resultText(Map<String, dynamic>? source, List<String> keys) {
    if (source == null) return null;
    for (final key in keys) {
      final value = source[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  Future<void> _shareJournal(FinanceJournal journal) async {
    final lines = journal.lines.map((line) {
      final account = line.accountName.isEmpty
          ? line.accountId
          : '${line.accountCode} · ${line.accountName}';
      return '$account  Debit ${line.debit}  Credit ${line.credit}'
          '${line.narration.isEmpty ? '' : '\n${line.narration}'}';
    }).join('\n');
    final text = [
      journal.voucherNumber,
      'Date: ${_displayDate(journal.date)}',
      'Status: ${journal.status}',
      'Reference: ${journal.reference}',
      'Description: ${journal.description}',
      'Branch: ${journal.branchName}',
      'Amount: ${_formatAmount(_journalAmount(journal))}',
      '',
      'Journal lines:',
      lines,
    ].where((line) => line.isNotEmpty).join('\n');
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: journal.voucherNumber.isEmpty
              ? _entryLabel
              : journal.voucherNumber,
        ),
      );
    } on Exception {
      await errorToast('Unable to share $_entryLabel.');
    }
  }

  bool get _canEdit =>
      MobileAppPermissions.current
          ?.canEditFinanceJournal(_journal?.status ?? '') ==
      true;
  bool get _canPost =>
      MobileAppPermissions.current
          ?.canPostFinanceJournal(_journal?.status ?? '') ==
      true;
  bool get _canReverse =>
      MobileAppPermissions.current
          ?.canReverseFinanceJournal(_journal?.status ?? '') ==
      true;

  @override
  Widget build(BuildContext context) {
    final title = widget.sourceType == 'petty-cash'
        ? 'Petty Cash Details'
        : 'Journal Entry Details';
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: const BoxDecoration(gradient: AppGradients.pageBackground),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Get.back(result: _changed),
                      icon: const Icon(Icons.arrow_back_ios_new, color: _ink),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                    if (_journal != null)
                      IconButton(
                        tooltip: 'Share entry',
                        onPressed:
                            _busy ? null : () => _shareJournal(_journal!),
                        icon: const Icon(Icons.ios_share, color: _green),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: _green),
                      )
                    : _error.isNotEmpty
                        ? _detailError()
                        : _journal == null
                            ? _detailError('Journal entry was not found.')
                            : RefreshIndicator(
                                color: _green,
                                onRefresh: _load,
                                child: _detailContent(),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailError([String? message]) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 80),
          const Icon(Icons.error_outline, size: 44, color: _muted),
          const SizedBox(height: 12),
          Text(message ?? _error, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ],
      );

  Widget _detailContent() {
    final journal = _journal!;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  journal.voucherNumber.isEmpty
                      ? 'Finance entry'
                      : journal.voucherNumber,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 10),
                _detailRow('Date', _displayDate(journal.date)),
                _detailRow(
                  'Entry type',
                  _sourceTypeLabel(
                    journal.sourceType.isEmpty
                        ? widget.sourceType
                        : journal.sourceType,
                  ),
                ),
                _detailRow('Status', journal.status),
                _detailRow('Reference', journal.reference),
                _detailRow('Description', journal.description),
                _detailRow('Branch', journal.branchName),
                _detailRow(
                  'Amount',
                  '₹${_formatAmount(_journalAmount(journal))}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Journal lines',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                for (final line in journal.lines) ...[
                  const Divider(height: 16),
                  Text(
                    line.accountName.isNotEmpty
                        ? '${line.accountCode} · ${line.accountName}'
                        : line.accountId,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Debit: ₹${line.debit}',
                            style: const TextStyle(color: _muted)),
                      ),
                      Expanded(
                        child: Text('Credit: ₹${line.credit}',
                            style: const TextStyle(color: _muted)),
                      ),
                    ],
                  ),
                  if (line.costCenter.isNotEmpty)
                    _detailRow('Cost center', line.costCenter),
                  if (line.taxCategoryId.isNotEmpty)
                    _detailRow('Tax category', line.taxCategoryId),
                  if (line.taxableAmount != '0')
                    _detailRow('Taxable amount', line.taxableAmount),
                  if (line.taxAmount != '0')
                    _detailRow('Tax amount', line.taxAmount),
                  if (line.narration.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(line.narration,
                          style: const TextStyle(color: _muted)),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_canEdit)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final changed = await Get.toNamed<dynamic>(
                      Routes.financeJournalForm,
                      arguments: {
                        'sourceType': widget.sourceType,
                        'journalId': journal.id,
                      },
                    );
                    if (changed == true) {
                      _changed = true;
                      await _load();
                    }
                  },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
          ),
        if (_canPost)
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _confirmAction(
                      'Post entry',
                      'Post this $_entryLabel?',
                      'Post',
                      () => _postJournal(journal),
                    ),
            icon: const Icon(Icons.task_alt),
            label: const Text('Post entry'),
          ),
        if (_canReverse)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _confirmAction(
                      'Reverse entry',
                      'Reverse this posted $_entryLabel?',
                      'Reverse',
                      () => _reverseJournal(journal),
                    ),
            icon: const Icon(Icons.replay),
            label: const Text('Reverse'),
          ),
      ],
    );
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(label, style: const TextStyle(color: _muted)),
            ),
            Expanded(
              child: Text(
                value.isEmpty ? '-' : value,
                style: const TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Future<void> _confirmAction(
    String title,
    String body,
    String action,
    Future<void> Function() callback,
  ) =>
      showDialog<void>(
        context: context,
        builder: (_) => CustomConfirmationDialog(
          header: title,
          body: body,
          yesText: action,
          onYes: () {
            Get.back<void>();
            unawaited(callback());
          },
        ),
      );
}

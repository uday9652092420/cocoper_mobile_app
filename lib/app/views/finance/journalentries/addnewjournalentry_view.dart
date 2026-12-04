import 'package:flutter/material.dart';

import '../../../services/finance_journal_service.dart';
import '../finance_journal_views.dart';

class AddNewJournalEntryView extends StatelessWidget {
  const AddNewJournalEntryView({
    super.key,
    this.sourceType = 'journal-entry',
    this.journalId,
    this.service,
  });

  final String sourceType;
  final String? journalId;
  final FinanceJournalService? service;

  @override
  Widget build(BuildContext context) => FinanceJournalFormView(
        sourceType: sourceType,
        journalId: journalId,
        service: service,
      );
}

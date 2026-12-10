import 'package:flutter/material.dart';

import '../../../services/finance_journal_service.dart';
import '../finance_journal_views.dart';

class SavedJournalEntriesView extends StatelessWidget {
  const SavedJournalEntriesView({
    super.key,
    this.service,
  });

  final FinanceJournalService? service;

  @override
  Widget build(BuildContext context) => FinanceJournalListView(
        sourceType: 'journal-entry',
        includeAllSources: true,
        service: service,
      );
}

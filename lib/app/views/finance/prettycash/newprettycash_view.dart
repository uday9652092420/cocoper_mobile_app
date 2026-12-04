import 'package:flutter/material.dart';

import '../../../services/finance_journal_service.dart';
import '../finance_journal_views.dart';

class NewPrettyCashView extends StatelessWidget {
  const NewPrettyCashView({
    super.key,
    this.journalId,
    this.service,
  });

  final String? journalId;
  final FinanceJournalService? service;

  @override
  Widget build(BuildContext context) => FinanceJournalFormView(
        sourceType: 'petty-cash',
        journalId: journalId,
        service: service,
      );
}

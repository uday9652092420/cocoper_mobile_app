import 'package:flutter/material.dart';

import '../../../services/finance_journal_service.dart';
import '../finance_journal_views.dart';

class SavePrettyCashView extends StatelessWidget {
  const SavePrettyCashView({
    super.key,
    this.service,
  });

  final FinanceJournalService? service;

  @override
  Widget build(BuildContext context) => FinanceJournalListView(
        sourceType: 'petty-cash',
        service: service,
      );
}

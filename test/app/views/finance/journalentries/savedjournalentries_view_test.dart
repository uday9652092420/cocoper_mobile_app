import 'package:cocoper_mobile/app/services/endpoints.dart';
import 'package:cocoper_mobile/app/services/finance_journal_service.dart';
import 'package:cocoper_mobile/app/views/finance/journalentries/savedjournalentries_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show GetMaterialApp;

void main() {
  testWidgets('loads and displays saved journal entries', (tester) async {
    Map<String, dynamic>? journalQuery;
    final service = FinanceJournalService(
      get: (endpoint, {queryParameters}) async {
        final data = endpoint == EndPoints.financeJournals
            ? [
                {
                  'id': 'journal-1',
                  'voucherNumber': 'JV-000001',
                  'date': '2026-11-24',
                  'status': 'Posted',
                  'sourceType': 'journal-entry',
                  'reference': 'REF-1',
                  'amount': 125.5,
                  'branchId': 'branch-uuid',
                },
                {
                  'id': 'journal-2',
                  'voucherNumber': 'JV-000002',
                  'date': '2026-12-10',
                  'status': 'Posted',
                  'sourceType': 'purchase-invoice',
                  'reference': 'QPI-01',
                  'amount': 14950,
                  'branchId': 'branch-uuid',
                },
              ]
            : {
                'branches': [
                  {
                    'id': 'branch-uuid',
                    'branch_name': 'Ameer Pet Branch',
                  },
                ],
                'default_branch_id': 'branch-uuid',
              };
        if (endpoint == EndPoints.financeJournals) {
          journalQuery = queryParameters;
        }
        return Response<dynamic>(
          requestOptions: RequestOptions(path: endpoint),
          statusCode: 200,
          data: {'success': true, 'data': data},
        );
      },
    );

    await tester.pumpWidget(
      GetMaterialApp(
        home: SavedJournalEntriesView(service: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Journal Entries'), findsOneWidget);
    expect(find.text('JV-000001'), findsOneWidget);
    expect(find.text('JV-000002'), findsOneWidget);
    expect(find.text('Posted'), findsNWidgets(2));
    expect(find.text('Reference: REF-1'), findsOneWidget);
    expect(find.text('Purchase Invoice'), findsOneWidget);
    expect(journalQuery, isEmpty);

    await tester.tap(find.text('All branches'));
    await tester.pumpAndSettle();
    expect(find.text('Ameer Pet Branch'), findsOneWidget);
    expect(find.text('branch-uuid'), findsNothing);
  });
}

import 'package:cocoper_mobile/app/services/endpoints.dart';
import 'package:cocoper_mobile/app/services/finance_journal_service.dart';
import 'package:cocoper_mobile/app/views/finance/journalentries/savedjournalentries_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show GetMaterialApp;

void main() {
  testWidgets('loads and displays saved journal entries', (tester) async {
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
    expect(find.text('Posted'), findsOneWidget);
    expect(find.text('Reference: REF-1'), findsOneWidget);

    await tester.tap(find.text('All branches'));
    await tester.pumpAndSettle();
    expect(find.text('Ameer Pet Branch'), findsOneWidget);
    expect(find.text('branch-uuid'), findsNothing);
  });
}

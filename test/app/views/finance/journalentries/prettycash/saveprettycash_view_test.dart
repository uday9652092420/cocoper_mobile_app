import 'package:cocoper_mobile/app/services/endpoints.dart';
import 'package:cocoper_mobile/app/services/finance_journal_service.dart';
import 'package:cocoper_mobile/app/views/finance/prettycash/saveprettycash_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show GetMaterialApp;

void main() {
  testWidgets('loads petty cash entries from the shared journal API',
      (tester) async {
    final requests = <({String endpoint, Map<String, dynamic>? query})>[];
    final service = FinanceJournalService(
      get: (endpoint, {queryParameters}) async {
        requests.add((endpoint: endpoint, query: queryParameters));
        final data = endpoint == EndPoints.financeJournals
            ? [
                {
                  'id': 'petty-cash-1',
                  'voucherNumber': 'PC-000001',
                  'date': '2026-11-14',
                  'status': 'Draft',
                  'sourceType': 'petty-cash',
                  'amount': 500,
                },
              ]
            : {
                'branches': [
                  {
                    'id': 'branch-1',
                    'branch_name': 'Jangaon Branch',
                  },
                ],
                'default_branch_id': 'branch-1',
              };
        return Response<dynamic>(
          requestOptions: RequestOptions(path: endpoint),
          statusCode: 200,
          data: {'success': true, 'data': data},
        );
      },
    );

    await tester.pumpWidget(
      GetMaterialApp(home: SavePrettyCashView(service: service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Petty Cash').first, findsOneWidget);
    expect(find.text('PC-000001'), findsOneWidget);
    expect(requests.first.endpoint, EndPoints.financeJournals);
    expect(requests.first.query?['sourceType'], 'petty-cash');
  });
}

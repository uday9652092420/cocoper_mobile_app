import 'package:cocoper_mobile/app/services/endpoints.dart';
import 'package:cocoper_mobile/app/services/finance_journal_service.dart';
import 'package:cocoper_mobile/app/views/finance/prettycash/newprettycash_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show TextFormField;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show GetMaterialApp;

void main() {
  testWidgets('loads petty cash journal fields and account options',
      (tester) async {
    final requestedEndpoints = <String>[];
    final service = FinanceJournalService(
      get: (endpoint, {queryParameters}) async {
        requestedEndpoints.add(endpoint);
        final data = switch (endpoint) {
          EndPoints.financeAccounts => [
              {
                'id': 'expense-account',
                'code': 'EX100',
                'name': 'Office Expense',
                'accountType': 'Expenses',
                'subType': 'Account',
                'isActive': true,
              },
              {
                'id': 'cash-ledger',
                'code': 'AS100',
                'name': 'Cash on hand',
                'accountType': 'Assets',
                'subType': 'Account',
                'isActive': true,
              },
              {
                'id': 'expense-group',
                'code': 'EX000',
                'name': 'Expense group',
                'accountType': 'Expenses',
                'subType': 'Group',
                'isActive': true,
              },
            ],
          EndPoints.mobileBootstrap => {
              'organization': {
                'id': 'org-1',
                'organization_name': 'Ram Hanuman Cocos Pvt Ltd',
              },
              'branches': [
                {'id': 'branch-1', 'branch_name': 'Jangaon Branch'},
              ],
              'default_branch_id': 'branch-1',
            },
          _ => throw StateError('Unexpected endpoint: $endpoint'),
        };
        return Response<dynamic>(
          requestOptions: RequestOptions(path: endpoint),
          statusCode: 200,
          data: {'success': true, 'data': data},
        );
      },
    );

    await tester.pumpWidget(
      GetMaterialApp(home: NewPrettyCashView(service: service)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final label in [
      'New Petty Cash',
      'Branch',
      'Date',
      'Business unit',
      'Status',
      'Reference',
      'Description',
      'Account',
      'Cost center (optional)',
      'Narration',
      'Debit amount',
      'Credit amount',
    ]) {
      expect(find.text(label), findsOneWidget, reason: '$label is shown');
    }
    expect(find.text('Ram Hanuman Cocos Pvt Ltd'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(find.text('Cash account'), findsNothing);
    expect(requestedEndpoints, isNot(contains(EndPoints.financeBankAccounts)));

    await tester.tap(find.text('Search accounts'));
    await tester.pumpAndSettle();
    expect(find.text('EX100 · Office Expense'), findsOneWidget);
    expect(find.text('AS100 · Cash on hand'), findsOneWidget);
    expect(find.text('EX000 · Expense group'), findsNothing);
    expect(find.text('Entry date'), findsNothing);
    expect(find.text('Voucher number'), findsNothing);
    expect(find.text('Expense amount'), findsNothing);
    expect(
      find.text(
        'Supplier details are not supported by the current journal API.',
      ),
      findsNothing,
    );
  });

  testWidgets('saves balanced debit and credit lines like the web form',
      (tester) async {
    Map<String, dynamic>? savedPayload;
    final service = FinanceJournalService(
      get: (endpoint, {queryParameters}) async {
        final data = switch (endpoint) {
          EndPoints.financeAccounts => [
              {
                'id': 'cash-ledger',
                'code': 'AS100',
                'name': 'Cash on hand',
                'accountType': 'Assets',
                'subType': 'Account',
                'isActive': true,
              },
            ],
          EndPoints.mobileBootstrap => {
              'branches': [
                {'id': 'branch-1', 'branch_name': 'Jangaon Branch'},
              ],
              'default_branch_id': 'branch-1',
            },
          _ => throw StateError('Unexpected endpoint: $endpoint'),
        };
        return Response<dynamic>(
          requestOptions: RequestOptions(path: endpoint),
          statusCode: 200,
          data: {'success': true, 'data': data},
        );
      },
      post: (endpoint, body) async {
        expect(endpoint, EndPoints.financeJournals);
        savedPayload = Map<String, dynamic>.from(body as Map);
        return Response<dynamic>(
          requestOptions: RequestOptions(path: endpoint),
          statusCode: 200,
          data: {
            'success': true,
            'data': {
              'id': 'petty-cash-1',
              'voucherNumber': 'PC-000001',
              'date': '2026-11-27',
              'status': 'Draft',
              'sourceType': 'petty-cash',
            },
          },
        );
      },
    );

    await tester.pumpWidget(
      GetMaterialApp(home: NewPrettyCashView(service: service)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AS100 · Cash on hand'));
    await tester.pumpAndSettle();

    final debitField = find.ancestor(
      of: find.text('Debit amount'),
      matching: find.byType(TextFormField),
    );
    final creditField = find.ancestor(
      of: find.text('Credit amount'),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(debitField);
    await tester.enterText(debitField, '10.25');
    await tester.enterText(creditField, '10.25');
    await tester.tap(find.text('Add line'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Petty Cash'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(savedPayload, isNotNull);
    expect(savedPayload?['journalType'], 'petty-cash');
    final lines = (savedPayload?['lines'] as List)
        .map((line) => Map<String, dynamic>.from(line as Map))
        .toList();
    expect(lines, [
      {
        'accountId': 'cash-ledger',
        'branchId': 'branch-1',
        'narration': '',
        'debit': '10.25',
        'credit': '0',
      },
      {
        'accountId': 'cash-ledger',
        'branchId': 'branch-1',
        'narration': '',
        'debit': '0',
        'credit': '10.25',
      },
    ]);
  });

  testWidgets('shows all existing debit and credit lines when editing',
      (tester) async {
    final requestedEndpoints = <String>[];
    final service = FinanceJournalService(
      get: (endpoint, {queryParameters}) async {
        requestedEndpoints.add(endpoint);
        if (endpoint == EndPoints.financeJournal('petty-cash-1')) {
          return Response<dynamic>(
            requestOptions: RequestOptions(path: endpoint),
            statusCode: 200,
            data: {
              'success': true,
              'data': {
                'id': 'petty-cash-1',
                'voucherNumber': 'PC-000001',
                'date': '2026-11-27',
                'status': 'Draft',
                'sourceType': 'petty-cash',
                'branchId': 'branch-1',
                'lines': [
                  {
                    'accountId': 'expense-account',
                    'debit': '10',
                    'credit': '0',
                    'narration': '',
                  },
                  {
                    'accountId': 'cash-ledger',
                    'debit': '0',
                    'credit': '10',
                    'narration': 'Petty cash',
                  },
                ],
              },
            },
          );
        }
        final data = switch (endpoint) {
          EndPoints.financeAccounts => [
              {
                'id': 'expense-account',
                'code': 'EX100',
                'name': 'Office Expense',
                'accountType': 'Expenses',
                'subType': 'Account',
                'isActive': true,
              },
              {
                'id': 'cash-ledger',
                'code': 'AS100',
                'name': 'Cash on hand',
                'accountType': 'Assets',
                'subType': 'Account',
                'isActive': true,
              },
            ],
          EndPoints.mobileBootstrap => {
              'branches': [
                {'id': 'branch-1', 'branch_name': 'Jangaon Branch'},
              ],
              'default_branch_id': 'branch-1',
            },
          _ => throw StateError('Unexpected endpoint: $endpoint'),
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
        home: NewPrettyCashView(
          journalId: 'petty-cash-1',
          service: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Debit amount'), findsNWidgets(2));
    expect(find.text('Credit amount'), findsNWidgets(2));
    expect(find.text('Cash account'), findsNothing);
    expect(requestedEndpoints, isNot(contains(EndPoints.financeBankAccounts)));

    final creditFields = tester.widgetList<TextFormField>(
      find.ancestor(
        of: find.text('Credit amount'),
        matching: find.byType(TextFormField),
      ),
    );
    expect(
      creditFields.map((field) => field.controller!.text),
      ['0', '10'],
    );
  });
}

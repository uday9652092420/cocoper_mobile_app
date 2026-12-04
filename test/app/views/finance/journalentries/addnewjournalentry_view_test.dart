import 'dart:ui' show Size;

import 'package:cocoper_mobile/app/services/endpoints.dart';
import 'package:cocoper_mobile/app/services/finance_journal_service.dart';
import 'package:cocoper_mobile/app/theme/app_theme.dart';
import 'package:cocoper_mobile/app/views/finance/journalentries/addnewjournalentry_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show Scaffold, TextFormField, Theme;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show GetMaterialApp;

void main() {
  testWidgets('shows all journal header and line fields', (tester) async {
    tester.view.physicalSize = const Size(375, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requestedEndpoints = <String>[];
    final service = FinanceJournalService(
      get: (endpoint, {queryParameters}) async {
        requestedEndpoints.add(endpoint);
        final data = switch (endpoint) {
          EndPoints.financeAccounts => [
              {
                'id': 'account-1',
                'code': 'EX100',
                'name': 'Office Expense',
                'accountType': 'Expenses',
                'subType': 'Account',
                'isActive': true,
              },
              {
                'id': 'group-1',
                'code': 'EX000',
                'name': 'Expense group',
                'accountType': 'Expenses',
                'subType': 'Group',
                'isActive': true,
              },
              {
                'id': 'sub-group-1',
                'code': 'EX010',
                'name': 'Travel subgroup',
                'accountType': 'Expenses',
                'subType': 'Sub Group',
                'isActive': true,
              },
            ],
          EndPoints.mobileBootstrap => {
              'branches': [
                {
                  'id': 'branch-1',
                  'branch_name': 'Jangaon Branch with a long name',
                },
              ],
              'default_branch_id': 'branch-1',
            },
          EndPoints.financeTaxCategories => [
              {'id': 'tax-1', 'code': 'GST18', 'name': 'GST 18%'},
            ],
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
        home: AddNewJournalEntryView(service: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(requestedEndpoints, isNot(contains(EndPoints.financeTaxCategories)));
    final formTheme = tester.widget<Theme>(
      find
          .ancestor(
            of: find.byType(Scaffold).last,
            matching: find.byType(Theme),
          )
          .first,
    );
    expect(
      formTheme.data.inputDecorationTheme.labelStyle?.color,
      AppColors.textDefaultLight,
    );

    await tester.tap(find.text('Jangaon Branch with a long name').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Jangaon Branch with a long name').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final label in [
      'Branch',
      'Entry date',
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
    expect(find.text('Tax category'), findsNothing);
    expect(find.text('Taxable amount'), findsNothing);
    expect(find.text('Tax amount'), findsNothing);

    await tester.tap(find.text('Search accounts'));
    await tester.pumpAndSettle();
    expect(find.text('EX100 · Office Expense'), findsOneWidget);
    expect(find.text('EX000 · Expense group'), findsNothing);
    expect(find.text('EX010 · Travel subgroup'), findsNothing);
    await tester.tap(find.text('EX100 · Office Expense'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final debitField = find.ancestor(
      of: find.text('Debit amount'),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(debitField);
    await tester.enterText(debitField, '12.345');
    expect(tester.widget<TextFormField>(debitField).controller!.text, isEmpty);
    await tester.enterText(debitField, '12.34');
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(debitField).controller!.text, '12.34');
    expect(find.text('₹12.34'), findsNWidgets(2));
    expect(find.text('₹0.00'), findsOneWidget);
  });
}

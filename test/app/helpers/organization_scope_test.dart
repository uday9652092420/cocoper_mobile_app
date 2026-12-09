import 'package:cocoper_mobile/app/helpers/organization_scope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OrganizationScope.resolveId', () {
    test('uses bootstrap organization when user organization is omitted', () {
      expect(
        OrganizationScope.resolveId(
          bootstrapOrganizationId: 'org-1',
        ),
        'org-1',
      );
    });

    test('accepts matching organization IDs from login and bootstrap', () {
      expect(
        OrganizationScope.resolveId(
          loginUserOrganizationId: ' org-1 ',
          bootstrapUserOrganizationId: 'org-1',
          bootstrapOrganizationId: 'org-1',
        ),
        'org-1',
      );
    });

    test('rejects conflicting organization IDs', () {
      expect(
        () => OrganizationScope.resolveId(
          loginUserOrganizationId: 'org-1',
          bootstrapOrganizationId: 'org-2',
        ),
        throwsFormatException,
      );
    });

    test('ignores absent and stringified null organization IDs', () {
      expect(
        OrganizationScope.resolveId(
          loginUserOrganizationId: ' null ',
          bootstrapUserOrganizationId: 'undefined',
        ),
        isNull,
      );
    });
  });
}

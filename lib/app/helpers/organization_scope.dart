class OrganizationScope {
  const OrganizationScope._();

  static String? resolveId({
    Object? loginUserOrganizationId,
    Object? bootstrapUserOrganizationId,
    Object? bootstrapOrganizationId,
  }) {
    final ids = {
      _normalize(loginUserOrganizationId),
      _normalize(bootstrapUserOrganizationId),
      _normalize(bootstrapOrganizationId),
    }..remove(null);

    if (ids.length > 1) {
      throw const FormatException(
        'Login and bootstrap organization scopes do not match.',
      );
    }
    return ids.isEmpty ? null : ids.single;
  }

  static String? _normalize(Object? value) {
    final normalized = value?.toString().trim() ?? '';
    if (normalized.isEmpty ||
        normalized.toLowerCase() == 'null' ||
        normalized.toLowerCase() == 'undefined') {
      return null;
    }
    return normalized;
  }
}

class RoleHelper {
  /// Focused Brands approval hierarchy in ascending authority order.
  static const List<String> focusedHierarchyLevels = [
    'FSE / SO',
    'ASM',
    'RSM',
    'HOD / ADMIN',
  ];

  /// Hierarchy rank (1: FSE/SO, 2: ASM, 3: RSM, 4: HOD/ADMIN).
  static int hierarchyLevel(String? role) {
    final norm = normalizeRole(role);
    if (norm == 'HOD' || norm == 'ADMIN') return 4;
    if (norm == 'RM' || norm == 'RSM') return 3;
    if (norm == 'AM' || norm == 'ASM') return 2;
    return 1;
  }

  /// Every position in the hierarchy except FSE / SO can edit FSE focused brand uploads.
  static bool canEditFocusedBrands(String? role) => hierarchyLevel(role) >= 2;

  /// Normalizes any backend role into standard internal tiers:
  /// AM (ASM / Area Manager)
  /// RM (RSM / Regional Manager)
  /// HOD / ADMIN (Head of Department / Admin)
  /// SO (SO / FSE / Field Sales Executive / Sales Officer)
  static String normalizeRole(String? role) {
    if (role == null || role.trim().isEmpty) return '';
    final norm = role.trim().toUpperCase();
    if (norm == 'HOD' || norm.contains('HOD') || norm.contains('HEAD')) {
      return 'HOD';
    } else if (norm == 'ADMIN' || norm.contains('ADMIN')) {
      return 'ADMIN';
    } else if (norm == 'ASM' || norm == 'AM' || norm.contains('AREA')) {
      return 'AM';
    } else if (norm == 'RSM' || norm == 'RM' || norm.contains('REGION')) {
      return 'RM';
    } else if (norm == 'SO' ||
        norm == 'FSE' ||
        norm.contains('SALE') ||
        norm.contains('SALES') ||
        norm.contains('FIELD') ||
        norm.contains('EXECUTIVE')) {
      return 'SO';
    }
    return norm;
  }

  /// Maps any backend rolecode or role name to the standard UI display name:
  /// SO -> FSE
  /// AM -> ASM
  /// RM -> RSM
  /// HOD / ADMIN -> HOD / ADMIN
  static String formatRole(String? role) {
    if (role == null || role.trim().isEmpty) return 'FSE';
    final norm = role.trim().toUpperCase();
    if (norm == 'HOD' || norm.contains('HOD') || norm.contains('HEAD')) {
      return 'HOD';
    } else if (norm == 'ADMIN' || norm.contains('ADMIN')) {
      return 'HOD / ADMIN';
    } else if (norm == 'SO' ||
        norm == 'FSE' ||
        norm.contains('SALE OFF') ||
        norm.contains('SALES OFF') ||
        norm.contains('SALE OFFICER') ||
        norm.contains('SALES OFFICER') ||
        norm.contains('SALES') ||
        norm.contains('SALE')) {
      return 'FSE';
    } else if (norm == 'AM' ||
        norm == 'ASM' ||
        norm.contains('AREA') ||
        norm.contains('AREA MANAGER')) {
      return 'ASM';
    } else if (norm == 'RM' ||
        norm == 'RSM' ||
        norm.contains('REGION') ||
        norm.contains('REGIONAL MANAGER')) {
      return 'RSM';
    }
    return norm;
  }

  /// Hierarchy badge text matching the 4 hierarchy levels.
  static String hierarchyBadge(String? role) {
    switch (hierarchyLevel(role)) {
      case 4:
        return 'HOD / ADMIN';
      case 3:
        return 'RSM';
      case 2:
        return 'ASM';
      default:
        return 'FSE / SO';
    }
  }

  /// Full descriptive title
  static String roleFullTitle(String? role) {
    final f = formatRole(role);
    switch (f) {
      case 'FSE':
        return 'Field Sales Executive (FSE / SO)';
      case 'ASM':
        return 'Area Sales Manager (ASM)';
      case 'RSM':
        return 'Regional Sales Manager (RSM)';
      case 'HOD':
      case 'HOD / ADMIN':
        return 'Head of Department / Admin (HOD / ADMIN)';
      default:
        return f;
    }
  }

  /// Plural team name for UI headers
  static String teamTitle(String? userRole, int count) {
    final f = formatRole(userRole);
    if (f == 'ASM') {
      return 'FSE MEMBERS ($count)';
    } else if (f == 'RSM') {
      return 'TEAM MEMBERS ($count)';
    }
    return 'TEAM MEMBERS ($count)';
  }
}

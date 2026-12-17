import 'package:flutter_riverpod/flutter_riverpod.dart';

enum VaultViewMode {
  all,
  favorites,
  archive,
}

enum VaultAuditFilter {
  none,
  weak,
  reused,
  aged,
  missing2fa,
}

class VaultFilterState {
  const VaultFilterState({
    this.searchQuery = '',
    this.viewMode = VaultViewMode.all,
    this.selectedCategoryId,
    this.selectedTagId,
    this.auditFilter = VaultAuditFilter.none,
    this.selectedCredentialId,
  });

  final String searchQuery;
  final VaultViewMode viewMode;
  final String? selectedCategoryId;
  final String? selectedTagId;
  final VaultAuditFilter auditFilter;
  final String? selectedCredentialId;

  VaultFilterState copyWith({
    String? searchQuery,
    VaultViewMode? viewMode,
    String? selectedCategoryId,
    bool clearCategory = false,
    String? selectedTagId,
    bool clearTag = false,
    VaultAuditFilter? auditFilter,
    String? selectedCredentialId,
    bool clearSelectedCredential = false,
  }) {
    return VaultFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      viewMode: viewMode ?? this.viewMode,
      selectedCategoryId: clearCategory
          ? null
          : (selectedCategoryId ?? this.selectedCategoryId),
      selectedTagId: clearTag ? null : (selectedTagId ?? this.selectedTagId),
      auditFilter: auditFilter ?? this.auditFilter,
      selectedCredentialId: clearSelectedCredential
          ? null
          : (selectedCredentialId ?? this.selectedCredentialId),
    );
  }
}

final vaultFilterProvider =
    NotifierProvider<VaultFilterController, VaultFilterState>(
  VaultFilterController.new,
);

class VaultFilterController extends Notifier<VaultFilterState> {
  @override
  VaultFilterState build() => const VaultFilterState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void selectViewMode(VaultViewMode mode) {
    state = state.copyWith(
      viewMode: mode,
      clearCategory: true,
      clearTag: true,
      auditFilter: VaultAuditFilter.none,
    );
  }

  void selectCategory(String? categoryId) {
    state = state.copyWith(
      viewMode: VaultViewMode.all,
      selectedCategoryId: categoryId,
      clearCategory: categoryId == null,
      clearTag: true,
      auditFilter: VaultAuditFilter.none,
    );
  }

  void selectTag(String? tagId) {
    state = state.copyWith(
      viewMode: VaultViewMode.all,
      selectedTagId: tagId,
      clearTag: tagId == null,
      clearCategory: true,
      auditFilter: VaultAuditFilter.none,
    );
  }

  void selectAuditFilter(VaultAuditFilter filter) {
    state = state.copyWith(
      viewMode: VaultViewMode.all,
      auditFilter: filter,
      clearCategory: true,
      clearTag: true,
    );
  }

  void selectCredential(String? id) {
    state = state.copyWith(
      selectedCredentialId: id,
      clearSelectedCredential: id == null,
    );
  }

  void resetAll() {
    state = const VaultFilterState();
  }
}

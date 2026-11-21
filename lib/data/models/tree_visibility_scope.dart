/// Data access scope, independent of cosmetic chart display settings.
/// This is a local policy input, not authentication or authorization.
enum TreeVisibilityScope {
  owner,
  collaborator,
  sharedViewer,
  publicLink,
  gedcomExportRedacted,
  gedcomExportFull,
  gedcomExportIncludeLiving,
}

extension TreeVisibilityPolicy on TreeVisibilityScope {
  bool get includesPrivate =>
      this == TreeVisibilityScope.owner ||
      this == TreeVisibilityScope.collaborator ||
      this == TreeVisibilityScope.gedcomExportFull;

  bool get redactsLiving =>
      this == TreeVisibilityScope.sharedViewer ||
      this == TreeVisibilityScope.gedcomExportRedacted;
}

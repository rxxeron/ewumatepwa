/// Advising and Portal Sync share one route. Old paths redirect here (see app_router).
enum AdvisingHubTab {
  sniper('Advising', '/advising-sniper'),
  portal('Portal Sync', '/portal-sync');

  final String label;

  /// The path this tab had as its own screen; its admin lock key.
  final String lockPath;
  const AdvisingHubTab(this.label, this.lockPath);

  /// The Sniper replaced the old pre-advising planner, so links without a tab
  /// (and old `?tab=plan` ones) open it.
  static AdvisingHubTab parse(String? name) =>
      AdvisingHubTab.values.firstWhere((t) => t.name == name, orElse: () => AdvisingHubTab.sniper);
}

abstract final class AdvisingHub {
  static const path = '/advising';
  static String tab(AdvisingHubTab tab) => '$path?tab=${tab.name}';
}

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dashboard_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(dashboardRepository)
final dashboardRepositoryProvider = DashboardRepositoryProvider._();

final class DashboardRepositoryProvider extends $FunctionalProvider<
    DashboardRepository,
    DashboardRepository,
    DashboardRepository> with $Provider<DashboardRepository> {
  DashboardRepositoryProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'dashboardRepositoryProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$dashboardRepositoryHash();

  @$internal
  @override
  $ProviderElement<DashboardRepository> $createElement(
          $ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DashboardRepository create(Ref ref) {
    return dashboardRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DashboardRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DashboardRepository>(value),
    );
  }
}

String _$dashboardRepositoryHash() =>
    r'dfc153d0a4fb3f6aa24222db52b7eaf7d89ab68f';

@ProviderFor(currentAnalytics)
final currentAnalyticsProvider = CurrentAnalyticsProvider._();

final class CurrentAnalyticsProvider extends $FunctionalProvider<
        AsyncValue<SemesterAnalytics?>,
        SemesterAnalytics?,
        FutureOr<SemesterAnalytics?>>
    with
        $FutureModifier<SemesterAnalytics?>,
        $FutureProvider<SemesterAnalytics?> {
  CurrentAnalyticsProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'currentAnalyticsProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$currentAnalyticsHash();

  @$internal
  @override
  $FutureProviderElement<SemesterAnalytics?> $createElement(
          $ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<SemesterAnalytics?> create(Ref ref) {
    return currentAnalytics(ref);
  }
}

String _$currentAnalyticsHash() => r'a57636f955c4965ff32a127ae7d3a4c4719f157e';

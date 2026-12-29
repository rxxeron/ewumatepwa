// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'progress_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(progressRepository)
final progressRepositoryProvider = ProgressRepositoryProvider._();

final class ProgressRepositoryProvider extends $FunctionalProvider<
    ProgressRepository,
    ProgressRepository,
    ProgressRepository> with $Provider<ProgressRepository> {
  ProgressRepositoryProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'progressRepositoryProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$progressRepositoryHash();

  @$internal
  @override
  $ProviderElement<ProgressRepository> $createElement(
          $ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ProgressRepository create(Ref ref) {
    return progressRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProgressRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProgressRepository>(value),
    );
  }
}

String _$progressRepositoryHash() =>
    r'8aa724abfe3449d01c20a718862089f0291e2a9a';

@ProviderFor(currentSemesterMarks)
final currentSemesterMarksProvider = CurrentSemesterMarksProvider._();

final class CurrentSemesterMarksProvider extends $FunctionalProvider<
        AsyncValue<List<SemesterCourseMarks>>,
        List<SemesterCourseMarks>,
        Stream<List<SemesterCourseMarks>>>
    with
        $FutureModifier<List<SemesterCourseMarks>>,
        $StreamProvider<List<SemesterCourseMarks>> {
  CurrentSemesterMarksProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'currentSemesterMarksProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$currentSemesterMarksHash();

  @$internal
  @override
  $StreamProviderElement<List<SemesterCourseMarks>> $createElement(
          $ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<List<SemesterCourseMarks>> create(Ref ref) {
    return currentSemesterMarks(ref);
  }
}

String _$currentSemesterMarksHash() =>
    r'f5b6bfd4cd7d88d4ff1990d9bc4a09c44329c50f';

/// Semester summaries, newest first: computed on the device from the
/// student's completed courses (A4), or the server's `semester_summaries`
/// rows while no completed courses are stored locally.

@ProviderFor(allSemesterSummaries)
final allSemesterSummariesProvider = AllSemesterSummariesProvider._();

/// Semester summaries, newest first: computed on the device from the
/// student's completed courses (A4), or the server's `semester_summaries`
/// rows while no completed courses are stored locally.

final class AllSemesterSummariesProvider extends $FunctionalProvider<
        AsyncValue<List<SemesterSummary>>,
        List<SemesterSummary>,
        Stream<List<SemesterSummary>>>
    with
        $FutureModifier<List<SemesterSummary>>,
        $StreamProvider<List<SemesterSummary>> {
  /// Semester summaries, newest first: computed on the device from the
  /// student's completed courses (A4), or the server's `semester_summaries`
  /// rows while no completed courses are stored locally.
  AllSemesterSummariesProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'allSemesterSummariesProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$allSemesterSummariesHash();

  @$internal
  @override
  $StreamProviderElement<List<SemesterSummary>> $createElement(
          $ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<List<SemesterSummary>> create(Ref ref) {
    return allSemesterSummaries(ref);
  }
}

String _$allSemesterSummariesHash() =>
    r'5640c9d83b4e2b96529e69349b9feba0601f8bcf';

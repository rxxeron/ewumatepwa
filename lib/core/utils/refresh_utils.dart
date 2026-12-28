import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/data_providers.dart';
import '../../features/auth/auth_providers.dart';
import '../repositories/progress_repository.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/profile_repository.dart';
import '../providers/academic_providers.dart';
import '../../features/semester_progress/semester_summary_providers.dart';

class RefreshUtils {
  /// Pull-to-refresh: send queued edits and pull server changes now. Local data
  /// stays on screen meanwhile; screens update through their watch queries.
  static Future<void> syncNow(WidgetRef ref) async {
    final coordinator = ref.read(syncCoordinatorProvider);
    if (coordinator == null) return;
    try {
      await coordinator.syncNow().timeout(const Duration(seconds: 20));
    } catch (_) {}
  }

  /// Does nothing once the screen that owns [ref] has closed.
  static void refreshAcademicData(WidgetRef ref) {
    if (ref.context.mounted) refreshContainer(ProviderScope.containerOf(ref.context, listen: false));
  }

  /// The same, for work that finishes after its screen may have closed.
  static void refreshContainer(ProviderContainer container) {
    // 1. Core Profile & Academic State
    container.invalidate(profileProvider);
    container.invalidate(userProfileProvider);
    container.invalidate(academicStateProvider);
    container.invalidate(currentSemesterCodeProvider);
    container.invalidate(nextSemesterCodeProvider);

    // 2. Marks & Summaries
    container.invalidate(currentSemesterMarksProvider);
    container.invalidate(allSemesterSummariesProvider);
    
    // 3. Analytics & Projections
    container.invalidate(currentAnalyticsProvider);
    container.invalidate(projectedCGPAProvider);
    container.invalidate(academicYearsFutureProvider);
    container.invalidate(currentYearEarnedCreditsProvider);
    
    // 4. Scholarship & Goals
    container.invalidate(userScholarshipPolicyProvider);
    container.invalidate(awardedScholarshipProvider);
    // goalGradesProvider is a StateNotifier, usually updated manually, 
    // but its internal listener will fire on currentSemesterMarksProvider refresh.
  }
}

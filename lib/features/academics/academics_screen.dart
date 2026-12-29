import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/providers/scaffold_provider.dart';
import '../../core/theme/ewu_theme_extension.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/screen_lock_gate.dart';
import 'degree/degree_progress_screen.dart';
import '../semester_progress/semester_progress_screen.dart';
import '../semester_progress/semester_summary_screen.dart';

/// Paths of the Academics area. Old paths redirect here (see app_router).
abstract final class AcademicsRoutes {
  static const root = '/academics';
  static const gradeEntry = '/academics/grade-entry';
  static String tab(AcademicsTab tab) => tab == AcademicsTab.semester ? root : '$root?tab=${tab.name}';
}

enum AcademicsTab {
  semester('This semester'),
  results('Results'),
  degree('Degree');

  final String label;
  const AcademicsTab(this.label);

  static AcademicsTab parse(String? name) =>
      AcademicsTab.values.firstWhere((t) => t.name == name, orElse: () => AcademicsTab.semester);
}

/// One place for everything about grades: this semester's marks and
/// attendance, results and goals across semesters, and degree progress.
class AcademicsScreen extends ConsumerStatefulWidget {
  final AcademicsTab initialTab;
  const AcademicsScreen({super.key, this.initialTab = AcademicsTab.semester});

  @override
  ConsumerState<AcademicsScreen> createState() => _AcademicsScreenState();
}

class _AcademicsScreenState extends ConsumerState<AcademicsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: AcademicsTab.values.length, vsync: this, initialIndex: widget.initialTab.index);

  @override
  void didUpdateWidget(covariant AcademicsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A link to another tab while the screen is open (drawer, dashboard card).
    if (oldWidget.initialTab != widget.initialTab) _tabs.animateTo(widget.initialTab.index);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return FullGradientScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: Icon(Icons.menu_rounded, color: colors.textPrimary),
          onPressed: () => ref.read(scaffoldKeyProvider).currentState?.openDrawer(),
        ),
        title: Text(
          'Academics',
          style: GoogleFonts.sora(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Update results',
            icon: Icon(Icons.edit_note_rounded, color: colors.primaryCyan, size: 26),
            onPressed: () => context.push(AcademicsRoutes.gradeEntry),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: colors.surfaceNavyBlue,
              borderRadius: BorderRadius.circular(20),
            ),
            child: TabBar(
              controller: _tabs,
              indicator: BoxDecoration(color: colors.accent, borderRadius: BorderRadius.circular(14)),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              padding: const EdgeInsets.all(4),
              labelPadding: const EdgeInsets.symmetric(horizontal: 6),
              labelColor: colors.onAccent,
              unselectedLabelColor: colors.textSecondary,
              labelStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 12),
              unselectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 12),
              tabs: [for (final t in AcademicsTab.values) Tab(text: t.label)],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        // Results has its own tabs; swiping changes those, the bar above changes these.
        physics: const NeverScrollableScrollPhysics(),
        // Each tab keeps the admin lock of the screen it replaced.
        children: const [
          ScreenLockGate(lockPath: '/semester-progress', child: SemesterProgressScreen(embedded: true)),
          ScreenLockGate(lockPath: '/semester-summary', child: SemesterSummaryScreen(embedded: true)),
          ScreenLockGate(lockPath: '/degree-progress', child: DegreeProgressScreen(embedded: true)),
        ],
      ),
    );
  }
}

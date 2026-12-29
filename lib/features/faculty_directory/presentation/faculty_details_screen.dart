import 'package:ewumate/core/utils/normalize.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/faculty.dart';
import '../../../core/models/faculty_office_hour.dart';
import '../../../core/repositories/office_hours_repository.dart';
import '../../../core/providers/academic_providers.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import 'widgets/submit_faculty_review_sheet.dart';
import 'widgets/submit_office_hours_sheet.dart';
import '../../../core/models/faculty_review.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_tabs.dart';
import 'widgets/details/faculty_hero_card.dart';
import 'widgets/details/faculty_about_tab.dart';
import 'widgets/details/faculty_courses_tab.dart';
import 'widgets/details/faculty_office_hours_tab.dart';
import 'widgets/details/faculty_reviews_tab.dart';

// Riverpod Provider to fetch approved office hours for the active semester
final approvedOfficeHoursProvider = FutureProvider.family<List<FacultyOfficeHour>, String>((ref, initials) async {
  final activeSemester = ref.watch(academicStateProvider).value;
  final semesterCode = activeSemester?.currentSemesterCode ?? semesterLabel(termOn(DateTime.now()));
  return ref.watch(officeHoursRepositoryProvider).getApprovedOfficeHours(initials, semesterCode);
});

class FacultyDetailsScreen extends ConsumerStatefulWidget {
  final Faculty faculty;

  const FacultyDetailsScreen({
    super.key,
    required this.faculty,
  });

  @override
  ConsumerState<FacultyDetailsScreen> createState() => _FacultyDetailsScreenState();
}

class _FacultyDetailsScreenState extends ConsumerState<FacultyDetailsScreen> with SingleTickerProviderStateMixin {
  static const _tabs = ['About', 'Courses', 'Hours', 'Reviews', 'Contact'];
  static const _hours = 2, _reviews = 3;

  // The button at the bottom belongs to the open tab.
  late final TabController _tabController = TabController(length: _tabs.length, vsync: this)
    ..addListener(() => setState(() {}));

  Faculty get _faculty => widget.faculty;

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _copyEmail(String email) {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: email));
    _say('Email copied');
  }

  Future<void> _open(Uri uri, String problem) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) _say(problem);
  }

  void _sendEmail(String email) => _open(Uri(scheme: 'mailto', path: email), 'No email app found. Copy the address instead.');

  void _openUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri != null) _open(uri, 'Could not open the link.');
  }

  Future<void> _sendOfficeHours() async {
    final sent = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SubmitOfficeHoursSheet(facultyInitials: _faculty.shortName),
    );
    if (sent == true && mounted) ref.invalidate(approvedOfficeHoursProvider(_faculty.shortName));
  }

  /// A student has one review for each teacher, so a second one edits the first.
  Future<void> _review(FacultyReview? existing) async {
    if (ref.read(currentUserProvider) == null) return _say('Please sign in to write a review.');
    final sent = await showSubmitFacultyReviewSheet(
      context,
      facultyInitials: _faculty.shortName,
      facultyName: _faculty.fullName,
      currentSemester:
          ref.read(academicStateProvider).value?.currentSemesterCode ?? semesterLabel(termOn(DateTime.now())),
      existingReview: existing,
    );
    if (sent != true || !mounted) return;
    ref.invalidate(facultyApprovedReviewsProvider(_faculty.shortName));
    ref.invalidate(facultyMyReviewsProvider(_faculty.shortName));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final initials = _faculty.shortName;
    final email = _faculty.email ?? '', page = _faculty.profileUrl ?? '';
    final mine = ref.watch(facultyMyReviewsProvider(initials)).value?.firstOrNull;
    final (String, VoidCallback)? button = switch (_tabController.index) {
      _hours => ('Send new office hours', _sendOfficeHours),
      _reviews => (mine == null ? 'Write a review' : 'Edit your review', () => _review(mine)),
      _ => email.isEmpty ? null : ('Copy Official Email', () => _copyEmail(email)),
    };

    return FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: 'Faculty Details',
        showBack: true,
        actions: [
          if (page.isNotEmpty)
            IconButton(
              icon: Icon(Icons.open_in_new_rounded, color: c.textPrimary),
              onPressed: () => _openUrl(page),
              tooltip: 'University page',
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xs),
                    child: FacultyHeroCard(faculty: _faculty, onSendEmail: _sendEmail),
                  ),
                ),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _SliverTabBarDelegate(ewuTabBar(context, _tabController, _tabs), backgroundColor: c.bg),
                ),
              ],
              body: TabBarView(
                controller: _tabController,
                children: [
                  FacultyAboutTab(faculty: _faculty),
                  FacultyCoursesTab(facultyShortName: initials, activeSemesterAsync: ref.watch(academicStateProvider)),
                  FacultyOfficeHoursTab(
                    officeHoursAsync: ref.watch(approvedOfficeHoursProvider(initials)),
                    officeRoom: _faculty.officeRoom,
                    onOpenUrl: _openUrl,
                  ),
                  FacultyReviewsTab(initials: initials, onEdit: _review),
                  FacultyContactTab(faculty: _faculty, onSendEmail: _sendEmail, onOpenUrl: _openUrl),
                ],
              ),
            ),
          ),
          if (button != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
                child: SizedBox(
                  width: double.infinity,
                  child: EwuPillButton(label: button.$1, height: 52, onPressed: button.$2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  final Color backgroundColor;

  _SliverTabBarDelegate(this._tabBar, {required this.backgroundColor});

  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: backgroundColor,
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return _tabBar != oldDelegate._tabBar || backgroundColor != oldDelegate.backgroundColor;
  }
}

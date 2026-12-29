import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/data_providers.dart';
import '../../../core/data/repos/local_queries.dart';
import '../../../core/data/sync/scope_catalog.dart';
import '../../../core/providers/academic_providers.dart';
import '../../../core/providers/supabase_provider.dart';
import '../../../core/repositories/profile_repository.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/course_utils.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_picker.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';

/// Reminders every class has; the scheduler adds the student's own to these.
const usualReminders = [60, 30, 15];

/// "2 hours", "1 hour 30 minutes", "45 minutes"
String reminderText(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return [
    if (h > 0) '$h ${h == 1 ? 'hour' : 'hours'}',
    if (m > 0) '$m ${m == 1 ? 'minute' : 'minutes'}',
  ].join(' ');
}

/// "8:10" for a reminder of [minutes] before a class at "10:10 AM".
String reminderClock(String start, int minutes) {
  final at = (CourseUtils.parseTimeToDouble(start) * 60).round() - minutes;
  final t = at < 0 ? at + 24 * 60 : at;
  final h = t ~/ 60 % 12;
  return '${h == 0 ? 12 : h}:${(t % 60).toString().padLeft(2, '0')}';
}

/// The student's own times in a stored setting, longest first.
List<int> ownReminders(Object? stored) => {
      if (stored is List)
        for (final e in stored)
          if (int.tryParse('$e') case final n? when n > 0 && n <= 300 && !usualReminders.contains(n)) n,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

typedef ReminderCourse = ({String code, String name, String? start});

/// The courses of the running semester with the time of their first class.
final reminderCoursesProvider = FutureProvider.autoDispose<List<ReminderCourse>>((ref) async {
  final user = ref.watch(supabaseClientProvider).auth.currentUser;
  if (user == null) return const [];
  final coursesSet = <String>{};
  final starts = <String, String>{}, names = <String, String>{};
  final db = ref.watch(appDatabaseProvider);
  final activeSem = (await ref.watch(academicStateProvider.future))?.currentSemesterCode ?? '';
  if (activeSem.isNotEmpty) {
    final grid = await LocalQueries(db).weeklyGrid(user.id, activeSem);
    for (final day in grid.values) {
      if (day is! List) continue;
      for (final c in day.whereType<Map>()) {
        final code = '${c['courseCode'] ?? c['course_code'] ?? ''}'.trim().toUpperCase();
        if (code.isEmpty) continue;
        coursesSet.add(code);
        final start = '${c['startTime'] ?? c['start_time'] ?? ''}', name = '${c['courseName'] ?? c['course_name'] ?? ''}';
        if (start.isNotEmpty) starts.putIfAbsent(code, () => start);
        if (name.isNotEmpty) names.putIfAbsent(code, () => name);
      }
    }
    if (coursesSet.isEmpty) {
      for (final row in await db.getRows('enrollments', semester: normSemester(activeSem))) {
        final code = '${row['course_code'] ?? ''}'.trim().toUpperCase();
        if (row['user_id'] == user.id && row['status'] != 'upcoming' && code.isNotEmpty) coursesSet.add(code);
      }
    }
  }
  return [
    for (final code in coursesSet.toList()..sort())
      (code: code, name: names[code] ?? CourseUtils.getCourseTitle(code), start: starts[code]),
  ];
});

/// Own reminder times for each course, next to the usual ones.
class ReminderSettingsScreen extends ConsumerStatefulWidget {
  const ReminderSettingsScreen({super.key});

  @override
  ConsumerState<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends ConsumerState<ReminderSettingsScreen> {
  static const _choices = [5, 10, 20, 45, 90, 120, 180, 240, 300];
  static const _most = 3;

  String? _course;
  bool _saving = false;

  /// What was changed and not saved yet, by course.
  final _edits = <String, List<int>>{};

  Future<void> _pick(String code, List<int> own, {int? instead}) async {
    final picked = await showEwuPicker<int>(
      context,
      title: 'Remind me before class',
      selected: instead,
      options: [
        for (final m in _choices)
          if (m == instead || !own.contains(m)) EwuOption(m, '${reminderText(m)} before'),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() => _edits[code] = {...own.where((m) => m != instead), picked}.toList()..sort((a, b) => b.compareTo(a)));
  }

  Future<void> _save() async {
    final profile = ref.read(userProfileProvider).value;
    if (profile == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).updateProfile(profile.copyWith(reminderSettings: {
            ...profile.reminderSettings,
            for (final e in _edits.entries)
              e.key: {...usualReminders, ...e.value}.toList()..sort((a, b) => b.compareTo(a)),
          }));
      if (!mounted) return;
      setState(_edits.clear);
      showAppSnackBar(context, 'Reminders saved');
    } catch (e) {
      if (mounted) showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final loaded = ref.watch(reminderCoursesProvider);
    final profile = ref.watch(userProfileProvider).value;
    final Widget body;
    if (loaded.hasError) {
      body = EwuEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load your courses',
        subtitle: AuthErrorUtils.getFriendlyMessage(loaded.error!),
        actionLabel: 'Try again',
        onAction: () => ref.invalidate(reminderCoursesProvider),
      );
    } else if (!loaded.hasValue || profile == null) {
      body = const EwuLoading();
    } else if (loaded.requireValue.isEmpty) {
      body = const EwuEmptyState(
        icon: Icons.notifications_none_rounded,
        title: 'No courses this semester',
        subtitle: 'Add your courses first. Every class then gets reminders 60, 30 and 15 minutes before.',
      );
    } else {
      final courses = loaded.requireValue;
      final course = courses.where((e) => e.code == _course).firstOrNull ?? courses.first;
      final code = course.code;
      final own = _edits[code] ?? ownReminders(profile.reminderSettings[code]);
      final all = {...own, ...usualReminders}.toList()..sort((a, b) => b.compareTo(a));
      final start = course.start;
      body = SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
                children: [
                  EwuCoursePicker(
                    codes: [for (final e in courses) e.code],
                    selected: code,
                    onSelected: (v) => setState(() => _course = v),
                  ),
                  const SizedBox(height: EwuSpace.md),
                  Text(course.name.isEmpty ? code : course.name, style: EwuText.title(c.textPrimary)),
                  Text('${all.length} reminders before class', style: EwuText.body(c.textSecondary)),
                  const SizedBox(height: EwuSpace.sm),
                  EwuGroup(
                    children: [
                      for (final m in usualReminders)
                        EwuRow(icon: Icons.lock_outline_rounded, title: '${reminderText(m)} before', subtitle: 'Always on'),
                      for (final m in own)
                        EwuRow(
                          icon: Icons.notifications_active_outlined,
                          iconColor: c.accent,
                          title: '${reminderText(m)} before',
                          subtitle: 'Your own time',
                          onTap: () => _pick(code, own, instead: m),
                          trailing: IconButton(
                            tooltip: 'Remove ${reminderText(m)}',
                            icon: Icon(Icons.close_rounded, size: 20, color: c.textSecondary),
                            onPressed: () => setState(() => _edits[code] = [...own]..remove(m)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: EwuSpace.sm),
                  if (own.length < _most)
                    Material(
                      color: c.accentTint,
                      borderRadius: BorderRadius.circular(EwuRadius.control),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _pick(code, own),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_rounded, size: 20, color: c.accent),
                              const SizedBox(width: EwuSpace.xs),
                              Text('Add another time', style: EwuText.label(c.accent)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: EwuSpace.sm),
                  EwuSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (start != null) ...[
                          Text('For your ${reminderClock(start, 0)} class', style: EwuText.headline(c.textPrimary)),
                          const SizedBox(height: EwuSpace.xxs),
                          Text(all.map((m) => reminderClock(start, m)).join('   '),
                              style: EwuText.body(c.accent, weight: FontWeight.w500)),
                          const SizedBox(height: EwuSpace.xs),
                        ],
                        Text(
                          'This is for your first class of the day. After another class we skip times that fall into it, '
                          'and with no real break you get one reminder, 5 minutes before.',
                          style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xs),
              child: SizedBox(
                width: double.infinity,
                child: EwuPillButton(
                  label: _edits.length > 1 ? 'Save for ${_edits.length} courses' : 'Save for this course',
                  height: 52,
                  isLoading: _saving,
                  onPressed: _saving || _edits.isEmpty ? null : _save,
                ),
              ),
            ),
            if (own.isNotEmpty)
              TextButton(
                onPressed: () => setState(() => _edits[code] = []),
                child: const Text('Back to the usual times'),
              ),
            const SizedBox(height: EwuSpace.xs),
          ],
        ),
      );
    }
    return FullGradientScaffold(appBar: const EWUmateAppBar(title: 'Class reminders', showBack: true), body: body);
  }
}

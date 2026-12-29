import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../core/models/task.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/repositories/task_repository.dart';
import '../../../core/services/telemetry_service.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../../core/utils/refresh_utils.dart';
import 'widgets/add_task_bottom_sheet.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../core/theme/ewu_tokens.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  String _selectedCategory = 'All';
  final List<String> _categories = ['All', 'Quiz', 'Lab', 'Assignment', 'Project'];
  final Set<String> _animatingTaskIds = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    // No polling: the task list watches the local database, and queued edits are
    // sent by the sync engine (on reconnect, resume and after each write).

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.tasksKey,
          steps: OnboardingSteps.tasks,
        );
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openTaskModal({Task? existingTask}) => showTaskSheet(context, task: existingTask);

  bool _matchesCategory(Task task, String category) {
    if (category == 'All') return true;
    final type = task.type?.toLowerCase() ?? '';
    final title = task.title.toLowerCase();
    final catLower = category.toLowerCase();

    if (catLower == 'quiz') {
      return type.contains('quiz') || title.contains('quiz');
    } else if (catLower == 'lab') {
      return type.contains('lab') || title.contains('lab');
    } else if (catLower == 'assignment') {
      return type.contains('assignment') || type.contains('paper') || title.contains('assignment');
    } else if (catLower == 'project') {
      return type.contains('project') || title.contains('project');
    }
    return type.contains(catLower) || title.contains(catLower);
  }

  Future<void> _toggleTask(Task task) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    setState(() {
      _animatingTaskIds.add(task.id);
    });

    try {
      final newStatus = !task.isCompleted;
      await ref.read(taskRepositoryProvider).updateTaskStatus(user.id, task.id, newStatus);
      TelemetryService.trackEvent(newStatus ? 'task_completed' : 'task_reopened');
      if (mounted) ref.invalidate(allTasksStreamProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthErrorUtils.getFriendlyMessage(e))),
        );
      }
    } finally {
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            setState(() {
              _animatingTaskIds.remove(task.id);
            });
          }
        });
      }
    }
  }

  Map<String, List<Task>> _groupUpcomingTasks(List<Task> tasks) {
    final now = DateTime.now();
    final startOfThisWeek = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday % 7));
    final endOfThisWeek = startOfThisWeek.add(const Duration(days: 7));
    final endOfNextWeek = endOfThisWeek.add(const Duration(days: 7));

    final thisWeek = <Task>[];
    final nextWeek = <Task>[];
    final later = <Task>[];

    for (final task in tasks) {
      if (task.dueDate == null) {
        later.add(task);
      } else {
        final due = task.dueDate!.toLocal();
        if (due.isBefore(endOfThisWeek)) {
          thisWeek.add(task);
        } else if (due.isBefore(endOfNextWeek)) {
          nextWeek.add(task);
        } else {
          later.add(task);
        }
      }
    }

    final result = <String, List<Task>>{};
    if (thisWeek.isNotEmpty) result['This week'] = thisWeek;
    if (nextWeek.isNotEmpty) result['Next week'] = nextWeek;
    if (later.isNotEmpty) result['Later'] = later;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final tasksAsync = ref.watch(allTasksStreamProvider);

    return FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: "My Tasks",
        showMenu: true,
        actions: [
          IconButton(
            tooltip: 'Add a task',
            onPressed: () => _openTaskModal(),
            icon: Icon(Icons.add_rounded, color: colors.accent, size: 26),
          ),
          const SizedBox(width: EwuSpace.xxs),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: colors.borderSubtle,
                  width: 1,
                ),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              indicatorColor: colors.primaryCyan,
              labelColor: colors.primaryCyan,
              unselectedLabelColor: colors.textSecondary,
              labelStyle: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
              unselectedLabelStyle: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
              tabs: const [
                Tab(text: "Upcoming"),
                Tab(text: "Overdue"),
                Tab(text: "Completed"),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          const SizedBox(height: 14),
          _buildCategoryFilterRow(colors),
          const SizedBox(height: 8),
          Expanded(
            child: tasksAsync.when(
              data: (allTasks) {
                final now = DateTime.now();
                final filteredAll = allTasks.where((t) => _matchesCategory(t, _selectedCategory)).toList();

                final upcomingTasks = <Task>[];
                final overdueTasks = <Task>[];
                final completedTasks = <Task>[];

                for (final task in filteredAll) {
                  if (task.isCompleted) {
                    completedTasks.add(task);
                  } else {
                    if (task.dueDate == null) {
                      upcomingTasks.add(task);
                    } else if (task.dueDate!.isBefore(now)) {
                      overdueTasks.add(task);
                    } else {
                      upcomingTasks.add(task);
                    }
                  }
                }

                return TabBarView(
                  controller: _tabController,
                  children: [
                    _buildUpcomingTab(upcomingTasks),
                    _buildFlatTab("Overdue", overdueTasks, isOverdue: true),
                    _buildFlatTab("Completed", completedTasks, isCompleted: true),
                  ],
                );
              },
              loading: () => const EwuLoading(),
              error: (err, stack) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Text(
                    AuthErrorUtils.getFriendlyMessage(err),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.sora(color: colors.accentAlert),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilterRow(EwuColors colors) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = _selectedCategory == cat;
          return GestureDetector(
            onTap: () => setState(() => _selectedCategory = cat),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? colors.accent : colors.surfaceRaised,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: Text(
                  cat,
                  style: GoogleFonts.inter(
                    color: isSelected ? colors.onAccent : colors.textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGroupHeader(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(EwuSpace.xxs, EwuSpace.sm, EwuSpace.xxs, EwuSpace.sm),
        child: Text(title, style: EwuText.headline(context.ewuColors.textPrimary)),
      );

  Widget _buildUpcomingTab(List<Task> tasks) {
    return EwuRefresh(
      onRefresh: () async {
        ref.invalidate(allTasksStreamProvider);
        await RefreshUtils.syncNow(ref);
      },
      child: tasks.isEmpty
          ? _buildEmptyState('Nothing left to do')
          : Builder(
              builder: (context) {
                final groups = _groupUpcomingTasks(tasks);
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  children: [
                    for (final entry in groups.entries) ...[
                      _buildGroupHeader(entry.key),
                      for (final task in entry.value)
                        _buildTaskCard(task, isOverdue: false, isCompleted: false),
                    ],
                    const SizedBox(height: 80),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildFlatTab(String type, List<Task> tasks, {bool isOverdue = false, bool isCompleted = false}) {
    return EwuRefresh(
      onRefresh: () async {
        ref.invalidate(allTasksStreamProvider);
        await RefreshUtils.syncNow(ref);
      },
      child: tasks.isEmpty
          ? _buildEmptyState("No $type tasks found")
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                const SizedBox(height: EwuSpace.xs),
                for (final task in tasks)
                  _buildTaskCard(task, isOverdue: isOverdue, isCompleted: isCompleted),
                const SizedBox(height: 80),
              ],
            ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: EwuEmptyState(
        icon: Icons.task_alt_rounded,
        title: message,
        subtitle: 'Add a quiz, lab or assignment and we remind you the day before.',
        ctaLabel: 'Add a task',
        onCtaPressed: () => _openTaskModal(),
      ),
    );
  }

  Widget _buildTaskCard(Task task, {required bool isOverdue, required bool isCompleted}) {
    final colors = context.ewuColors;
    String dateSubtitle = "No due date";
    if (task.dueDate != null) {
      dateSubtitle = DateFormat('EEE d MMM, h:mm a').format(task.dueDate!.toLocal());
    }

    final isAnimating = _animatingTaskIds.contains(task.id);
    final kind = _kindOf(task.type, task.title);

    return EwuSurfaceCard(
      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
      padding: const EdgeInsets.fromLTRB(4, 6, 0, 6),
      onTap: () => _openTaskModal(existingTask: task),
      child: Row(
              children: [
                AnimatedScale(
                  scale: isAnimating ? 1.25 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  child: IconButton(
                    tooltip: task.isCompleted ? 'Mark as not done' : 'Mark as done',
                    onPressed: () => _toggleTask(task),
                    icon: Icon(
                      task.isCompleted ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      color: task.isCompleted ? colors.accent : colors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: EwuText.body(
                          task.isCompleted ? colors.textMuted : colors.textPrimary,
                          weight: FontWeight.w600,
                        ).copyWith(
                          height: 1.3,
                          decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (task.courseCode?.isNotEmpty ?? false) task.courseCode!,
                          if (kind != null) kind,
                          dateSubtitle,
                        ].join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: EwuText.label(
                          isOverdue ? colors.error : colors.textSecondary,
                          weight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                // 3-dots popup menu
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: colors.textTertiary,
                    size: 20,
                  ),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded, size: 16, color: colors.textSecondary),
                          const SizedBox(width: 10),
                          Text('Edit', style: GoogleFonts.inter(color: colors.textPrimary, fontSize: 13)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, size: 16, color: colors.accentAlert),
                          const SizedBox(width: 10),
                          Text('Delete', style: GoogleFonts.inter(color: colors.accentAlert, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                  onSelected: (value) async {
                    if (value == 'edit') {
                      _openTaskModal(existingTask: task);
                    } else if (value == 'delete') {
                      final user = ref.read(currentUserProvider);
                      if (user != null) {
                        try {
                          await ref.read(taskRepositoryProvider).deleteTask(user.id, task.id);
                          if (mounted) ref.invalidate(allTasksStreamProvider);
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(AuthErrorUtils.getFriendlyMessage(e))),
                            );
                          }
                        }
                      }
                    }
                  },
                ),
              ],
            ),
    );
  }

  /// Quiz, lab, exam...: only said when the title does not say it already.
  String? _kindOf(String? type, String title) {
    final t = (type ?? '').toLowerCase();
    final kind = switch (t) {
      _ when t.contains('quiz') => 'quiz',
      _ when t.contains('lab') => 'lab',
      _ when t.contains('assignment') || t.contains('paper') => 'assignment',
      _ when t.contains('project') => 'project',
      _ when t.contains('exam') => 'exam',
      '' => null,
      _ => t,
    };
    return kind == null || title.toLowerCase().contains(kind) ? null : kind;
  }
}

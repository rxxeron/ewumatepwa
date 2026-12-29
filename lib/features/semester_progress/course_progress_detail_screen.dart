import 'package:flutter/material.dart';
import '../../core/widgets/app_feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/repositories/profile_repository.dart';
import '../../core/theme/ewu_theme_extension.dart';
import '../../core/utils/error_utils.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/widgets/ewumate_app_bar.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/primitives/ewu_group.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';
import 'controllers/course_marks_controller.dart';
import 'services/attendance_calendar_service.dart';
import 'widgets/attendance_sessions_tab.dart';
import 'widgets/detail/course_marks_input_tab.dart';
import 'widgets/detail/course_outline_setup_tab.dart';

class CourseProgressDetailScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> courseData;
  final String semesterCode;

  const CourseProgressDetailScreen({
    super.key,
    required this.courseData,
    required this.semesterCode,
  });

  @override
  ConsumerState<CourseProgressDetailScreen> createState() =>
      _CourseProgressDetailScreenState();
}

class _CourseProgressDetailScreenState
    extends ConsumerState<CourseProgressDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late CourseMarksController _marksController;

  bool _isSaving = false;
  bool _isLoadingAttendance = true;
  String _attendanceError = '';

  List<AttendanceSession> _generatedClassSessions = [];
  Map<String, String> _markedDates = {};
  Map<String, String> _dateTypes = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_handleTabChange);

    _marksController = CourseMarksController(
      initialData: widget.courseData,
      semesterCode: widget.semesterCode,
      onStateChanged: () {
        if (mounted) setState(() {});
      },
    );

    final extra = widget.courseData['marks_data'] ?? {};
    final attendance = extra['attendance'] ?? {};
    final datesRaw = attendance['dates'] ?? {};
    final typesRaw = attendance['types'] ?? {};
    _markedDates = Map<String, String>.from(datesRaw);
    _dateTypes = Map<String, String>.from(typesRaw);
    _saved = _typed;

    _loadAttendanceCalendar();
  }

  /// What was on the page when it was opened or last saved.
  late String _saved;
  bool _marksChanged = false;
  String get _typed => _marksController.typed;
  bool get _unsaved => _marksChanged || _typed != _saved;

  Future<void> _askBeforeLeaving() async {
    final c = context.ewuColors;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xl, EwuSpace.lg, EwuSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Save your changes?', style: EwuText.title(c.textPrimary)),
              const SizedBox(height: EwuSpace.lg),
              EwuPillButton(label: 'Save', height: 52, onPressed: () => Navigator.pop(sheet, 'save')),
              const SizedBox(height: EwuSpace.sm),
              EwuPillButton(
                label: 'Leave without saving',
                height: 52,
                variant: EwuButtonVariant.secondary,
                onPressed: () => Navigator.pop(sheet, 'leave'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'save' && !await _saveData()) return;
    if (mounted) Navigator.of(context).pop();
  }

  void _handleTabChange() {
    setState(() {});
    if (_tabController.index == 1 && _generatedClassSessions.isEmpty && !_isLoadingAttendance) {
      _loadAttendanceCalendar();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _marksController.dispose();
    super.dispose();
  }

  Future<void> _loadAttendanceCalendar() async {
    setState(() {
      _isLoadingAttendance = true;
      _attendanceError = '';
    });

    try {
      final profile = ref.read(userProfileProvider).value;
      final courseCode = (widget.courseData['course_code'] ?? '').toString();

      final result = await AttendanceCalendarService.generateSessions(
        courseCode: courseCode,
        semesterCode: widget.semesterCode,
        userTrack: profile?.track,
        existingMarksData: widget.courseData['marks_data'] ?? {},
      );

      if (mounted) {
        setState(() {
          _generatedClassSessions = result.sessions;
          _markedDates = result.markedDates;
          _dateTypes = result.dateTypes;
          _isLoadingAttendance = false;
        });

        // Silent auto-save if newly discovered session types changed (never save an empty map which could clobber server data)
        if (result.typesChanged && _markedDates.isNotEmpty) {
          _marksController.saveMarks(
            ref: ref,
            markedDates: _markedDates,
            dateTypes: _dateTypes,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _attendanceError = e.toString();
          _isLoadingAttendance = false;
        });
      }
    }
  }

  /// True when everything was saved.
  Future<bool> _saveData() async {
    setState(() => _isSaving = true);
    try {
      await _marksController.saveMarks(
        ref: ref,
        markedDates: _markedDates,
        dateTypes: _dateTypes,
      );
      if (mounted) {
        _saved = _typed;
        _marksChanged = false;
        showAppSnackBar(context, 'Saved', kind: AppSnackKind.success);
      }
      return true;
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
      }
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _addCustomClassDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 120)),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );

    if (picked != null) {
      if (!mounted) return;
      final type = await showModalBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(EwuSpace.xs, EwuSpace.xl, EwuSpace.xs, EwuSpace.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, EwuSpace.xs),
                  child: Text('What was the makeup class?', style: EwuText.title(context.ewuColors.textPrimary)),
                ),
                for (final t in const ['Theory', 'Lab'])
                  EwuRow(title: t, onTap: () => Navigator.pop(sheet, t), trailing: EwuRow.chevron(context)),
              ],
            ),
          ),
        ),
      );

      if (type != null && mounted) {
        setState(() {
          _generatedClassSessions.insert(0, AttendanceSession(picked, type));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final code = '${widget.courseData['course_code'] ?? 'Course'}';
    final name = '${widget.courseData['course_name'] ?? ''}'.trim();
    final section = '${widget.courseData['section'] ?? ''}'.trim();
    final hasName = name.isNotEmpty && name.toLowerCase() != 'course' && name.toUpperCase() != code.toUpperCase();

    return EwuBack(
      onBack: _unsaved ? _askBeforeLeaving : null,
      child: FullGradientScaffold(
        appBar: EWUmateAppBar(title: code, showBack: true),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasName || section.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasName)
                        Text(name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: EwuText.display(c.textPrimary).copyWith(fontSize: 24)),
                      if (section.isNotEmpty) Text('Section $section', style: EwuText.body(c.textSecondary)),
                    ],
                  ),
                ),
              TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                tabs: const [Tab(text: 'Marks'), Tab(text: 'Attendance'), Tab(text: 'Setup')],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    CourseMarksInputTab(
                      marksController: _marksController,
                      onMarksChanged: () => setState(() {}),
                      onOpenSetup: () => _tabController.animateTo(2),
                    ),
                    AttendanceSessionsTab(
                      isLoading: _isLoadingAttendance,
                      errorMessage: _attendanceError,
                      sessions: _generatedClassSessions,
                      markedDates: _markedDates,
                      onRetry: _loadAttendanceCalendar,
                      onAddMakeup: _addCustomClassDate,
                      onStatusChanged: (sessionKey, newStatus) => setState(() {
                        _marksChanged = true;
                        final day = sessionKey.split('_').first;
                        if (newStatus == null) {
                          _markedDates.remove(sessionKey);
                          _markedDates.remove(day);
                        } else {
                          _markedDates[sessionKey] = newStatus;
                          _markedDates[day] = newStatus;
                        }
                      }),
                    ),
                    CourseOutlineSetupTab(
                      marksController: _marksController,
                      onStrategyChanged: (val) => setState(() => _marksController.quizStrategy = val),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
                child: EwuPillButton(
                  label: _tabController.index == 0 ? 'Save marks' : 'Save',
                  height: 52,
                  isLoading: _isSaving,
                  onPressed: _isSaving || !_unsaved ? null : _saveData,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

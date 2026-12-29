import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/providers/academic_providers.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/course_utils.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_chips.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_picker.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_stats.dart';
import '../../../core/widgets/primitives/ewu_upload.dart';
import '../data/faculty_assignment_repository.dart';
import 'faculty_assignment/my_faculty_reports_screen.dart';
import 'faculty_assignment/widgets/proof_preview_dialog.dart';

class FacultyAssignmentScreen extends ConsumerStatefulWidget {
  final String? initialCourseCode;
  final String? initialSection;

  const FacultyAssignmentScreen({
    super.key,
    this.initialCourseCode,
    this.initialSection,
  });

  @override
  ConsumerState<FacultyAssignmentScreen> createState() => _FacultyAssignmentScreenState();
}

class _FacultyAssignmentScreenState extends ConsumerState<FacultyAssignmentScreen> {
  int _currentStep = 0; // 0: who teaches, 1: the proof

  // Semester State
  String _selectedSemester = _compact(termOn(DateTime.now()));
  late List<String> _availableSemesters = [_selectedSemester];

  /// "Fall2026", the form this screen's lists use.
  static String _compact(String semester) => semesterLabel(semester).replaceAll(' ', '');

  // Master Data
  List<Map<String, dynamic>> _facultyMaster = [];
  List<Map<String, dynamic>> _enrolledCourses = [];
  List<String> _availableCourseCodes = [];
  Map<String, List<String>> _courseSectionsMap = {};

  // Builder State
  String? _selectedCourseCode;
  String? _selectedSectionNumber;
  String _selectedSessionType = 'Theory'; // 'Theory' or 'Lab'
  Map<String, dynamic>? _selectedFaculty;

  // Staged Assignments List
  final List<FacultyAssignmentItem> _addedAssignments = [];

  // Step 2: Proof
  Uint8List? _proofBytes;
  String? _proofFileName;
  static const _maxProof = 10 * 1024 * 1024;

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    try {
      final repo = ref.read(facultyAssignmentRepositoryProvider);

      try {
        final current = await ref.read(currentSemesterCodeProvider.future);
        if (current != null) _selectedSemester = _compact(current);
      } catch (e) {
        debugPrint('[FacultyAssignment] Current semester unavailable: $e');
      }

      // 1. Faculty master list
      final facList = await repo.fetchFacultyMasterList();

      // 2. Recent semesters (the selected one always listed)
      try {
        final fetchedSems = await repo.recentSemesters();
        if (fetchedSems.isNotEmpty) {
          if (!fetchedSems.contains(_selectedSemester)) fetchedSems.insert(0, _selectedSemester);
          _availableSemesters = fetchedSems.toSet().toList();
        }
      } catch (e) {
        debugPrint('[FacultyAssignment] Using default semester list: $e');
      }

      await _loadDataForSemester(_selectedSemester, facList: facList);

      // If initial arguments were passed, pre-fill them
      if (widget.initialCourseCode != null) {
        _selectedCourseCode = widget.initialCourseCode!.toUpperCase();
        if (widget.initialSection != null) {
          _selectedSectionNumber = widget.initialSection!;
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadDataForSemester(String semesterCode, {List<Map<String, dynamic>>? facList}) async {
    final data = await ref.read(facultyAssignmentRepositoryProvider).semesterCourses(semesterCode);
    final enrolled = data.enrolled;
    final sectionsMap = data.sections;
    final courseCodes = sectionsMap.keys.toList()..sort();

    if (mounted) {
      setState(() {
        if (facList != null) _facultyMaster = facList;
        _enrolledCourses = enrolled;
        _availableCourseCodes = courseCodes;
        _courseSectionsMap = sectionsMap;
        _isLoading = false;
      });
    }
  }

  Future<void> _onSemesterChanged(String newSem) async {
    setState(() {
      _selectedSemester = newSem;
      _isLoading = true;
      // Sections differ from semester to semester.
      _selectedSectionNumber = null;
    });
    await _loadDataForSemester(newSem);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// A new course starts with its theory class; only the last one's lab stays picked.
  void _setCourse(String code, String? section) => setState(() {
        _selectedCourseCode = code;
        _selectedSectionNumber = section;
        _selectedSessionType = 'Theory';
      });

  Future<void> _pickCourse() async {
    final code = await showEwuPicker<String>(
      context,
      title: 'Course',
      hint: 'Code or name',
      selected: _selectedCourseCode,
      options: [for (final c in _availableCourseCodes) EwuOption(c, c, subtitle: CourseUtils.getCourseTitle(c))],
    );
    if (code != null && mounted) _setCourse(code, null);
  }

  Future<void> _pickTeacher() async {
    final teacher = await showEwuPicker<Map<String, dynamic>>(
      context,
      title: 'Teacher',
      hint: 'Name or initials',
      selected: _selectedFaculty,
      options: [
        for (final f in _facultyMaster)
          if ('${f['short_name'] ?? ''}'.trim().isNotEmpty)
            EwuOption(f, '${f['full_name'] ?? f['short_name']}',
                subtitle: ['${f['short_name']}', '${f['designation_name'] ?? ''}'].where((s) => s.isNotEmpty).join(', ')),
      ],
    );
    if (teacher != null && mounted) setState(() => _selectedFaculty = teacher);
  }

  void _addAssignment() {
    final code = _selectedCourseCode!.trim().toUpperCase(), section = _selectedSectionNumber!.trim();
    final teacher = _selectedFaculty!;
    if (_addedAssignments.any((e) =>
        e.courseCode == code && e.sectionNumber == section && e.sessionType == _selectedSessionType)) {
      return _say('$code section $section, ${_selectedSessionType.toLowerCase()} is already in your list.');
    }
    HapticFeedback.lightImpact();
    setState(() {
      _addedAssignments.add(FacultyAssignmentItem(
        courseCode: code,
        sectionNumber: section,
        sessionType: _selectedSessionType,
        facultyInitial: '${teacher['short_name'] ?? ''}'.toUpperCase(),
        facultyFullName: teacher['full_name']?.toString(),
        facultyDesignation: teacher['designation_name']?.toString(),
      ));
      // Ready for the lab of the same section, often with another teacher.
      _selectedSessionType = _selectedSessionType == 'Theory' ? 'Lab' : 'Theory';
      _selectedFaculty = null;
    });
  }

  void _setProof(Uint8List bytes, String name) {
    if (bytes.length > _maxProof) return _say('That file is ${fileSize(bytes.length)}. The limit is 10 MB.');
    setState(() {
      _proofBytes = bytes;
      _proofFileName = name;
    });
  }

  Future<void> _pickProofFile() async {
    HapticFeedback.lightImpact();
    try {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf']);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (mounted) _setProof(bytes, file.name);
      return;
    } catch (e) {
      debugPrint('[FilePicker] error: $e, falling back to ImagePicker');
    }
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (mounted) _setProof(bytes, image.name);
    } catch (e) {
      if (mounted) _say('Could not open that file. Try another one.');
    }
  }

  Future<void> _submitAssignment() async {
    setState(() => _isSubmitting = true);
    try {
      await ref.read(facultyAssignmentRepositoryProvider).submitMultiAssignments(
            semester: _selectedSemester,
            items: _addedAssignments,
            screenshotBytes: _proofBytes!,
            fileName: _proofFileName ?? 'routine_proof.jpg',
          );
      if (!mounted) return;
      ref.invalidate(myFacultyReportsProvider);
      HapticFeedback.mediumImpact();
      setState(() => _sent = true);
    } catch (e) {
      if (mounted) _say(AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _openReports() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyFacultyReportsScreen()));

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const FullGradientScaffold(
          appBar: EWUmateAppBar(title: 'Faculty Assignment', showBack: true), body: EwuLoading());
    }
    if (_sent) {
      return EwuFormPage(
        title: 'Faculty Assignment',
        bottom: [
          EwuPillButton(label: 'See my reports', height: 52, onPressed: _openReports),
          const SizedBox(height: EwuSpace.sm),
          EwuPillButton(
              label: 'Done', height: 52, variant: EwuButtonVariant.secondary, onPressed: () => Navigator.of(context).maybePop()),
        ],
        children: const [
          SizedBox(height: 60),
          EwuEmptyState(
            icon: Icons.mark_email_read_outlined,
            title: 'Sent, thank you',
            subtitle: 'We check your proof. Then everyone in the section sees the teacher.',
          ),
        ],
      );
    }
    return EwuBack(
      onBack: _currentStep == 0 ? null : () => setState(() => _currentStep = 0),
      child: _currentStep == 0 ? _teacherPage(context) : _proofPage(context),
    );
  }

  Widget _teacherPage(BuildContext context) {
    final c = context.ewuColors;
    final sections = _courseSectionsMap[_selectedCourseCode] ?? const <String>[];
    final section = _selectedSectionNumber;
    final ready = _selectedCourseCode != null && section != null && _selectedFaculty != null;
    final mine = '$_selectedCourseCode|$section';
    return EwuFormPage(
      title: 'Faculty Assignment',
      actions: [
        IconButton(
          tooltip: 'My reports',
          icon: Icon(Icons.history_rounded, color: c.textPrimary),
          onPressed: _openReports,
        ),
      ],
      bottom: [
        EwuPillButton(
          label: 'Next: add proof',
          height: 52,
          onPressed: _addedAssignments.isEmpty ? null : () => setState(() => _currentStep = 1),
        ),
      ],
      children: [
        const EwuSteps(step: 1, of: 2),
        const SizedBox(height: EwuSpace.lg),
        Text('Who is teaching?', style: EwuText.display(c.textPrimary)),
        const SizedBox(height: EwuSpace.xs),
        Text('Add sections whose teacher shows as not announced. We check your proof, then everyone sees it.',
            style: EwuText.body(c.textSecondary)),
        const SizedBox(height: EwuSpace.md),
        if (_enrolledCourses.isNotEmpty) ...[
          EwuChips<String>(
            padding: EdgeInsets.zero,
            items: {for (final e in _enrolledCourses) '${e['course_code']}|${e['section']}': '${e['course_code']}'},
            selected: mine,
            onSelected: (v) => _setCourse(v.split('|').first, v.split('|').last),
          ),
          const SizedBox(height: EwuSpace.sm),
        ],
        EwuFieldCard(
          children: [
            EwuSelect<String>(
              label: 'Semester',
              icon: Icons.event_outlined,
              value: _selectedSemester,
              items: {for (final s in _availableSemesters) s: semesterLabel(s)},
              onChanged: _onSemesterChanged,
            ),
            EwuFieldPair(
              EwuTapField(
                label: 'Course',
                icon: Icons.search_rounded,
                value: _selectedCourseCode,
                hint: 'Find it',
                onTap: _pickCourse,
              ),
              EwuSelect<String>(
                label: 'Section',
                hint: 'Choose',
                value: section,
                items: {
                  if (section != null && !sections.contains(section)) section: section,
                  for (final s in sections) s: s,
                },
                onChanged: _selectedCourseCode == null ? null : (v) => setState(() => _selectedSectionNumber = v),
              ),
            ),
            EwuSegments<String>(
              items: const {'Theory': 'Theory', 'Lab': 'Lab'},
              selected: _selectedSessionType,
              onSelected: (v) => setState(() => _selectedSessionType = v),
            ),
            const SizedBox(height: EwuSpace.md),
            EwuTapField(
              label: 'Teacher',
              icon: Icons.person_outline_rounded,
              trailing: Icons.chevron_right_rounded,
              value: _selectedFaculty == null ? null : '${_selectedFaculty!['short_name']}, ${_selectedFaculty!['full_name']}',
              hint: 'Find the teacher',
              onTap: _pickTeacher,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: EwuSpace.md),
              child: EwuPillButton(
                label: 'Add to list',
                icon: Icons.add_rounded,
                height: 48,
                variant: ready ? EwuButtonVariant.primary : EwuButtonVariant.secondary,
                onPressed: ready ? _addAssignment : null,
              ),
            ),
          ],
        ),
        if (_addedAssignments.isNotEmpty) ...[
          const EwuHeading('Your list'),
          EwuGroup(
            children: [
              for (final a in _addedAssignments)
                FacultyReportRow(
                  a,
                  trailing: IconButton(
                    tooltip: 'Remove ${a.courseCode}',
                    icon: Icon(Icons.close_rounded, size: 20, color: c.textSecondary),
                    onPressed: () => setState(() => _addedAssignments.remove(a)),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _proofPage(BuildContext context) {
    final c = context.ewuColors;
    final bytes = _proofBytes, name = _proofFileName ?? '';
    final pdf = name.toLowerCase().endsWith('.pdf');
    return EwuFormPage(
      title: 'Faculty Assignment',
      onBack: () => setState(() => _currentStep = 0),
      bottom: [
        EwuPillButton(
          label: 'Send for checking',
          height: 52,
          isLoading: _isSubmitting,
          onPressed: bytes == null || _isSubmitting ? null : _submitAssignment,
        ),
        const SizedBox(height: EwuSpace.sm),
        EwuPillButton(
          label: 'Back',
          height: 52,
          variant: EwuButtonVariant.secondary,
          onPressed: _isSubmitting ? null : () => setState(() => _currentStep = 0),
        ),
      ],
      children: [
        const EwuSteps(step: 2, of: 2),
        const SizedBox(height: EwuSpace.lg),
        Text('Show us the notice', style: EwuText.display(c.textPrimary)),
        const SizedBox(height: EwuSpace.xs),
        Text('A screenshot of your portal schedule or the department\u2019s notice works best.',
            style: EwuText.body(c.textSecondary)),
        const SizedBox(height: EwuSpace.md),
        if (bytes == null)
          EwuUploadBox(
            icon: Icons.add_a_photo_outlined,
            title: 'Add a screenshot',
            subtitle: 'JPG, PNG or PDF, up to 10 MB',
            height: 200,
            onTap: _pickProofFile,
          )
        else
          EwuFileCard(
            name: name,
            size: bytes.length,
            onTap: pdf ? null : () => showProofPreview(context, bytes),
            onRemove: _isSubmitting
                ? null
                : () => setState(() {
                      _proofBytes = null;
                      _proofFileName = null;
                    }),
            child: pdf
                ? null
                : ClipRRect(
                    borderRadius: BorderRadius.circular(EwuRadius.control),
                    child: Image.memory(bytes, height: 180, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                  ),
          ),
        const SizedBox(height: EwuSpace.md),
        EwuGroup(children: [for (final a in _addedAssignments) FacultyReportRow(a)]),
      ],
    );
  }
}

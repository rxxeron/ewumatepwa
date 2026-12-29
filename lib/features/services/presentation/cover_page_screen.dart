import 'package:ewumate/core/utils/normalize.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/core/providers/supabase_provider.dart';
import 'package:ewumate/core/repositories/academic_data_repository.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/pdf_saver.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_stats.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/services/telemetry_service.dart';
import 'cover_members_card.dart';
import '../../../core/widgets/ewu_campus.dart';


class CoverPageScreen extends ConsumerStatefulWidget {
  const CoverPageScreen({super.key});

  @override
  ConsumerState<CoverPageScreen> createState() => _CoverPageScreenState();
}

class _CoverPageScreenState extends ConsumerState<CoverPageScreen> {
  final _formKey = GlobalKey<FormState>();
  
  String _selectedTemplate = 'assignment';
  String _topic = '';
  String _headerDept = 'Department of CSE';
  String _groupNo = '';
  String _labNo = '';
  String _semester = ''; // New state for editable semester
  
  // Course Info
  String _courseTitle = '';
  String _courseCode = '';
  String _section = '';
  String _teacherName = '';
  String _teacherDept = '';
  String _designation = 'Lecturer'; // Default to Lecturer
  
  final List<String> _designations = [
    'Lecturer',
    'Senior Lecturer',
    'Assistant Professor',
    'Associate Professor',
    'Professor',
    'Adjunct Faculty',
  ];
  
  // Date overrides (optional)
  String _allocationDate = '';
  String _submissionDate = '';
  
  // Group Students
  String _primaryName = '';
  String _primaryId = '';
  String _primaryProgram = '';
  String _primaryDept = '';
  
  List<Map<String, dynamic>> _enrolledCoursesData = [];
  
  final List<CoverMember> _members = [];

  // Goes up when autofill changes the course fields, so they show the new text.
  int _courseFill = 0;
  
  List<Map<String, dynamic>> _programData = [];
  bool _isLoadingPrograms = true;
  bool _profileInitialized = false;
  bool _isGenerating = false;

  final List<Map<String, String>> _templates = [
    {'value': 'assignment', 'label': 'Assignment'},
    {'value': 'lab_report', 'label': 'Lab Report'},
    {'value': 'physics_lab', 'label': 'Physics Lab'},
    {'value': 'group_project', 'label': 'Group Project'},
    {'value': 'term_paper', 'label': 'Term Paper'},
    {'value': 'mps_assignment', 'label': 'Group Assignment'},
  ];

  List<String> _departments = [];
  bool _isLoadingDepts = true;

  @override
  void initState() {
    super.initState();

    _loadDepartments();
  }

  Future<void> _loadDepartments() async {
    try {
      final academic = ref.read(academicDataRepositoryProvider);
      final data = await academic.programs();

      final programs = List<Map<String, dynamic>>.from(data as List);
      
      final Set<String> uniqueDepts = programs
          .map((e) => e['department_name']?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .map((e) => e.startsWith('Department of') ? e : 'Department of $e')
          .toSet();
      
      if (mounted) {
        setState(() {
          _programData = programs;
          _departments = uniqueDepts.toList()..sort();
          if (_departments.isNotEmpty && !_departments.contains(_headerDept)) {
             _headerDept = _departments.first;
          }
          _isLoadingDepts = false;
          _isLoadingPrograms = false;
        });
      }
      
      // Also load enrolled courses from enrollments table as it's more reliable
      final user = ref.read(currentUserProvider);
      final currentSem = await ref.read(currentSemesterCodeProvider.future);
      if (user != null && currentSem != null) {
        final cleanSem = currentSem.replaceAll(' ', '');
        final enrollRes = await academic.myEnrollments(semesterCode: cleanSem);

        if (mounted) {
          setState(() {
            _enrolledCoursesData = List<Map<String, dynamic>>.from(enrollRes as List);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingDepts = false;
          _isLoadingPrograms = false;
        });
      }
    }
  }

  void _onProgramChanged(String code, [CoverMember? member]) {
    final program = _programData.firstWhere(
      (p) => p['program_code']?.toString().toUpperCase() == code.toUpperCase(),
      orElse: () => {},
    );
    if (program.isEmpty) return;

    final degree = program['name']?.toString() ?? code; // Fallback to code if name missing
    final dept = program['department_name']?.toString() ?? '';
    final formattedDept =
        (dept.isNotEmpty && !dept.startsWith('Department of')) ? 'Department of $dept' : dept;

    setState(() {
      if (member != null) {
        member.program = degree;
        member.dept = formattedDept;
      } else {
        _primaryProgram = degree;
        _primaryDept = formattedDept;
        // Sync header dept with student's dept by default
        if (formattedDept.isNotEmpty) {
          _headerDept = formattedDept;
        }
      }
    });
  }

  /// Most groups share a program, so a new member starts with the lead's.
  void _addMember() {
    if (_members.length >= maxCoverMembers) return;
    setState(() => _members.add(CoverMember(program: _primaryProgram, dept: _primaryDept)));
  }

  void _onTemplateChanged(String template) {
    setState(() => _selectedTemplate = template);
    while (_members.length < minCoverMembers(template)) {
      _addMember();
    }
  }

  void _showProblem(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: context.ewuColors.error,
      ));
  }

  Future<void> _generatePDF(String semester) async {
    if (!_formKey.currentState!.validate()) {
      _showProblem('Please check the fields marked in red.');
      return;
    }
    _formKey.currentState!.save();

    final primaryStudent = {
      'name': _primaryName,
      'id': _primaryId,
      'program': _primaryProgram,
      'dept': _primaryDept,
    };

    final isGroup = groupCoverTemplates.contains(_selectedTemplate);
    final allStudents = [primaryStudent, if (isGroup) ..._members.map((m) => m.toJson())];

    final payload = {
      "template": _selectedTemplate,
      "semester": semester,
      "topic": _topic, // Send exactly what the user entered
      "group_no": isGroup ? _groupNo : '',
      "lab_no": _labNo,
      "header_dept": _headerDept,
      "course_title": _courseTitle,
      "course_code": _courseCode,
      "section": _section,
      "teacher_name": _teacherName,
      "designation": _designation,
      "teacher_dept": _teacherDept.isEmpty ? _headerDept : _teacherDept,
      "allocation_date": _allocationDate,
      "submission_date": _submissionDate.isEmpty ? DateTime.now().toString().split(' ')[0] : _submissionDate,
      "students": allStudents,
    };

    final supabase = ref.read(supabaseClientProvider);
    final String? token = supabase.auth.currentSession?.accessToken;
    
    setState(() => _isGenerating = true);
    try {
      final baseUrl = AppConfig.getAzureFunctionUrl;
      http.Response? response;
      String? networkError;

      for (int attempt = 0; attempt < 2; attempt++) {
        try {
          response = await http.post(
            Uri.parse('$baseUrl/api/generate_pdf'),
            headers: {
              "Content-Type": "application/json",
              if (token != null) "Authorization": "Bearer $token",
            },
            body: jsonEncode(payload),
          ).timeout(const Duration(seconds: 25));
          networkError = null;
          break;
        } on TimeoutException catch (_) {
          networkError = 'The PDF service took too long to answer. Please try again.';
        } on SocketException catch (_) {
          networkError = 'Unable to reach the PDF service. Please verify your internet connection or DNS and try again.';
          if (attempt == 0) {
            await Future.delayed(const Duration(seconds: 1));
          }
        } on http.ClientException catch (_) {
          networkError = 'Network connection error while contacting PDF generator. Please try again.';
          if (attempt == 0) {
            await Future.delayed(const Duration(seconds: 1));
          }
        }
      }

      if (networkError != null) {
        throw networkError;
      }

      if (response != null && response.statusCode == 200) {
        final bytes = response.bodyBytes;
        final fileName = 'EWUmate_${_selectedTemplate}_${DateTime.now().millisecondsSinceEpoch}.pdf';
        TelemetryService.trackEvent(
          'cover_page_generated',
          properties: {
            'template': _selectedTemplate,
            'course_code': _courseCode,
          },
        );
        
        await saveAndOpenPdf(bytes, fileName);
        if (kIsWeb && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cover page downloaded')));
        }
      } else {
        final status = response?.statusCode;
        throw status == 401
            ? 'Your sign-in has expired. Please sign in again.'
            : 'The PDF service could not make this cover page (error $status). Please try again later.';
      }
    } catch (e, st) {
      TelemetryService.recordError(e, st, context: 'cover_page_pdf');
      if (mounted) {
        _showProblem(e is String ? e : 'Could not open the cover page. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  Future<void> _fetchFacultyDetails(String courseCode, String section, String semesterCode) async {
    try {
      final academic = ref.read(academicDataRepositoryProvider);
      final res = await academic.section(semesterCode, courseCode, section);

        // Another course may have been picked while this one was loading.
        bool stale() => !mounted || _courseCode != courseCode || _section != section;
        if (stale()) return;
        setState(() {
          _courseFill++;
          _courseTitle = res?['course_name']?.toString() ?? '';
          _teacherName = res?['faculty_full_name']?.toString() ?? '';
          
          final dbDesignation = res?['faculty_designation']?.toString() ?? '';
          if (dbDesignation.isNotEmpty && !RegExp(r'^\d+$').hasMatch(dbDesignation)) {
            // Find closest match in our predefined list
            final match = _designations.firstWhere(
              (d) => d.toLowerCase() == dbDesignation.toLowerCase(),
              orElse: () => _designation,
            );
            _designation = match;
          } else {
            _designation = 'Lecturer'; // Fallback for numeric IDs like '148'
          }
        });

        // The semester's list may not have the title yet.
        if (_courseTitle.isEmpty) {
          final metaRes = await academic.courseMeta(courseCode);
          final title = metaRes?['name']?.toString() ?? '';
          if (stale()) return;
          if (title.isNotEmpty) {
            setState(() {
              _courseTitle = title;
              _courseFill++;
            });
          }
        }

        // Prompt student to update faculty if marked as TBA or empty
        final currentTeacher = _teacherName.trim().toUpperCase();
        if (currentTeacher.isEmpty || currentTeacher == 'TBA' || currentTeacher == 'NONE') {
          _showTBAAssignDialog(courseCode, section);
        }
    } catch (e) {
      debugPrint('Error fetching semester course details: $e');
    }
  }

  Future<void> _showTBAAssignDialog(String courseCode, String section) async {
    if (!mounted) return;
    final add = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Teacher not announced'),
        content: Text('We do not know who teaches $courseCode section $section yet. '
            'If you do, you can send it with a screenshot and help everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send who teaches')),
        ],
      ),
    );
    if (add != true || !mounted) return;
    context.push('/services/faculty-assignment', extra: {'course_code': courseCode, 'section': section});
  }

  Future<void> _selectDate(bool isSubmission) async {
    final current = DateTime.tryParse(isSubmission ? _submissionDate : _allocationDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final date = DateFormat('yyyy-MM-dd').format(picked);
      if (isSubmission) {
        _submissionDate = date;
      } else {
        _allocationDate = date;
      }
    });
  }

  /// "Add group members" on a cover for one student turns it into a group one.
  void _startGroup() {
    if (groupCoverTemplates.contains(_selectedTemplate)) {
      _addMember();
    } else {
      _onTemplateChanged('mps_assignment');
    }
  }

  String? _day(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? null : DateFormat(d.year == DateTime.now().year ? 'd MMMM' : 'd MMM yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return FullGradientScaffold(
        body: const EwuLoading(),
      );
    }

    final profileAsync = ref.watch(userProfileProvider);
    final currentSemAsync = ref.watch(currentSemesterCodeProvider);

    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'Cover Page', showBack: true),
      body: profileAsync.when(
        loading: () => const EwuLoading(),
        error: (e, st) => EwuEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your details',
          subtitle: AuthErrorUtils.getFriendlyMessage(e),
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(userProfileProvider),
        ),
        data: (profile) {
          if (!_profileInitialized && profile != null && !_isLoadingPrograms) {
            _primaryName = profile.fullName ?? '';
            _primaryId = profile.studentId ?? '';
            
            final pCode = profile.programCode ?? profile.programName ?? '';
            final program = _programData.firstWhere(
              (p) => p['program_code']?.toString().toUpperCase() == pCode.toUpperCase(),
              orElse: () => {},
            );
            
            if (program.isNotEmpty) {
              _primaryProgram = program['name']?.toString() ?? pCode;
              _primaryDept = program['department_name']?.toString() ?? '';
            } else {
              _primaryProgram = profile.programName ?? '';
              _primaryDept = profile.departmentName ?? '';
            }

            if (!_primaryDept.startsWith('Department of') && _primaryDept.isNotEmpty) {
              _primaryDept = 'Department of $_primaryDept';
            }
            
            if (_primaryDept.isNotEmpty) {
              _headerDept = _primaryDept;
            }
            
            _profileInitialized = true;
          }
          
          final allSemestersAsync = ref.watch(semestersProvider);
          final semesterCode = currentSemAsync.value ?? '';

          // Auto-select active semester based on student track if not set yet
          if (_semester.isEmpty) {
            // Check active semester repository cache or current semester state
            final activeSemAsync = ref.watch(academicStateProvider);
            final currentCode = activeSemAsync.value?.currentSemesterCode ?? semesterCode;
            // Left empty until the real semester has loaded, so a guess never sticks.
            if (semesterOrder(currentCode) != null) _semester = semesterLabel(currentCode);
          }

          // Build semester dropdown options
          final List<String> semesterOptions = [];
          allSemestersAsync.whenData((list) {
            for (final item in list) {
              final title = (item is Map ? item['title'] : item.title)?.toString() ?? '';
              if (title.isNotEmpty && !semesterOptions.contains(title)) {
                semesterOptions.add(title);
              }
            }
          });
          if (semesterOptions.isEmpty) {
            semesterOptions.add(semesterLabel(termOn(DateTime.now())));
          }
          if (_semester.isNotEmpty && !semesterOptions.contains(_semester)) {
            semesterOptions.insert(0, _semester);
          }

          return Stack(
            children: [
              // Kept while the PDF is made, so nothing typed is lost.
              Offstage(offstage: _isGenerating, child: _form(semesterOptions, semesterCode)),
              if (_isGenerating)
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(EwuSpace.xl, 0, EwuSpace.xl, 120),
                    child: Column(
                      children: [
                        const EwuCampus(width: 280),
                        const SizedBox(height: EwuSpace.md),
                        Text('Making your PDF', style: EwuText.title(context.ewuColors.textPrimary)),
                        const SizedBox(height: EwuSpace.xs),
                        Text('This takes a few seconds.', style: EwuText.body(context.ewuColors.textSecondary)),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _form(List<String> semesterOptions, String semesterCode) {
    final c = context.ewuColors;
    final isGroup = groupCoverTemplates.contains(_selectedTemplate);
    final isLab = _selectedTemplate == 'lab_report' || _selectedTemplate == 'physics_lab';
    final departments = {for (final d in _departments) d: d.replaceFirst('Department of ', '')};
    final minMembers = minCoverMembers(_selectedTemplate);

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xxl),
        // Not a lazy list: that drops the text of fields scrolled out of view.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const EwuHeading('Submission'),
            EwuFieldCard(
              children: [
                EwuSelect<String>(
                  label: 'Template',
                  value: _selectedTemplate,
                  items: {for (final t in _templates) t['value']!: t['label']!},
                  onChanged: _onTemplateChanged,
                ),
                EwuSelect<String>(
                  label: 'Semester',
                  value: semesterOptions.contains(_semester) ? _semester : semesterOptions.first,
                  items: {for (final s in semesterOptions) s: s},
                  onChanged: (v) => setState(() => _semester = v),
                ),
                if (isLab)
                  EwuField(label: 'Experiment number', initialValue: _labNo, onChanged: (v) => _labNo = v, validator: coverText),
                EwuField(
                  label: isLab ? 'Experiment name' : 'Title',
                  initialValue: _topic,
                  onChanged: (v) => _topic = v,
                  validator: coverText,
                ),
                if (isGroup)
                  EwuField(label: 'Group number', initialValue: _groupNo, onChanged: (v) => _groupNo = v, validator: coverText),
                if (!_isLoadingDepts && departments.isNotEmpty)
                  EwuSelect<String>(
                    label: 'Department on the cover',
                    value: _headerDept,
                    items: departments,
                    onChanged: (v) => setState(() => _headerDept = v),
                  ),
              ],
            ),
            Row(
              children: [
                const Expanded(child: EwuHeading('Student')),
                if (_members.isEmpty && _selectedTemplate != 'lab_report')
                  TextButton(onPressed: _startGroup, child: const Text('Add group members')),
              ],
            ),
            EwuFieldCard(
              children: [
                EwuField(
                  key: ValueKey('student_name_$_profileInitialized'),
                  label: 'Full name',
                  initialValue: _primaryName,
                  capitalization: TextCapitalization.words,
                  onChanged: (v) => _primaryName = v,
                  validator: (v) => coverText(v, required: true),
                ),
                EwuFieldPair(
                  EwuField(
                    key: ValueKey('student_id_$_profileInitialized'),
                    label: 'Student ID',
                    initialValue: _primaryId,
                    onChanged: (v) => _primaryId = v,
                    validator: (v) => coverText(v, required: true),
                  ),
                  EwuSelect<String>(
                    label: 'Programme',
                    value: programCodeOf(_programData, _primaryProgram),
                    items: programItems(_programData),
                    onChanged: _isLoadingPrograms ? null : (v) => _onProgramChanged(v),
                  ),
                  firstFlex: 3,
                ),
              ],
            ),
            if (isGroup && _members.isNotEmpty) ...[
              EwuHeading('Group', side: '${_members.length + 1} of ${maxCoverMembers + 1} students'),
              for (final (i, m) in _members.indexed)
                CoverMemberCard(
                  key: m.key,
                  number: i + 2,
                  member: m,
                  programs: _programData,
                  onProgram: (code) => _onProgramChanged(code, m),
                  onRemove: _members.length > minMembers ? () => setState(() => _members.remove(m)) : null,
                ),
              if (_members.length < maxCoverMembers)
                TextButton.icon(
                  onPressed: _addMember,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Add a student'),
                ),
            ],
            const EwuHeading('Course and teacher'),
            EwuFieldCard(
              children: [
                EwuFieldPair(
                  EwuField(
                    key: ValueKey('course_code_$_courseFill'),
                    label: 'Course',
                    initialValue: _courseCode,
                    capitalization: TextCapitalization.characters,
                    onChanged: (v) => _courseCode = v,
                    validator: (v) => coverText(v, required: true),
                    suffix: _enrolledCoursesData.isEmpty
                        ? null
                        : PopupMenuButton<Map<String, dynamic>>(
                            tooltip: 'Your courses',
                            icon: Icon(Icons.expand_more_rounded, size: 20, color: c.textSecondary),
                            onSelected: (course) {
                              setState(() {
                                _courseCode = course['course_code'].toString();
                                _section = course['section']?.toString() ?? '';
                                // Never leave the last course's details if the lookup fails.
                                _courseTitle = '';
                                _teacherName = '';
                                _courseFill++;
                              });
                              _fetchFacultyDetails(_courseCode, _section, semesterCode);
                            },
                            itemBuilder: (_) => [
                              for (final e in _enrolledCoursesData)
                                PopupMenuItem(
                                  value: e,
                                  child: Text('${e['course_code']}, section ${e['section'] ?? '-'}'),
                                ),
                            ],
                          ),
                  ),
                  EwuField(
                    key: ValueKey('section_$_courseFill'),
                    label: 'Section',
                    initialValue: _section,
                    onChanged: (v) => _section = v,
                    validator: coverText,
                  ),
                ),
                EwuField(
                  key: ValueKey('title_$_courseFill'),
                  label: 'Course title',
                  initialValue: _courseTitle,
                  onChanged: (v) => _courseTitle = v,
                  validator: coverText,
                ),
                EwuField(
                  key: ValueKey('teacher_$_courseFill'),
                  label: 'Teacher',
                  initialValue: _teacherName,
                  capitalization: TextCapitalization.words,
                  onChanged: (v) => _teacherName = v,
                  validator: coverText,
                ),
                EwuSelect<String>(
                  label: 'Designation',
                  value: _designation,
                  items: {for (final d in _designations) d: d},
                  onChanged: (v) => setState(() => _designation = v),
                ),
                if (departments.isNotEmpty)
                  EwuSelect<String>(
                    label: "Teacher's department",
                    value: _teacherDept.isEmpty ? _headerDept : _teacherDept,
                    items: departments,
                    onChanged: (v) => setState(() => _teacherDept = v),
                  ),
              ],
            ),
            const EwuHeading('Dates'),
            EwuFieldCard(
              children: [
                EwuFieldPair(
                  EwuTapField(label: 'Given', value: _day(_allocationDate), hint: 'Not shown', onTap: () => _selectDate(false)),
                  EwuTapField(label: 'Due', value: _day(_submissionDate), hint: 'Today', onTap: () => _selectDate(true)),
                ),
              ],
            ),
            const SizedBox(height: EwuSpace.xl),
            EwuPillButton(label: 'Create PDF', height: 52, onPressed: _isGenerating ? null : () => _generatePDF(_semester)),
          ],
        ),
      ),
    );
  }
}

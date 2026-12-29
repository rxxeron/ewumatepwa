import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/data/data_providers.dart';
import '../../../core/data/db/app_database.dart';
import '../../../core/data/repos/local_queries.dart';
import '../../../core/repositories/academic_data_repository.dart';
import '../../../core/utils/course_utils.dart';
import 'package:flutter/foundation.dart';
import '../../../core/providers/supabase_provider.dart';

class FacultyAssignmentItem {
  final String courseCode;
  final String sectionNumber;
  final String sessionType; // 'Theory' or 'Lab'
  final String? facultyInitial;
  final String? facultyFullName;
  final String? facultyDesignation;

  FacultyAssignmentItem({
    required this.courseCode,
    required this.sectionNumber,
    this.sessionType = 'Theory',
    this.facultyInitial,
    this.facultyFullName,
    this.facultyDesignation,
  });

  Map<String, dynamic> toJson() => {
        'course_code': courseCode,
        'section_number': sectionNumber,
        'session_type': sessionType,
        if (facultyInitial != null) 'faculty_initial': facultyInitial,
        if (facultyFullName != null) 'faculty_full_name': facultyFullName,
        if (facultyDesignation != null) 'faculty_designation': facultyDesignation,
      };

  factory FacultyAssignmentItem.fromJson(Map<String, dynamic> json) {
    return FacultyAssignmentItem(
      courseCode: json['course_code'] ?? '',
      sectionNumber: json['section_number']?.toString() ?? '',
      sessionType: json['session_type'] ?? 'Theory',
      facultyInitial: json['faculty_initial'],
      facultyFullName: json['faculty_full_name'],
      facultyDesignation: json['faculty_designation'],
    );
  }
}

class FacultyAssignmentSubmission {
  final String id;
  final String userId;
  final String submissionType;
  final String semester;
  final String? facultyInitial;
  final String? facultyFullName;
  final List<FacultyAssignmentItem> assignments;
  final String screenshotUrl;
  final String status;
  final String? adminNotes;
  final DateTime createdAt;

  FacultyAssignmentSubmission({
    required this.id,
    required this.userId,
    required this.submissionType,
    required this.semester,
    this.facultyInitial,
    this.facultyFullName,
    required this.assignments,
    required this.screenshotUrl,
    required this.status,
    this.adminNotes,
    required this.createdAt,
  });

  factory FacultyAssignmentSubmission.fromJson(Map<String, dynamic> json) {
    final list = (json['assignments'] as List? ?? [])
        .map((e) => FacultyAssignmentItem.fromJson(e as Map<String, dynamic>))
        .toList();

    return FacultyAssignmentSubmission(
      id: json['id'] ?? '',
      userId: json['user_id'] ?? '',
      submissionType: json['submission_type'] ?? 'MULTI',
      semester: json['semester'] ?? '',
      facultyInitial: json['faculty_initial'],
      facultyFullName: json['faculty_full_name'],
      assignments: list,
      screenshotUrl: json['screenshot_url'] ?? '',
      status: json['status'] ?? 'PENDING',
      adminNotes: json['admin_notes'],
      createdAt: DateTime.parse(json['created_at'] ?? DateTime.now().toIso8601String()),
    );
  }
}

class FacultyAssignmentRepository {
  final SupabaseClient _client;
  final AcademicDataRepository _data;
  final AppDatabase _db;

  FacultyAssignmentRepository(this._client, this._data, this._db);

  Future<List<Map<String, dynamic>>> fetchFacultyMasterList() => _data.facultyMaster();

  /// Titles of the 10 newest semesters without spaces ("Fall2026").
  Future<List<String>> recentSemesters() async => [
        for (final s in (await _data.semesters()).take(10))
          if ('${s['title'] ?? ''}'.replaceAll(' ', '').isNotEmpty) '${s['title']}'.replaceAll(' ', ''),
      ];

  /// The user's courses of a semester (from enrollments, else the weekly grid)
  /// and course code -> section numbers of that semester. Courses only in the
  /// catalog get sections 1-20 so they can still be picked.
  Future<({List<Map<String, dynamic>> enrolled, Map<String, List<String>> sections})> semesterCourses(
      String semesterCode) async {
    final cleanSem = semesterCode.replaceAll(' ', '');
    final uid = _client.auth.currentUser?.id;
    final enrolled = <Map<String, dynamic>>[];

    if (uid != null) {
      try {
        for (final item in await _data.myEnrollments(semesterCode: cleanSem)) {
          final code = '${item['course_code'] ?? ''}'.trim().toUpperCase();
          final sec = '${item['section'] ?? ''}'.trim();
          if (code.isEmpty) continue;
          enrolled.add({
            'course_code': code,
            'section': sec.isEmpty ? '1' : sec,
            'semester_code': item['semester_code'] ?? cleanSem,
            'course_name': CourseUtils.getCourseTitle(code),
          });
        }
      } catch (e) {
        debugPrint('[FacultyAssignment] Enrollments unavailable: $e');
      }

      if (enrolled.isEmpty) {
        final grid = await LocalQueries(_db).weeklyGrid(uid, cleanSem);
        final seen = <String>{};
        for (final day in grid.values) {
          if (day is! List) continue;
          for (final c in day.whereType<Map>()) {
            final code = '${c['courseCode'] ?? c['course_code'] ?? ''}'.trim().toUpperCase();
            final sec = '${c['section'] ?? c['section_number'] ?? c['sec'] ?? ''}'.trim();
            final name = '${c['courseName'] ?? c['course_name'] ?? c['title'] ?? ''}'.trim();
            if (code.isEmpty || !seen.add('${code}_$sec')) continue;
            if (name.isNotEmpty) CourseUtils.registerTitles({code: name});
            enrolled.add({
              'course_code': code,
              'section': sec.isEmpty ? '1' : sec,
              'semester_code': cleanSem,
              'course_name': name.isNotEmpty ? name : CourseUtils.getCourseTitle(code),
            });
          }
        }
      }
    }

    final sections = <String, List<String>>{};
    bool isCourse(String code) => code.isNotEmpty && RegExp(r'\d').hasMatch(code);
    try {
      for (final row in await _data.semesterSections(cleanSem)) {
        final code = '${row['course_code'] ?? row['code'] ?? ''}'.trim().toUpperCase();
        final sec = '${row['section_number'] ?? row['section'] ?? ''}'.trim();
        if (!isCourse(code) || sec.isEmpty) continue;
        final list = sections.putIfAbsent(code, () => []);
        if (!list.contains(sec)) list.add(sec);
      }
    } catch (e) {
      debugPrint('[FacultyAssignment] Sections of $cleanSem unavailable: $e');
    }

    try {
      final titles = <String, String>{};
      for (final row in await _data.courseMetadata()) {
        final code = '${row['code'] ?? ''}'.trim().toUpperCase();
        final name = '${row['name'] ?? ''}'.trim();
        if (!isCourse(code)) continue;
        sections.putIfAbsent(code, () => List.generate(20, (i) => '${i + 1}'));
        if (name.isNotEmpty) titles[code] = name;
      }
      if (titles.isNotEmpty) CourseUtils.registerTitles(titles);
    } catch (e) {
      debugPrint('[FacultyAssignment] Catalog unavailable: $e');
    }

    for (final item in enrolled) {
      final code = '${item['course_code']}';
      final name = '${item['course_name'] ?? ''}';
      if (name.isEmpty || name == code) item['course_name'] = CourseUtils.getCourseTitle(code);
    }
    for (final list in sections.values) {
      list.sort((a, b) {
        final x = int.tryParse(a), y = int.tryParse(b);
        return x != null && y != null ? x.compareTo(y) : a.compareTo(b);
      });
    }
    return (enrolled: enrolled, sections: sections);
  }

  Future<String> uploadScreenshot(Uint8List bytes, String fileName) async {
    // Storage refuses some letters in a name, and a PDF must not be saved as a photo.
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = 'proofs/${DateTime.now().millisecondsSinceEpoch}_$safe';
    final type = switch (fileName.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      _ => 'image/jpeg',
    };
    await _client.storage
        .from('faculty_assignment_proofs')
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return _client.storage.from('faculty_assignment_proofs').getPublicUrl(path);
  }

  Future<void> submitMultiAssignments({
    required String semester,
    required List<FacultyAssignmentItem> items,
    required Uint8List screenshotBytes,
    required String fileName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw Exception("User not authenticated");

    final screenshotUrl = await uploadScreenshot(screenshotBytes, fileName);

    await _client.from('faculty_assignment_submissions').insert({
      'user_id': userId,
      'submission_type': 'MULTI',
      'semester': semester,
      'assignments': items.map((e) => e.toJson()).toList(),
      'screenshot_url': screenshotUrl,
      'status': 'PENDING',
    });
  }

  Future<List<FacultyAssignmentSubmission>> fetchMySubmissions() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final res = await _client
        .from('faculty_assignment_submissions')
        .select(
          'id, user_id, submission_type, semester, faculty_initial, faculty_full_name, assignments, screenshot_url, status, admin_notes, created_at',
        )
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50);

    return (res as List)
        .map((e) => FacultyAssignmentSubmission.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

final facultyAssignmentRepositoryProvider = Provider<FacultyAssignmentRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return FacultyAssignmentRepository(supabase, ref.watch(academicDataRepositoryProvider), ref.watch(appDatabaseProvider));
});

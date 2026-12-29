import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/repos/local_first.dart';
import '../../../../core/repositories/academic_data_repository.dart';
import '../../../../core/services/telemetry_service.dart';
import '../material_kinds.dart';
import '../models/study_material.dart';

final studyVaultRepositoryProvider = Provider<StudyVaultRepository>((ref) {
  return StudyVaultRepository(Supabase.instance.client, ref.watch(academicDataRepositoryProvider));
});

class StudyVaultRepository {
  final SupabaseClient _supabase;
  final AcademicDataRepository _data;

  StudyVaultRepository(this._supabase, this._data);

  /// Semesters for the filters and the upload form, newest code first:
  /// [{code, title}].
  Future<List<Map<String, String>>> semesterOptions() async {
    final rows = (await _data.semesters())..sort(rowOrder('code', ascending: false));
    return [
      for (final r in rows)
        if (r['code'] != null) {'code': '${r['code']}', 'title': '${r['title'] ?? r['code']}'},
    ];
  }

  Future<List<StudyMaterial>> getMaterials({
    String? facultyInitial,
    String? courseCode,
    String? semester,
    String? fileType,
    String? searchQuery,
  }) async {
    var query = _supabase.from('study_materials').select(
          'id, uploader_id, faculty_initial, course_code, semester, file_type, drive_file_id, file_name, file_size_bytes, created_at, updated_at, status, profiles:uploader_id(full_name)',
        );

    // Only show approved materials publicly
    query = query.eq('status', 'approved');

    if (facultyInitial != null && facultyInitial.isNotEmpty) {
      final normalized = facultyInitial.replaceAll(RegExp(r'[\s\.]'), '').toUpperCase();
      query = query.ilike('faculty_initial', normalized);
    }
    if (courseCode != null && courseCode.isNotEmpty) {
      final normalized = courseCode.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
      query = query.ilike('course_code', normalized);
    }
    if (semester != null && semester.isNotEmpty) {
      query = query.ilike('semester', semester);
    }
    if (fileType != null && fileType.isNotEmpty) {
      query = query.inFilter('file_type', materialKinds[fileType] ?? [fileType]);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      // A comma or bracket is part of the filter's own grammar.
      final q = searchQuery.trim().replaceAll(RegExp(r'[,()"\\%]'), ' ');
      query = query.or('file_name.ilike.%$q%,course_code.ilike.%$q%,faculty_initial.ilike.%$q%');
    }

    final data = await query.order('created_at', ascending: false).limit(100);
    return data.map((e) => StudyMaterial.fromJson(e)).toList();
  }

  Future<void> uploadMaterial({
    required Uint8List fileBytes,
    required String fileName,
    required String? facultyInitial,
    required String? courseCode,
    required String? semester,
    required String? fileType,
  }) async {
    final fileSizeBytes = fileBytes.length;

    // 0. Compute SHA-256 hash locally on device
    final fileHash = sha256.convert(fileBytes).toString();
    final normalizedCourseCode = courseCode?.trim().replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final normalizedFacultyInitial = facultyInitial?.replaceAll(RegExp(r'[\s\.]'), '').toUpperCase();

    // 1. Get Resumable Upload URL or Check Duplicate from Edge Function
    final response = await _supabase.functions.invoke(
      'get-drive-upload-url',
      body: {
        'fileName': fileName,
        'fileSizeBytes': fileSizeBytes,
        'fileHash': fileHash,
        'courseCode': normalizedCourseCode,
        'mimeType': 'application/octet-stream',
      },
    );

    if (response.status != 200) {
      throw Exception('Failed to get upload URL: ${response.data}');
    }

    final data = response.data as Map<String, dynamic>;
    final isDuplicate = data['isDuplicate'] == true;
    var driveAccountId = data['driveAccountId'] as String? ?? 'primary';
    var driveFileId = data['driveFileId'] as String? ?? 'fallback-local-${DateTime.now().millisecondsSinceEpoch}';

    // 2. Upload directly to Google Drive ONLY IF NOT DUPLICATE
    if (!isDuplicate) {
      final uploadUrl = data['uploadUrl'] as String?;
      if (uploadUrl != null && uploadUrl.isNotEmpty) {
        final driveResponse = await http.put(
          Uri.parse(uploadUrl),
          headers: {
            'Content-Length': fileSizeBytes.toString(),
          },
          body: fileBytes,
        );

        if (driveResponse.statusCode != 200 && driveResponse.statusCode != 201) {
          throw Exception('Failed to upload file to Google Drive');
        }

        try {
          final jsonResponse = driveResponse.body;
          if (jsonResponse.isNotEmpty) {
            final regex = RegExp(r'"id":\s*"([^"]+)"');
            final match = regex.firstMatch(jsonResponse);
            if (match != null) {
              driveFileId = match.group(1)!;
            }
          }
        } catch (e) {
          // Ignore parse fallback
        }
      }
    }

    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    if (driveFileId.startsWith('fallback-local-')) {
      throw Exception('Failed to obtain a valid Google Drive file ID. Upload aborted.');
    }

    // 3. Insert primary material entry (with file_hash)
    final basePayload = <String, dynamic>{
      'uploader_id': user.id,
      'faculty_initial': normalizedFacultyInitial,
      'course_code': normalizedCourseCode,
      'semester': semester,
      'file_type': fileType,
      'drive_account_id': driveAccountId,
      'drive_file_id': driveFileId,
      'file_name': fileName,
      'file_size_bytes': fileSizeBytes,
    };

    Map<String, dynamic> inserted;
    try {
      inserted = await _supabase.from('study_materials').insert({
        ...basePayload,
        'file_hash': fileHash,
      }).select('id').single();
    } catch (e) {
      // Fallback if file_hash column is not yet present in schema
      inserted = await _supabase.from('study_materials').insert(basePayload).select('id').single();
    }

    final primaryId = inserted['id'] as String;
    TelemetryService.trackEvent(
      'study_material_uploaded',
      properties: {
        'course_code': normalizedCourseCode ?? '',
        'file_type': fileType ?? '',
        'is_duplicate': isDuplicate,
      },
    );

    // 2. Fetch if this course has a "same_course" mapped equivalent
    String? sameCourseCode;
    try {
      if (normalizedCourseCode != null) {
        final courseRes = await _data.courseMeta(normalizedCourseCode);
        if (courseRes != null) {
          sameCourseCode = (courseRes['equivalent_code'] ?? courseRes['same_course']) as String?;
        }
      }
    } catch (_) {
      // Fail silently, do not prevent main upload
    }

    // 3. Insert child entry for the peer equivalent course
    if (sameCourseCode != null && sameCourseCode.isNotEmpty) {
      try {
        await _supabase.from('study_materials').insert({
          'uploader_id': user.id,
          'faculty_initial': normalizedFacultyInitial,
          'course_code': sameCourseCode,
          'semester': semester,
          'file_type': fileType,
          'drive_account_id': driveAccountId,
          'drive_file_id': driveFileId,
          'file_name': fileName,
          'file_size_bytes': fileSizeBytes,
          'parent_id': primaryId,
        });
      } catch (_) {
        // Fail silently
      }
    }
  }

  /// How many files of this student others can see; [getMyMaterials] stops at 100.
  Future<int> mySharedCount() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return 0;
    return _supabase
        .from('study_materials')
        .count(CountOption.exact)
        .eq('uploader_id', user.id)
        .eq('status', 'approved');
  }

  Future<List<StudyMaterial>> getMyMaterials() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    final data = await _supabase
        .from('study_materials')
        .select(
          'id, uploader_id, faculty_initial, course_code, semester, file_type, drive_file_id, file_name, file_size_bytes, created_at, updated_at, status, profiles:uploader_id(full_name)',
        )
        .eq('uploader_id', user.id)
        .order('created_at', ascending: false)
        .limit(100);

    return data.map((e) => StudyMaterial.fromJson(e)).toList();
  }

  Future<void> requestRemoval(String materialId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    await _supabase
        .from('study_materials')
        .update({'status': 'removal_requested'})
        .eq('id', materialId)
        .eq('uploader_id', user.id);
  }

  Future<void> deleteOrRequestRemoval(StudyMaterial item) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    if (item.status == 'pending') {
      try {
        await _supabase
            .from('study_materials')
            .delete()
            .eq('id', item.id)
            .eq('uploader_id', user.id);
        return;
      } catch (_) {
        // Fallback to request removal if delete policy prevents hard delete
      }
    }
    await requestRemoval(item.id);
  }
}

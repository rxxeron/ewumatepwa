import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/academic_providers.dart' show currentSemesterCodeProvider;
import '../../../core/repositories/academic_data_repository.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_chips.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_upload.dart';
import '../data/material_kinds.dart';
import '../data/repositories/study_vault_repository.dart';
import 'providers/study_vault_providers.dart';
import 'widgets/material_pickers.dart';

/// The student's courses of this semester, offered first when sharing a file.
final myCourseCodesProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  final semester = await ref.watch(currentSemesterCodeProvider.future);
  if (semester == null) return const [];
  final rows = await ref.watch(academicDataRepositoryProvider).myEnrollments(semesterCode: semester.replaceAll(' ', ''));
  return {for (final r in rows) '${r['course_code'] ?? ''}'.trim().toUpperCase()}.where((c) => c.isNotEmpty).toList();
});

class UploadStudyMaterialScreen extends ConsumerStatefulWidget {
  /// Files to start with; used by tests.
  final List<PlatformFile> files;
  const UploadStudyMaterialScreen({super.key, this.files = const []});

  @override
  ConsumerState<UploadStudyMaterialScreen> createState() => _UploadStudyMaterialScreenState();
}

class _UploadStudyMaterialScreenState extends ConsumerState<UploadStudyMaterialScreen> {
  late final List<PlatformFile> _files = [...widget.files];

  /// What each file is, by its path.
  final _kinds = <String, String>{};
  String? _course;
  String? _teacher;
  String? _semester;

  /// The file being sent now.
  PlatformFile? _sending;
  int _sent = 0;

  static String _key(PlatformFile f) => '${f.name}|${f.lengthSync()}'; // A browser gives no path.

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pickFiles() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.any);
      if (!mounted) return;
      setState(() => _files.addAll([for (final f in picked) if (!_files.any((o) => _key(o) == _key(f))) f]));
    } catch (_) {
      if (mounted) _say('Could not open the files. Please try again.');
    }
  }

  Future<void> _send(String semester) async {
    final total = _files.length;
    setState(() => _sent = 0);
    try {
      for (final file in [..._files]) {
        setState(() => _sending = file);
        final Uint8List bytes;
        try {
          bytes = await file.readAsBytes();
        } catch (_) {
          throw 'Could not read ${file.name}.';
        }
        await ref.read(studyVaultRepositoryProvider).uploadMaterial(
              fileBytes: bytes,
              fileName: file.name,
              facultyInitial: _teacher,
              courseCode: _course,
              semester: semester,
              fileType: materialKinds[_kinds[_key(file)]]!.first,
            );
        if (!mounted) return;
        // Out of the list at once, so trying again after a problem does not send it twice.
        setState(() {
          _files.remove(file);
          _sent++;
        });
      }
      ref.invalidate(studyMaterialsProvider);
      ref.invalidate(myStudyMaterialsProvider);
      _say(total == 1 ? 'Sent. We check it before others see it.' : '$total files sent. We check them before others see them.');
      context.pop();
    } catch (e) {
      if (!mounted) return;
      final why = e is String ? e : AuthErrorUtils.getFriendlyMessage(e);
      _say(_sent == 0 ? why : '$_sent of $total sent. $why');
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final semesters = ref.watch(semestersProvider).value ?? const [];
    final current = normSemester(ref.watch(currentSemesterCodeProvider).value);
    final semester = _semester ?? (semesters.any((s) => s['value'] == current) ? current : null);
    final mine = ref.watch(myCourseCodesProvider).value ?? const <String>[];
    final busy = _sending != null;

    final missing = _files.isEmpty
        ? 'Choose a file first'
        : _course == null
            ? 'Choose the course'
            : _teacher == null
                ? 'Choose the teacher'
                : semester == null
                    ? 'Choose the semester'
                    : _files.any((f) => _kinds[_key(f)] == null)
                        ? 'Say what it is'
                        : null;

    return EwuBack(
      onBack: busy ? () => _say('Your files are still being sent.') : null,
      child: EwuFormPage(
        title: 'Share a file',
        bottom: [
          EwuPillButton(
            label: busy ? 'Sending' : missing ?? 'Share with students',
            height: 52,
            isLoading: busy,
            onPressed: busy || missing != null ? null : () => _send(semester!),
          ),
        ],
        children: [
          EwuUploadBox(
            icon: Icons.upload_file_rounded,
            title: _files.isEmpty ? 'Choose files' : 'Add more files',
            subtitle: 'PDF, photos, slides or Word',
            height: _files.isEmpty ? 148 : 110,
            onTap: busy ? null : _pickFiles,
          ),
          const SizedBox(height: EwuSpace.md),
          for (final f in _files)
            Padding(
              padding: const EdgeInsets.only(bottom: EwuSpace.sm),
              child: EwuFileCard(
                name: f.name,
                size: f.lengthSync() ?? 0,
                sending: _sending == f,
                onRemove: busy ? null : () => setState(() => _files.remove(f)),
                child: _sending == f
                    ? null
                    : EwuSelect<String>(
                        label: 'What is it?',
                        hint: 'Choose',
                        value: _kinds[_key(f)],
                        items: {for (final k in materialKinds.keys) k: k},
                        onChanged: busy ? null : (v) => setState(() => _kinds[_key(f)] = v),
                      ),
              ),
            ),
          if (mine.isNotEmpty) ...[
            Text('Your courses', style: EwuText.label(c.textSecondary, weight: FontWeight.w500)),
            const SizedBox(height: 6),
            EwuChips<String?>(
              padding: EdgeInsets.zero,
              items: {for (final m in mine) m: m},
              selected: _course,
              onSelected: (v) => setState(() => _course = v),
            ),
            const SizedBox(height: EwuSpace.md),
          ],
          EwuTapField(
            label: mine.isEmpty ? 'Course' : 'Or another course',
            icon: Icons.menu_book_outlined,
            trailing: Icons.chevron_right_rounded,
            value: mine.contains(_course) ? null : _course,
            hint: 'Find the course',
            onTap: busy
                ? null
                : () async {
                    final v = await pickCourse(context, ref, selected: _course);
                    if (v != null && mounted) setState(() => _course = v);
                  },
          ),
          EwuTapField(
            label: 'Teacher',
            icon: Icons.person_outline_rounded,
            trailing: Icons.chevron_right_rounded,
            value: _teacher,
            hint: 'Find the teacher',
            onTap: busy
                ? null
                : () async {
                    final v = await pickTeacher(context, ref, selected: _teacher, allowOther: true);
                    if (v != null && mounted) setState(() => _teacher = v);
                  },
          ),
          EwuSelect<String>(
            label: 'Semester',
            icon: Icons.event_outlined,
            hint: 'Choose',
            value: semester,
            items: {for (final s in semesters) s['value']!: s['label']!},
            onChanged: busy ? null : (v) => setState(() => _semester = v),
          ),
        ],
      ),
    );
  }
}

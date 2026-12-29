import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/repositories/academic_data_repository.dart';
import 'tutorial_model.dart';

final tutorialsRepositoryProvider = Provider<TutorialsRepository>(
  (ref) => TutorialsRepository(ref.watch(academicDataRepositoryProvider)),
);

/// Active tutorials in display order, from the local database (scope
/// `reference`); network only before the first sync.
class TutorialsRepository {
  final AcademicDataRepository _data;
  TutorialsRepository(this._data);

  Future<List<Tutorial>> fetchAll() async =>
      (await _data.tutorials()).where((r) => r['is_active'] == true).map(Tutorial.fromMap).toList();
}

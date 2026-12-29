import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/repositories/faculty_repository.dart';
import '../../../../core/models/faculty.dart';

final facultySearchQueryProvider = StateProvider<String>((ref) => '');
final facultyDepartmentFilterProvider = StateProvider<String>((ref) => 'All');

/// "All" and then the departments teachers are really listed under, biggest first.
List<String> facultyDepartments(Iterable<Faculty> everyone) {
  final count = <String, int>{};
  for (final f in everyone) {
    final d = f.department.toUpperCase();
    count[d] = (count[d] ?? 0) + 1;
  }
  final names = count.keys.toList()
    ..sort((a, b) => count[b] == count[a] ? a.compareTo(b) : count[b]!.compareTo(count[a]!));
  return ['All', ...names];
}

final facultyDepartmentsProvider = FutureProvider<List<String>>(
  (ref) async => facultyDepartments(await ref.watch(facultyRepositoryProvider).getAllFaculty()),
);

final facultyDirectoryProvider = FutureProvider<List<Faculty>>((ref) async {
  final query = ref.watch(facultySearchQueryProvider).trim();
  final selectedDept = ref.watch(facultyDepartmentFilterProvider);
  final repo = ref.watch(facultyRepositoryProvider);
  
  final isValidQuery = query.length >= 3 || 
      (query.length == 2 && ['CE', 'CS'].contains(query.toUpperCase()));

  List<Faculty> list;
  if (!isValidQuery) {
    list = await repo.getAllFaculty();
  } else {
    list = await repo.searchFaculty(query);
  }

  if (selectedDept != 'All') {
    list = list.where((f) => f.department.toUpperCase() == selectedDept.toUpperCase()).toList();
  }
  return list;
});

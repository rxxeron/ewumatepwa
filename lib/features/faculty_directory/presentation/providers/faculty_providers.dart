import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/models/faculty.dart';
import '../../../../core/repositories/faculty_repository.dart';
import '../../../../core/repositories/faculty_reviews_repository.dart';

final facultySearchQueryProvider = StateProvider<String>((ref) => '');
final facultyDepartmentFilterProvider = StateProvider<String>((ref) => 'All');

/// Everyone, from the phone's own copy.
final allFacultyProvider = FutureProvider<List<Faculty>>((ref) => ref.watch(facultyRepositoryProvider).getAllFaculty());

/// "All" and then the departments people are really listed under, biggest first.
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

/// The teachers that match a search and a department.
List<Faculty> filterFaculty(Iterable<Faculty> everyone, String query, String department) {
  final q = query.trim().toLowerCase();
  return [
    for (final f in everyone)
      if ((department == 'All' || f.department.toUpperCase() == department) &&
          (q.isEmpty ||
              f.fullName.toLowerCase().contains(q) ||
              f.shortName.toLowerCase().contains(q) ||
              (f.email ?? '').toLowerCase().contains(q)))
        f,
  ];
}

final facultyDirectoryProvider = FutureProvider<List<Faculty>>((ref) async {
  final query = ref.watch(facultySearchQueryProvider);
  final department = ref.watch(facultyDepartmentFilterProvider);
  return filterFaculty(await ref.watch(allFacultyProvider.future), query, department);
});

/// The average of each teacher's approved reviews, by initials.
final facultyRatingsProvider =
    FutureProvider<Map<String, ({double average, int count})>>((ref) => ref.watch(facultyReviewsRepositoryProvider).averageRatings());

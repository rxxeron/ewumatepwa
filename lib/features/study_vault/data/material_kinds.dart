/// The kinds of study material a student can pick, with every name each one is
/// stored under. Older uploads used other names ("Mid Question" and "Mid
/// Questions"), so a filter has to look for all of them. The first is the one
/// new uploads get.
const materialKinds = <String, List<String>>{
  'Mid questions': ['Mid Question', 'Mid Questions'],
  'Final questions': ['Final Question', 'Final Questions'],
  'Quiz questions': ['Quiz Questions'],
  'Slides': ['Slide'],
  'Lecture notes': ['Lecture Notes'],
  'Book': ['Book'],
  'Lab manual': ['Lab Manual'],
  'Lab report': ['Lab Report'],
  'Assignment': ['Assignment Solution', 'Assignment'],
  'Project': ['Project Report', 'Project'],
  'Term paper': ['Term Paper'],
  'Course outline': ['Course Outline', 'Syllabus'],
  'Class handout': ['Class Handout'],
  'Sample code': ['Sample Code'],
  'Cheat sheet': ['Cheat Sheet'],
  'Other': ['Other'],
};

/// "Mid questions" for a stored "Mid Question".
String materialKindName(String? stored) =>
    materialKinds.entries.where((e) => e.value.contains(stored)).firstOrNull?.key ?? (stored ?? 'Other');

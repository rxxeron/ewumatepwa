import '../../../../../core/models/faculty_review.dart';

/// Everything the review form edits, separate from the widgets that edit it.
/// One instance lives in the sheet's state; the rating and preview parts read
/// and change it, and [toReview] builds what is sent.
class ReviewDraft {
  static const traits = [
    'Clear Explanations',
    'Engaging Lectures',
    'Helpful in Office Hours',
    'Fair Grader',
    'Tough Grader',
    'Heavy Homework',
    'Project Heavy',
    'Surprise Quizzes',
    'Slide Heavy',
    'Board & Discussion',
    'Coding Focused',
    'Inspiring Mentor',
    'Strict Deadlines',
    'Exam Matches Class',
  ];

  static const grades = ['A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D+', 'D', 'F', 'Prefer not to say'];

  String? courseCode;
  String? courseName;
  String semesterTitle;
  String? semesterCode;

  String deliveryType;
  String? gradeReceived;
  double clarity;
  double gradingFairness;
  double examAlignment;
  double officeHours;
  double attendanceStrictness;
  String workload;
  String slideReliance;
  String quizCount;
  String quizGradingStyle;
  String quizFrequency;
  String textbookNeed;
  bool wouldTakeAgain;
  final Set<String> selectedTraits;
  String examTips;
  String note;

  ReviewDraft._({
    required this.courseCode,
    required this.semesterTitle,
    required this.semesterCode,
    required this.deliveryType,
    required this.gradeReceived,
    required this.clarity,
    required this.gradingFairness,
    required this.examAlignment,
    required this.officeHours,
    required this.attendanceStrictness,
    required this.workload,
    required this.slideReliance,
    required this.quizCount,
    required this.quizGradingStyle,
    required this.quizFrequency,
    required this.textbookNeed,
    required this.wouldTakeAgain,
    required this.selectedTraits,
    required this.examTips,
    required this.note,
  });

  /// A new review gets the EWU defaults (4 quizzes, best N-1); an existing one
  /// is read back, including the quiz policy stored as a label.
  factory ReviewDraft.from(FacultyReview? r, {required String currentSemester}) {
    final storedQuiz = r?.quizFrequency ?? '';
    final draft = ReviewDraft._(
      courseCode: r?.courseCode,
      semesterTitle: r?.semester ?? (currentSemester.isNotEmpty ? currentSemester : 'Summer 2026'),
      semesterCode: r?.semesterCode,
      deliveryType: r?.deliveryType ?? 'theory',
      gradeReceived: r?.gradeReceived,
      clarity: r?.clarityRating ?? 4.0,
      gradingFairness: r?.gradingFairness ?? 4.0,
      examAlignment: r?.examAlignment ?? 4.0,
      officeHours: r?.officeHoursAccessibility ?? 4.0,
      attendanceStrictness: r?.attendanceStrictness ?? 3.0,
      workload: r?.workloadLevel ?? 'manageable',
      slideReliance: r?.slideReliance ?? 'slides_with_whiteboard',
      quizCount: parseQuizCount(storedQuiz),
      quizGradingStyle: parseQuizStyle(storedQuiz),
      quizFrequency: storedQuiz.isEmpty ? 'bi_weekly' : storedQuiz,
      textbookNeed: r?.textbookNeed ?? 'supplementary',
      wouldTakeAgain: r?.wouldTakeAgain ?? true,
      selectedTraits: Set<String>.from(r?.traits ?? const []),
      examTips: r?.examPrepTips ?? '',
      note: r?.reviewNote ?? '',
    );
    // A stored label is kept as written; the legacy 'bi_weekly' default is rebuilt.
    if (storedQuiz.isEmpty || storedQuiz.startsWith('bi_weekly')) draft.syncQuizFrequency();
    return draft;
  }

  static String parseQuizStyle(String stored) {
    // "Best 1 of 2 (Best N-1)" is the N-1 style, not best-1.
    if (stored.contains('best_1') || (stored.contains('Best 1') && !stored.contains('N-1'))) {
      return 'best_1';
    }
    if (stored.contains('average_all') || stored.contains('Average of All')) return 'average_all';
    if (stored.contains('sum_all') || stored.contains('Sum of All')) return 'sum_all';
    return 'best_n_minus_1';
  }

  static String parseQuizCount(String stored) {
    final lower = stored.toLowerCase();
    if (stored.startsWith('0') || lower == 'none' || lower == 'no quizzes') return '0';
    for (final n in ['1', '2', '3', '5']) {
      if (stored.startsWith(n)) return n;
    }
    if (stored.startsWith('6')) return '6+';
    return '4';
  }

  static String bestNMinusOneLabel(String count) => switch (count) {
        '2' => 'Best 1 of 2 (Best N-1)',
        '3' => 'Best 2 of 3 (Best N-1)',
        '4' => 'Best 3 of 4 (Best N-1)',
        '5' => 'Best 4 of 5 (Best N-1)',
        _ => 'Average of Best (N-1) of N',
      };

  /// Rebuilds the stored quiz label from the count and grading style.
  void syncQuizFrequency() {
    if (quizCount == '0') {
      quizFrequency = 'No Quizzes';
      return;
    }
    if (quizCount == '1') {
      quizFrequency = '1 Quiz • Counted Directly';
      return;
    }
    final style = switch (quizGradingStyle) {
      'best_n_minus_1' => bestNMinusOneLabel(quizCount),
      'best_1' => 'Best 1 of $quizCount',
      'average_all' => 'Average of All',
      'sum_all' => 'Sum of All',
      _ => 'Average of Best (N-1) of N',
    };
    quizFrequency = '$quizCount Quizzes • $style';
  }

  /// The rating the review card will show (same formula as [FacultyReview.averageRating]).
  double get overall => (clarity + gradingFairness + examAlignment + officeHours + attendanceStrictness) / 5;

  bool get hasCourse => courseCode != null && courseCode!.trim().isNotEmpty;

  FacultyReview toReview({
    required FacultyReview? existing,
    required String facultyInitials,
    required String? facultyName,
  }) {
    final tips = examTips.trim();
    final text = note.trim();
    return FacultyReview(
      id: existing?.id ?? '',
      userId: '',
      facultyInitials: facultyInitials.toUpperCase(),
      facultyName: facultyName,
      courseCode: courseCode!.trim().toUpperCase(),
      semester: semesterTitle,
      semesterCode: semesterCode,
      status: 'pending',
      deliveryType: deliveryType,
      gradeReceived: gradeReceived == 'Prefer not to say' ? null : gradeReceived,
      clarityRating: clarity,
      gradingFairness: gradingFairness,
      examAlignment: examAlignment,
      officeHoursAccessibility: officeHours,
      attendanceStrictness: attendanceStrictness,
      workloadLevel: workload,
      slideReliance: slideReliance,
      quizFrequency: quizFrequency,
      textbookNeed: textbookNeed,
      traits: selectedTraits.toList(),
      examPrepTips: tips.isEmpty ? null : tips,
      reviewNote: text.isEmpty ? null : text,
      wouldTakeAgain: wouldTakeAgain,
      createdAt: existing?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

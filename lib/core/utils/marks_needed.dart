import 'grade_helper.dart';

/// What a student still needs for a grade in one course. Marks are out of 100.
class MarksNeeded {
  final String grade;
  final String policy;

  /// Marks earned, and the marks those were given out of.
  final double obtained;
  final double evaluated;

  const MarksNeeded({required this.grade, required this.policy, required this.obtained, required this.evaluated});

  double get left => (100 - evaluated).clamp(0, 100);
  double _need(String g) => GradeHelper.minMarksFor(g, policy) - obtained;

  bool get reached => _need(grade) <= 0;
  bool get possible => _need(grade) <= left;

  /// The best grade that can still be reached, 'F' when none can.
  String get bestPossible =>
      GradeHelper.gradesFor(policy).firstWhere((g) => g == 'F' || _need(g) <= left, orElse: () => 'F');

  /// 12.0 -> "12", 12.5 -> "12.5".
  static String number(double v) => v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

  static String article(String grade) => grade.startsWith('A') || grade == 'F' ? 'an $grade' : 'a $grade';

  /// Short, for a list of courses: "Need 49 of the last 55".
  String get short {
    if (reached) return 'You have enough for ${article(grade)}';
    if (possible) return 'Need ${number(_need(grade))} of the last ${number(left)}';
    final best = bestPossible;
    if (best == 'F') return 'Not possible now';
    return _need(best) <= 0 ? 'Not possible now. You have $best' : 'Not possible now. $best needs ${number(_need(best))} of ${number(left)}';
  }

  /// A sentence for the course's own page.
  String get sentence {
    if (evaluated <= 0) return 'Add a mark to see what you need for ${article(grade)}.';
    if (reached) return 'You already have enough for ${article(grade)}.';
    if (possible) return 'You need ${number(_need(grade))} of the last ${number(left)} for ${article(grade)}.';
    final best = bestPossible;
    final cannot = '${article(grade)[0].toUpperCase()}${article(grade).substring(1)} is not possible now.';
    if (best == 'F') return cannot;
    return _need(best) <= 0
        ? '$cannot You already have ${article(best)}.'
        : '$cannot ${article(best)[0].toUpperCase()}${article(best).substring(1)} needs ${number(_need(best))} of ${number(left)}.';
  }
}

/// How many classes can still be missed, or must be attended, to keep [target].
class AttendanceRoom {
  static const target = 0.75;
  final int joined;
  final int held;
  const AttendanceRoom(this.joined, this.held);

  String get sentence {
    if (held == 0) return 'Mark a class to see where you stand.';
    if (joined / held < target) {
      final n = ((target * held - joined) / (1 - target)).ceil();
      return 'Attend the next $n ${n == 1 ? 'class' : 'classes'} to get back to 75%.';
    }
    final n = (joined / target - held + 1e-9).floor();
    return n == 0 ? 'Missing the next class takes you below 75%.' : 'You can miss $n more and stay above 75%.';
  }

  bool get low => held > 0 && joined / held < target;
}

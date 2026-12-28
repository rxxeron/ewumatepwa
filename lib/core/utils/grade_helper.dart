class GradeHelper {
  /// Default fallback scale (Modern EWU Policy: From Fall-2023 onwards)
  /// Official EWU: A+=4.0, A=3.75, A-=3.50, B+=3.25, B=3.00, B-=2.75, C+=2.50, C=2.25, D=2.0, F=0.0
  static const Map<String, double> defaultModernScale = {
    'A+': 4.00, 'A': 3.75, 'A-': 3.50, 'B+': 3.25, 'B': 3.00, 'B-': 2.75,
    'C+': 2.50, 'C': 2.25, 'D': 2.00, 'F': 0.00,
    'S': 0, 'U': 0, 'W': 0, 'P': 0, 'I': 0, 'R': 0
  };

  /// Default fallback scale (Legacy EWU Policy: Up to Summer-2023)
  /// Official EWU: A+=4.0, A=4.0, A-=3.7, B+=3.3, B=3.0, B-=2.7, C+=2.3, C=2.0, C-=1.7, D+=1.3, D=1.0, F=0.0
  static const Map<String, double> defaultLegacyScale = {
    'A+': 4.00, 'A': 4.00, 'A-': 3.70, 'B+': 3.30, 'B': 3.00, 'B-': 2.70,
    'C+': 2.30, 'C': 2.00, 'C-': 1.70, 'D+': 1.30, 'D': 1.00, 'F': 0.00,
    'S': 0, 'U': 0, 'W': 0, 'P': 0, 'I': 0, 'R': 0
  };

  /// Revised scale (EWU notice EWU(RO)/100/26-611, from Spring 2027): the
  /// legacy grade points, with new mark cutoffs.
  static const Map<String, double> defaultRevisedScale = defaultLegacyScale;

  /// First semester of the revised policy (getSemesterValue of Spring2027).
  static const int revisedFrom = 20271;

  /// Lowest total mark (out of 100) for each grade, per policy.
  static const Map<String, List<(String, double)>> markCutoffs = {
    'revised': [
      ('A+', 95), ('A', 90), ('A-', 87), ('B+', 83), ('B', 80), ('B-', 77),
      ('C+', 73), ('C', 70), ('C-', 67), ('D+', 63), ('D', 60),
    ],
    'modern': [
      ('A+', 80), ('A', 75), ('A-', 70), ('B+', 65), ('B', 60), ('B-', 55),
      ('C+', 50), ('C', 45), ('D', 40),
    ],
    'legacy': [
      ('A+', 80), ('A', 75), ('A-', 70), ('B+', 65), ('B', 60), ('B-', 55),
      ('C+', 50), ('C', 45), ('C-', 40), ('D+', 35), ('D', 30),
    ],
  };

  /// Under the revised policy a student must get at least this share of the
  /// final exam's marks, or the course is an F.
  static const double revisedFinalPassShare = 0.30;

  /// Determines which grading policy to use ('legacy', 'modern' or 'revised').
  /// Up to Summer-2023 is 'legacy', Fall-2023 to Fall-2026 'modern', and from
  /// Spring-2027 'revised'.
  static String getPolicyForSemester(String semesterCode) {
    if (semesterCode.isEmpty) return 'modern';

    final order = getSemesterValue(semesterCode);
    if (order >= revisedFrom) return 'revised';

    // Extract year using digits
    final digitStr = semesterCode.replaceAll(RegExp(r'\D'), '');
    final year = int.tryParse(digitStr) ?? 0;

    if (year == 0) return 'modern';
    if (year < 2023) return 'legacy';

    if (year == 2023) {
      final season = semesterCode.toLowerCase();
      if (season.contains('spring') || season.contains('summer')) {
        return 'legacy';
      }
    }

    return 'modern';
  }

  /// Letter grade for a total mark out of 100. Under the revised policy, a
  /// final exam below 30% of its marks fails the course.
  static String gradeForMarks(double total, {String policy = 'modern', double? finalObtained, double? finalMax}) {
    if (policy == 'revised' && finalMax != null && finalMax > 0 && finalObtained != null &&
        finalObtained < finalMax * revisedFinalPassShare) {
      return 'F';
    }
    for (final (grade, min) in markCutoffs[policy] ?? markCutoffs['modern']!) {
      if (total >= min) return grade;
    }
    return 'F';
  }

  /// Lowest total mark for [grade] under [policy], or 0 if the grade has none.
  static double minMarksFor(String grade, String policy) {
    for (final (g, min) in markCutoffs[policy] ?? markCutoffs['modern']!) {
      if (g == grade) return min;
    }
    return 0;
  }

  /// Letter grades of [policy], best first.
  static List<String> gradesFor(String policy) =>
      [for (final (g, _) in markCutoffs[policy] ?? markCutoffs['modern']!) g, 'F'];

  /// Gets the grade point for a specific grade. If dynamicScale is provided, it uses that.
  static double getGradePoint(String grade, {String? semesterCode, Map<String, double>? dynamicScale}) {
    if (dynamicScale != null) {
      return dynamicScale[grade] ?? 0.00;
    }
    
    final policy = getPolicyForSemester(semesterCode ?? '');
    final scale = policy == 'legacy' || policy == 'revised' ? defaultLegacyScale : defaultModernScale;
    return scale[grade] ?? 0.00;
  }

  static bool isGPAGrade(String grade, {String? semesterCode, List<String>? validGpaGrades}) {
    if (validGpaGrades != null) {
      return validGpaGrades.contains(grade);
    }
    final policy = getPolicyForSemester(semesterCode ?? '');
    if (policy == 'legacy' || policy == 'revised') {
      // Legacy includes C- (1.7) and D+ (1.3) and D (1.0)
      return ['A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D+', 'D', 'F', 'F*'].contains(grade);
    }
    // Modern has no C-, no D+, and D is 2.0
    return ['A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'D', 'F', 'F*'].contains(grade);
  }

  /// Determines whether a grade awards earned credits (passing grades).
  /// F, F*, W, I, X, NC, U, R do not earn credits.
  static bool isEarnedGrade(String grade) {
    final clean = grade.trim().toUpperCase();
    if (clean.isEmpty) return false;
    return !['F', 'F*', 'W', 'I', 'X', 'NC', 'U', 'R', 'ONGOING', 'PLANNED'].contains(clean);
  }

  /// Converts a semester ID like "Spring2026" into a comparable integer.
  static int getSemesterValue(String semId) {
    if (semId.isEmpty || semId.length < 5) return 0;
    // Normalize string: Remove spaces, underscores, and convert to PascalCase if needed
    final clean = semId.replaceAll(' ', '').replaceAll('_', '').toLowerCase();
    
    // Extract year (last 4 digits)
    final yearStr = clean.length >= 4 ? clean.substring(clean.length - 4) : "0";
    final year = int.tryParse(yearStr) ?? 0;
    
    // Extract season
    final season = clean.length > 4 ? clean.substring(0, clean.length - 4) : "";
    int sVal = 0;
    if (season == 'spring') sVal = 1;
    if (season == 'summer') sVal = 2;
    if (season == 'fall') sVal = 3;
    
    return year * 10 + sVal;
  }

  static Map<String, dynamic> calculateCGPA(List<dynamic> results) {
    if (results.isEmpty) {
      return {'cgpa': "0.00", 'totalCredits': 0, 'processedResults': []};
    }
    
    // Sort: Oldest to Newest
    results.sort((a, b) => getSemesterValue(a['semesterId'] ?? a['semester_code'] ?? '').compareTo(getSemesterValue(b['semesterId'] ?? b['semester_code'] ?? '')));

    // Process retakes
    Map<String, List<Map<String, dynamic>>> courseMap = {};
    
    // We need to work with a list of Maps we can modify
    List<Map<String, dynamic>> processed = [];

    for (var r in results) {
      // Create a mutable copy
      Map<String, dynamic> item = Map<String, dynamic>.from(r);
      String courseCode = (item['courseCode'] ?? item['course_code'] ?? 'UNK').toString().toUpperCase().replaceAll(' ', '');
      
      if (!courseMap.containsKey(courseCode)) {
        courseMap[courseCode] = [];
      }
      courseMap[courseCode]!.add(item);
      processed.add(item); // Keep reference to the same object in map
    }

    double totalPoints = 0;
    double totalGpaCredits = 0;
    double totalEarnedCredits = 0;

    courseMap.forEach((code, attempts) {
      for (int i = 0; i < attempts.length; i++) {
        var attempt = attempts[i];
        bool isLast = (i == attempts.length - 1); // The latest attempt logic

        String grade = attempt['grade'] ?? 'F';
        double credits = double.tryParse(attempt['credits']?.toString() ?? '') ?? 0.0;
        String semId = (attempt['semesterId'] ?? attempt['semester_code'] ?? '').toString();

        if (!isLast) {
          attempt['displayGrade'] = grade; // keep original visible
          attempt['isRetake'] = true;
        } else {
          if (isGPAGrade(grade, semesterCode: semId)) {
            totalPoints += (getGradePoint(grade, semesterCode: semId) * credits);
            totalGpaCredits += credits;
          }
          if (isEarnedGrade(grade)) {
            totalEarnedCredits += credits;
          }
          attempt['displayGrade'] = grade;
          attempt['isRetake'] = false;
        }
      }
    });

    String cgpa = totalGpaCredits > 0 ? (totalPoints / totalGpaCredits).toStringAsFixed(2) : "0.00";
    return {
      'cgpa': cgpa,
      'totalCredits': totalEarnedCredits.toInt(),
      'totalGpaCredits': totalGpaCredits,
      'processedResults': processed
    };
  }
}

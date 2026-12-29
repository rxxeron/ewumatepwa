
class PortalStudentProfile {
  final String studentId;
  final String fullName;
  final String email;
  final String programName;
  final String programCode;
  final String departmentName;
  final String departmentCode;
  final String admittedSemester;
  final double cgpa;
  final double creditsEarned;
  final String mentor;
  final String mentorEmail;

  PortalStudentProfile({
    required this.studentId,
    required this.fullName,
    required this.email,
    required this.programName,
    required this.programCode,
    required this.departmentName,
    required this.departmentCode,
    required this.admittedSemester,
    required this.cgpa,
    required this.creditsEarned,
    required this.mentor,
    required this.mentorEmail,
  });

  factory PortalStudentProfile.fromJson(Map<String, dynamic> json) {
    return PortalStudentProfile(
      studentId: json['StudentId']?.toString() ?? '',
      fullName: json['FirstName']?.toString() ?? '',
      email: json['EmailAddress']?.toString() ?? '',
      programName: json['ProgramName']?.toString() ?? '',
      programCode: json['ProgramShortName']?.toString() ?? '',
      departmentName: json['AcademicDepartmentName']?.toString() ?? '',
      departmentCode: json['AcademicDepartmentShortName']?.toString() ?? '',
      admittedSemester: json['StartedSemester']?.toString() ?? json['SemesterName']?.toString() ?? '',
      cgpa: (json['CGPA'] as num?)?.toDouble() ?? 0.0,
      creditsEarned: (json['CreditsCompleted'] as num?)?.toDouble() ?? 0.0,
      mentor: json['Mentor']?.toString() ?? '',
      mentorEmail: json['MentorEmail']?.toString() ?? '',
    );
  }
}

class PortalCourseSession {
  final String type; // Theory or Lab
  final String day;
  final String startTime;
  final String endTime;
  final String room;
  final String faculty;
  final String facultyName;
  final String facultyEmail;

  PortalCourseSession({
    required this.type,
    required this.day,
    required this.startTime,
    required this.endTime,
    required this.room,
    required this.faculty,
    required this.facultyName,
    required this.facultyEmail,
  });

  factory PortalCourseSession.fromJson(Map<String, dynamic> json) {
    return PortalCourseSession(
      type: json['type']?.toString() ?? 'Theory',
      day: json['day']?.toString() ?? '',
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      room: json['room']?.toString() ?? 'TBA',
      faculty: json['faculty']?.toString() ?? 'TBA',
      facultyName: json['faculty_name']?.toString() ?? '',
      facultyEmail: json['faculty_email']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'day': day,
    'startTime': startTime,
    'endTime': endTime,
    'room': room,
    'faculty': faculty,
    'faculty_name': facultyName,
    'faculty_email': facultyEmail,
  };
}

class PortalEnrolledCourse {
  final String courseCode;
  final String originalCode;
  final String section;
  final double credits;
  final String timing;
  final String room;
  final String facultyName;
  final String facultyInitial;
  final String facultyEmail;
  final String withdrawStatus;
  final String dropStatus;
  final bool isDroppedOrWithdrawn;
  final List<PortalCourseSession> sessions;

  PortalEnrolledCourse({
    required this.courseCode,
    this.originalCode = '',
    required this.section,
    required this.credits,
    required this.timing,
    required this.room,
    required this.facultyName,
    required this.facultyInitial,
    required this.facultyEmail,
    required this.withdrawStatus,
    required this.dropStatus,
    this.isDroppedOrWithdrawn = false,
    this.sessions = const [],
  });

  bool get isWithdrawn => withdrawStatus.toLowerCase() == 'yes';
  bool get isDropped => dropStatus.toLowerCase() == 'yes';
  bool get isInactive => isDroppedOrWithdrawn || isWithdrawn || isDropped;

  factory PortalEnrolledCourse.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'] as List? ?? [];
    final wStat = json['withdraw_status']?.toString() ?? json['WithDrawStatus']?.toString() ?? 'No';
    final dStat = json['drop_status']?.toString() ?? json['DropStatus']?.toString() ?? 'No';
    final isDroppedOrWithdrawn = json['is_dropped_or_withdrawn'] == true ||
        wStat.toLowerCase() == 'yes' ||
        dStat.toLowerCase() == 'yes';

    return PortalEnrolledCourse(
      courseCode: json['course_code']?.toString() ?? json['CourseCode']?.toString() ?? '',
      originalCode: json['original_code']?.toString() ?? json['CourseCode']?.toString() ?? '',
      section: json['section']?.toString() ?? json['SectionName']?.toString() ?? '',
      credits: (json['credits'] as num?)?.toDouble() ?? (json['CreditHour'] as num?)?.toDouble() ?? 3.0,
      timing: json['timing']?.toString() ?? json['TimeSlotName']?.toString() ?? '',
      room: json['room']?.toString() ?? json['RoomName']?.toString() ?? '',
      facultyName: json['faculty_name']?.toString() ?? json['FacultyName']?.toString() ?? '',
      facultyInitial: json['faculty_initial']?.toString() ?? json['ShortName']?.toString() ?? '',
      facultyEmail: json['faculty_email']?.toString() ?? json['Email']?.toString() ?? '',
      withdrawStatus: wStat,
      dropStatus: dStat,
      isDroppedOrWithdrawn: isDroppedOrWithdrawn,
      sessions: rawSessions.map((s) => PortalCourseSession.fromJson(s as Map<String, dynamic>)).toList(),
    );
  }

  PortalEnrolledCourse copyWith({
    String? courseCode,
    String? originalCode,
    String? section,
    double? credits,
    String? timing,
    String? room,
    String? facultyName,
    String? facultyInitial,
    String? facultyEmail,
    String? withdrawStatus,
    String? dropStatus,
    bool? isDroppedOrWithdrawn,
    List<PortalCourseSession>? sessions,
  }) {
    return PortalEnrolledCourse(
      courseCode: courseCode ?? this.courseCode,
      originalCode: originalCode ?? this.originalCode,
      section: section ?? this.section,
      credits: credits ?? this.credits,
      timing: timing ?? this.timing,
      room: room ?? this.room,
      facultyName: facultyName ?? this.facultyName,
      facultyInitial: facultyInitial ?? this.facultyInitial,
      facultyEmail: facultyEmail ?? this.facultyEmail,
      withdrawStatus: withdrawStatus ?? this.withdrawStatus,
      dropStatus: dropStatus ?? this.dropStatus,
      isDroppedOrWithdrawn: isDroppedOrWithdrawn ?? this.isDroppedOrWithdrawn,
      sessions: sessions ?? this.sessions,
    );
  }
}

class PortalDegreeArea {
  final String area;
  final double totalCredits;
  final double creditsEarned;
  final double remainingCredits;
  final List<PortalDegreeCourse> courses;

  PortalDegreeArea({
    required this.area,
    required this.totalCredits,
    required this.creditsEarned,
    required this.remainingCredits,
    required this.courses,
  });

  factory PortalDegreeArea.fromJson(Map<String, dynamic> json) {
    final rawCourses = json['CourseView'] as List? ?? [];
    return PortalDegreeArea(
      area: json['Area']?.toString() ?? 'Other Courses',
      totalCredits: (json['TotalAreaCredits'] as num?)?.toDouble() ?? 0.0,
      creditsEarned: (json['TotalCreditsEarned'] as num?)?.toDouble() ?? 0.0,
      remainingCredits: (json['TotalRemainingCredits'] as num?)?.toDouble() ?? 0.0,
      courses: rawCourses.map((c) => PortalDegreeCourse.fromJson(c as Map<String, dynamic>)).toList(),
    );
  }
}

class PortalDegreeCourse {
  final String courseCode;
  final String courseName;
  final double credits;
  final String grade;
  final double gradePoint;

  PortalDegreeCourse({
    required this.courseCode,
    required this.courseName,
    required this.credits,
    required this.grade,
    required this.gradePoint,
  });

  factory PortalDegreeCourse.fromJson(Map<String, dynamic> json) {
    return PortalDegreeCourse(
      courseCode: json['CourseCode']?.toString() ?? '',
      courseName: json['CourseName']?.toString() ?? '',
      credits: (json['CreditHour'] as num?)?.toDouble() ?? 0.0,
      grade: json['Grade']?.toString() ?? '',
      gradePoint: (json['GradePoint'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class PortalSyncResult {
  final PortalStudentProfile profile;
  final String activeSemesterName;
  final int activeSemesterId;
  final String semesterCode;
  final List<PortalEnrolledCourse> enrolledCourses;
  final List<PortalDegreeArea> degreeAreas;

  PortalSyncResult({
    required this.profile,
    required this.activeSemesterName,
    required this.activeSemesterId,
    this.semesterCode = '',
    required this.enrolledCourses,
    required this.degreeAreas,
  });
}


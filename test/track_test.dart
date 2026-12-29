import 'package:flutter_test/flutter_test.dart';
import 'package:ewumate/core/utils/course_utils.dart';

void main() {
  test('tracks and their calendar tables', () {
    expect(CourseUtils.normalizeTrack('graduate'), 'graduate');
    expect(CourseUtils.normalizeTrack('PHRM'), 'bi_semester');
    expect(CourseUtils.normalizeTrack(null), 'tri_semester');
    expect(CourseUtils.semesterTable('calendar', 'Fall 2026', cycleType: 'graduate'), 'calendar_fall2026_grad');
    expect(CourseUtils.semesterTable('calendar', 'Fall 2026', cycleType: 'graduate_bi'), 'calendar_fall2026_mphrm_llm');
    expect(CourseUtils.semesterTable('calendar', 'Fall 2026', cycleType: 'bi_semester'), 'calendar_fall2026_phrm_llb');
    expect(CourseUtils.semesterTable('calendar', 'Fall 2026'), 'calendar_fall2026');
    expect(CourseUtils.semesterTable('courses', 'Fall 2026', cycleType: 'graduate'), 'courses_fall2026');
    expect(CourseUtils.isBiTrack('graduate_bi'), isTrue);
    expect(CourseUtils.isBiTrack('graduate'), isFalse);
  });
}

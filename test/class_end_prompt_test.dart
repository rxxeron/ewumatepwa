import 'package:ewumate/core/services/local_notification_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int end(Map<String, dynamic> c) => LocalNotificationScheduler.classEndMinutes(c);

  test('class end time, with fallbacks', () {
    expect(end({'startTime': '04:50 PM', 'endTime': '06:20 PM'}), 18 * 60 + 20);
    expect(end({'startTime': '04:50 PM', 'endTime': '04:50 PM - 06:20 PM'}), 18 * 60 + 20);
    expect(end({'start_time': '8:30 AM', 'time': '8:30 AM-10:00 AM'}), 10 * 60);
    expect(end({'startTime': '08:00 AM', 'endTime': 'TBA'}), 9 * 60 + 30);
    expect(end({'startTime': '08:00 AM', 'type': 'Lab'}), 11 * 60);
    expect(end({'startTime': '10:00 AM', 'endTime': '09:00 AM'}), 11 * 60 + 30);
  });
}

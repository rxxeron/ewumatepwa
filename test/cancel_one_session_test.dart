import 'package:flutter_test/flutter_test.dart';
import 'package:ewumate/features/dashboard/exception_repository.dart';

void main() {
  test('a lab cancellation does not cancel the lecture', () {
    final ex = {'type': 'cancel', 'metadata': {'session_type': 'Lab'}};
    expect(ExceptionRepository.cancelCovers(ex, 'Lab'), isTrue);
    expect(ExceptionRepository.cancelCovers(ex, 'Theory'), isFalse);
  });

  test('older cancellations without a session type still cancel the whole day', () {
    final ex = {'type': 'cancel', 'metadata': {'pendingMakeup': true}};
    expect(ExceptionRepository.cancelCovers(ex, 'Lab'), isTrue);
    expect(ExceptionRepository.cancelCovers(ex, 'Theory'), isTrue);
  });
}

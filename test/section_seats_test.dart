import 'package:ewumate/features/advising/presentation/widgets/section_tile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a missing capacity ("0/0") is unknown, not full', () {
    final seats = SectionSeats.fromCapacity('0/0');
    expect((seats.known, seats.isFull), (false, false));
  });

  test('an exhausted section is full; an open one counts seats left', () {
    expect(SectionSeats.fromCapacity('30/30').isFull, isTrue);
    final open = SectionSeats.fromCapacity('25/30');
    expect((open.left, open.total, open.isFull), (5, 30, false));
  });
}

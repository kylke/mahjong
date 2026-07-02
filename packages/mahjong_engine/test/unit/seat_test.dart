import 'package:mahjong_engine/seat.dart';
import 'package:test/test.dart';

void main() {
  group('Seat', () {
    test('next is counter-clockwise', () {
      expect(Seat.east.next, Seat.south);
      expect(Seat.south.next, Seat.west);
      expect(Seat.west.next, Seat.north);
      expect(Seat.north.next, Seat.east);
    });

    test('previous is the reverse of next', () {
      for (final s in Seat.values) {
        expect(s.next.previous, s);
      }
    });

    test('previous wraps', () {
      expect(Seat.east.previous, Seat.north);
      expect(Seat.south.previous, Seat.east);
      expect(Seat.west.previous, Seat.south);
      expect(Seat.north.previous, Seat.west);
    });
  });
}
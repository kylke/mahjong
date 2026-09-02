/// The four seats / winds around the table.
///
/// Turn order is **counter-clockwise**: east → south → west → north → east.
enum Seat {
  east, // 東
  south, // 南
  west, // 西
  north; // 北

  /// The next seat in turn order (counter-clockwise).
  Seat get next {
    switch (this) {
      case Seat.east:
        return Seat.south;
      case Seat.south:
        return Seat.west;
      case Seat.west:
        return Seat.north;
      case Seat.north:
        return Seat.east;
    }
  }

  /// The previous seat (the player whose discard this seat may chow).
  Seat get previous {
    switch (this) {
      case Seat.east:
        return Seat.north;
      case Seat.south:
        return Seat.east;
      case Seat.west:
        return Seat.south;
      case Seat.north:
        return Seat.west;
    }
  }
}

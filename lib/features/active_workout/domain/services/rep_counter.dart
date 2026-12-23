import 'dart:math';

/// Counts squats, lunges and the like from a phone in a trouser pocket or
/// waistband. Pure: feed it raw acceleration in m/s².
///
/// It follows how fast the body moves up and down. Down and then up again is
/// one rep; shuffling or standing still is not.
class RepCounter {
  /// Metres a second that count as really moving.
  static const _moving = .16;

  /// Quicker than this is a wobble, not a rep.
  static const _shortest = .7;

  /// Forgets speed slowly, or sensor drift would add up.
  static const _memory = 1.6;

  double _gx = 0, _gy = 0, _gz = 0;
  double? _last;
  double _settled = 0;
  double _speed = 0;
  double _down = double.negativeInfinity;
  double _counted = double.negativeInfinity;
  bool _isDown = false;

  int count = 0;

  /// Returns true when this reading completes a rep.
  bool add(Duration at, double x, double y, double z) {
    final t = at.inMicroseconds / 1e6;
    final last = _last;
    _last = t;
    if (last == null) {
      _gx = x;
      _gy = y;
      _gz = z;
      return false;
    }
    final dt = min(.1, t - last);
    if (dt <= 0) return false;
    // Gravity is what stays the same, whichever way the phone lies.
    final keep = exp(-dt / 2.5);
    _gx = _gx * keep + x * (1 - keep);
    _gy = _gy * keep + y * (1 - keep);
    _gz = _gz * keep + z * (1 - keep);
    final g = sqrt(_gx * _gx + _gy * _gy + _gz * _gz);
    if (g < 5) return false;
    final up = (x * _gx + y * _gy + z * _gz) / g - g;
    _speed = _speed * exp(-dt / _memory) + up * dt;
    // The first moment is spent finding which way is down.
    _settled += dt;
    if (_settled < 1) {
      _speed = 0;
      return false;
    }
    if (_speed < -_moving && !_isDown) {
      _isDown = true;
      _down = t;
    } else if (_speed > _moving && _isDown) {
      _isDown = false;
      if (t - _down >= .2 && t - _counted >= _shortest) {
        _counted = t;
        count++;
        return true;
      }
    }
    return false;
  }
}

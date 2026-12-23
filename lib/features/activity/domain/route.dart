import 'dart:convert';
import 'dart:math';

class RoutePoint {
  const RoutePoint(this.lat, this.lng, this.at, {this.starts = false});

  final double lat;
  final double lng;
  final DateTime at;

  /// First point after a pause or a lost signal: no line leads to it.
  final bool starts;
}

/// The path of a walk or run, cleaned of what GPS gets wrong. Pure.
class WalkRoute {
  WalkRoute([List<RoutePoint>? points]) : points = points ?? [];

  static WalkRoute? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return WalkRoute([
        for (final p in (jsonDecode(raw) as List).cast<List<dynamic>>())
          RoutePoint(
            (p[0] as num).toDouble(),
            (p[1] as num).toDouble(),
            DateTime.fromMillisecondsSinceEpoch((p[2] as num).toInt() * 1000),
            starts: p[3] == 1,
          ),
      ]);
    } catch (_) {
      return null;
    }
  }

  final List<RoutePoint> points;

  /// Metres of uncertainty beyond which a reading is worse than none.
  static const _worst = 30.0;

  /// Standing still, GPS wanders by a few metres; that is not walking.
  static const _smallest = 8.0;

  /// Metres a second. Faster than this on foot is a jump in the signal.
  static const _fastest = 9.0;
  static const _lostAfter = Duration(seconds: 60);

  bool _break = false;

  /// The next point begins a new line, e.g. after a pause.
  void lift() => _break = true;

  /// Whether the reading was kept.
  bool add(double lat, double lng, DateTime at, {required double accuracy}) {
    if (accuracy > _worst) return false;
    if (points.isEmpty || _break) {
      points.add(RoutePoint(lat, lng, at, starts: true));
      _break = false;
      return true;
    }
    final last = points.last;
    final gone = at.difference(last.at);
    if (gone <= Duration.zero) return false;
    final metres = distance(last.lat, last.lng, lat, lng);
    // Ask for a clearer move when the reading is vague.
    if (metres < max(_smallest, accuracy * .7)) return false;
    final speed = metres / (gone.inMilliseconds / 1000);
    if (speed > _fastest) return false;
    points.add(RoutePoint(lat, lng, at, starts: gone > _lostAfter));
    return true;
  }

  double get metres {
    var sum = 0.0;
    for (var i = 1; i < points.length; i++) {
      if (!points[i].starts) sum += _between(i);
    }
    return sum;
  }

  /// Time taken for each full kilometre.
  List<Duration> get kilometres {
    final out = <Duration>[];
    var covered = 0.0;
    var spent = 0.0; // seconds in this kilometre
    for (var i = 1; i < points.length; i++) {
      if (points[i].starts) continue;
      var metres = _between(i);
      var seconds =
          points[i].at.difference(points[i - 1].at).inMilliseconds / 1000;
      while (covered + metres >= 1000) {
        final part = (1000 - covered) / metres;
        out.add(Duration(seconds: (spent + seconds * part).round()));
        seconds *= 1 - part;
        metres -= 1000 - covered;
        covered = 0;
        spent = 0;
      }
      covered += metres;
      spent += seconds;
    }
    return out;
  }

  double _between(int i) => distance(
        points[i - 1].lat,
        points[i - 1].lng,
        points[i].lat,
        points[i].lng,
      );

  String encode() => jsonEncode([
        for (final p in points)
          [
            double.parse(p.lat.toStringAsFixed(5)),
            double.parse(p.lng.toStringAsFixed(5)),
            p.at.millisecondsSinceEpoch ~/ 1000,
            p.starts ? 1 : 0,
          ],
      ]);

  /// Metres between two places.
  static double distance(double lat1, double lng1, double lat2, double lng2) {
    double rad(double d) => d * pi / 180;
    final a = pow(sin(rad(lat2 - lat1) / 2), 2) +
        cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(rad(lng2 - lng1) / 2), 2);
    return 2 * 6371000 * asin(min(1, sqrt(a)));
  }

  /// "6:30" for a kilometre, or null when there is too little to judge.
  static String? pace(double metres, Duration time) {
    if (metres < 100) return null;
    final seconds = (time.inSeconds / (metres / 1000)).round();
    if (seconds > 3600) return null;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}

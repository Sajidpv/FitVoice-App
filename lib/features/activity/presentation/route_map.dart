import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/route.dart';

/// Where the map pictures come from. OpenStreetMap's own server is for light
/// use: before a public release, get a map provider and pass its address with
/// --dart-define=MAP_TILES=https://.../{z}/{x}/{y}.png
abstract final class MapTiles {
  static const _url = String.fromEnvironment(
    'MAP_TILES',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// Pictures seen once are kept, so that familiar routes show offline too.
  static const _kept = Duration(days: 180);
  static const _space = 200 * 1000 * 1000;
  static MapCachingProvider? _saved;

  static Future<void> prepare() async {
    if (kIsWeb || _saved != null) return; // browsers keep their own copies
    try {
      _saved = BuiltInMapCachingProvider.getOrCreateInstance(
        // Not the system's cache folder, which it may empty.
        cacheDirectory: '${(await getApplicationSupportDirectory()).path}/map',
        maxCacheSize: _space,
        overrideFreshAge: _kept,
      );
    } catch (_) {
      // The map still works online.
      _saved = const DisabledMapCachingProvider();
    }
  }

  static TileLayer layer() => TileLayer(
        urlTemplate: _url,
        userAgentPackageName: 'com.sajid.fitvoice',
        maxNativeZoom: 19,
        tileProvider: NetworkTileProvider(
          cachingProvider: _saved,
          // Offline and never seen before: the route is drawn on its own.
          silenceExceptions: true,
        ),
      );
}

/// The route on a street map. With [live] it follows the walker until they
/// move the map themselves.
class RouteMap extends StatefulWidget {
  const RouteMap({super.key, required this.route, this.live = false});

  final WalkRoute route;
  final bool live;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _controller = MapController();
  bool _ready = false;
  bool _following = true;
  int _shown = 0;

  List<LatLng> get _points =>
      [for (final p in widget.route.points) LatLng(p.lat, p.lng)];

  @override
  void initState() {
    super.initState();
    MapTiles.prepare().whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    final points = widget.route.points;
    if (!widget.live || !_ready || points.length == _shown) return;
    _shown = points.length;
    if (!_following) return;
    final last = LatLng(points.last.lat, points.last.lng);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.move(last, _controller.camera.zoom);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// One line for each stretch without a pause.
  List<List<LatLng>> get _lines {
    final lines = <List<LatLng>>[];
    for (final p in widget.route.points) {
      if (p.starts || lines.isEmpty) lines.add([]);
      lines.last.add(LatLng(p.lat, p.lng));
    }
    return [for (final l in lines) if (l.length > 1) l];
  }

  void _recentre() {
    setState(() => _following = true);
    final last = _points.last;
    _controller.move(last, 17);
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    if (!_ready || points.isEmpty) return const SizedBox.expand();
    CircleMarker dot(LatLng at, Color color) => CircleMarker(
          point: at,
          radius: 9,
          color: color,
          borderColor: Colors.white,
          borderStrokeWidth: 3,
        );
    final wholeRoute = points.toSet().length > 1 && !widget.live;
    return Semantics(
      label: 'Map of the route, '
          '${(widget.route.metres / 1000).toStringAsFixed(2)} kilometres',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                backgroundColor: const Color(0xFFE1E6ED),
                initialCenter: points.last,
                initialZoom: 17,
                minZoom: 3,
                maxZoom: 19,
                initialCameraFit: wholeRoute
                    ? CameraFit.coordinates(
                        coordinates: points,
                        padding: const EdgeInsets.all(36),
                        maxZoom: 17,
                      )
                    : null,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onPositionChanged: (_, byHand) {
                  if (byHand && widget.live && _following) {
                    setState(() => _following = false);
                  }
                },
              ),
              children: [
                MapTiles.layer(),
                PolylineLayer(
                  polylines: [
                    for (final line in _lines)
                      Polyline(
                        points: line,
                        color: Plate.blue,
                        strokeWidth: 6,
                        borderColor: Colors.white,
                        borderStrokeWidth: 2,
                      ),
                  ],
                ),
                CircleLayer(
                  circles: [
                    dot(points.first, Plate.ink),
                    dot(points.last, widget.live ? Plate.blue : Plate.green),
                  ],
                ),
                // Required by the map's licence.
                SimpleAttributionLayer.singleLink(
                  text: 'OpenStreetMap contributors',
                  onTap: () => launchUrl(
                    Uri.parse('https://www.openstreetmap.org/copyright'),
                  ),
                ),
              ],
            ),
            if (widget.live && !_following)
              Positioned(
                left: 12,
                bottom: 12,
                child: FilledButton.icon(
                  onPressed: _recentre,
                  icon: const Icon(Icons.my_location),
                  label: const Text('Show me'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

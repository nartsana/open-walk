import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/distance_tracker.dart';
import '../core/route.dart';
import '../platform/phone.dart';

LatLng _place(GeoFix fix) => LatLng(fix.latitude, fix.longitude);

/// Forgets the viewed parts of the map.
Future<void> deleteMapCache() =>
    BuiltInMapCachingProvider.getOrCreateInstance().destroy(deleteCache: true);

/// The route, with a map under it only if the user has allowed downloading it.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.route,
    required this.onlineMap,
    this.position,
    this.returnPoint,
    this.onLongPress,
  });

  final List<RoutePoint> route;
  final bool onlineMap;

  /// Where the user is now. If set, the map follows it.
  final GeoFix? position;
  final GeoFix? returnPoint;
  final void Function(double latitude, double longitude)? onLongPress;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _controller = MapController();
  bool _ready = false;
  bool _following = true;

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    if (_following) _goToPosition();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goToPosition() {
    final position = widget.position;
    if (!_ready || position == null) return;
    // The map may not be moved while the screen is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.move(_place(position), _controller.camera.zoom);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final segments = <List<LatLng>>[];
    for (final point in widget.route) {
      if (point.startsSegment || segments.isEmpty) segments.add([]);
      segments.last.add(_place(point.fix));
    }
    final all = [for (final segment in segments) ...segment];
    final position = widget.position;
    final returnPoint = widget.returnPoint;

    Marker marker(LatLng place, IconData icon, Color color) => Marker(
          point: place,
          width: 36,
          height: 36,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Icon(icon, size: 20, color: Colors.white),
          ),
        );

    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: position != null
                ? _place(position)
                : all.firstOrNull ?? const LatLng(0, 0),
            initialZoom: 16,
            minZoom: 3,
            maxZoom: 19,
            initialCameraFit: position == null && all.length > 1
                ? CameraFit.coordinates(
                    coordinates: all,
                    padding: const EdgeInsets.all(36),
                    maxZoom: 17)
                : null,
            backgroundColor: colors.surfaceContainerHighest,
            interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onMapReady: () => _ready = true,
            onPositionChanged: (_, byGesture) {
              if (byGesture && _following) setState(() => _following = false);
            },
            onLongPress: (_, place) =>
                widget.onLongPress?.call(place.latitude, place.longitude),
          ),
          children: [
            if (widget.onlineMap)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                maxNativeZoom: 19,
                // Viewed places are kept on the phone by flutter_map itself.
                tileProvider: NetworkTileProvider(
                  silenceExceptions: true,
                  headers: {
                    'User-Agent':
                        'OpenWalk (+https://github.com/nartsana/open-walk)',
                  },
                ),
              ),
            PolylineLayer(
              polylines: [
                for (final segment in segments)
                  if (segment.length > 1)
                    Polyline(
                      points: segment,
                      strokeWidth: 6,
                      color: const Color(0xFF1F6FEB),
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
              ],
            ),
            MarkerLayer(
              markers: [
                if (all.isNotEmpty)
                  marker(all.first, Icons.flag, const Color(0xFF2E7D5B)),
                if (position == null && all.length > 1)
                  marker(all.last, Icons.stop, const Color(0xFF8A3B2E)),
                if (returnPoint != null)
                  marker(_place(returnPoint), Icons.home,
                      const Color(0xFF8A3B2E)),
                if (position != null)
                  marker(_place(position), Icons.directions_walk,
                      const Color(0xFF1F6FEB)),
              ],
            ),
            if (widget.onlineMap)
              SimpleAttributionWidget(
                source: const Text('OpenStreetMap contributors'),
                onTap: () => Phone.openUrl(Phone.mapCopyright),
              ),
          ],
        ),
        if (position != null && !_following)
          PositionedDirectional(
            end: 16,
            bottom: 40,
            child: FloatingActionButton.small(
              onPressed: () {
                setState(() => _following = true);
                _goToPosition();
              },
              child: const Icon(Icons.my_location),
            ),
          ),
      ],
    );
  }
}

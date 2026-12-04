import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'ox_toast.dart';
import 'section.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// Fallback (lat, lon) coordinates when GeoIP only returns country code.
const Map<String, (double, double)> _kCountryCoords = <String, (double, double)>{
  'de': (51.16, 10.45), 'nl': (52.13, 5.29),  'ch': (46.82, 8.23),  'se': (60.13, 18.64),
  'fi': (61.92, 25.75), 'no': (60.47, 8.47),  'dk': (56.26, 9.50),  'gb': (55.38, -3.44),
  'fr': (46.23, 2.21),  'at': (47.52, 14.55), 'be': (50.50, 4.47),  'lu': (49.82, 6.13),
  'is': (64.96, -19.02),'ie': (53.14, -7.69), 'pl': (51.92, 19.15), 'cz': (49.82, 15.47),
  'es': (40.46, -3.75), 'it': (41.87, 12.57), 'ro': (45.94, 24.97), 'bg': (42.73, 25.49),
  'ee': (58.60, 25.01), 'lv': (56.88, 24.60), 'lt': (55.17, 23.88), 'sk': (48.67, 19.70),
  'hu': (47.16, 19.50), 'ca': (56.13, -106.35),'us': (39.83, -98.58),'sg': (1.35, 103.82),
  'jp': (36.20, 138.25),'au': (-25.27, 133.78),'tr': (38.96, 35.24), 'ua': (48.38, 31.17),
  'br': (-14.24, -51.93),'in': (20.59, 78.96), 'hk': (22.32, 114.17),'kr': (35.91, 127.77),
  'ae': (23.42, 53.85), 'pt': (39.40, -8.22), 'gr': (39.07, 21.82), 'ir': (32.43, 53.69),
  'za': (-30.56, 22.94),'mx': (23.63, -102.55),'nz': (-40.90, 174.89),'tw': (23.70, 120.96),
};

/// Section 1: My Location.
/// - Disconnected: locks map and prompts to connect first (never leaks real IP).
/// - Connected: plots exact live VPN exit (lat, lon), City, Country, Exit IP & ISP
///   on a real Web Mercator tile map (City / Region / World) with automatic offline
///   vector map fallback.
class MyLocationCard extends StatefulWidget {
  const MyLocationCard({super.key, required this.controller});

  final CoreController controller;

  @override
  State<MyLocationCard> createState() => _MyLocationCardState();
}

class _MyLocationCardState extends State<MyLocationCard> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));

  void _syncPulse(bool active) {
    // Keep pin crisp without burning 60fps continuous map repaints on desktop/mobile.
    if (_pulse.isAnimating) _pulse.stop();
    if (active && _pulse.value != 0.45) {
      _pulse.value = 0.45;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final connected = c.state == CoreState.connected;
    final cc = (c.connectedCountryCode ?? '').toLowerCase();
    final fallbackCoords = _kCountryCoords[cc];
    final hasExactCoords = c.connectedLat != null && c.connectedLon != null;
    final pinLat = c.connectedLat ?? fallbackCoords?.$1;
    final pinLon = c.connectedLon ?? fallbackCoords?.$2;
    final dark = Ox.darkMode;
    final activeRoute = Choices.protocols[c.activeProtocol ?? c.settings.protocol] ?? 'Auto';
    final countryText = c.connectedCountryLabel ?? (cc.isNotEmpty ? cc.toUpperCase() : (c.locationUnavailable ? 'Location temporarily unavailable' : 'Locating…'));
    final cityText = (c.connectedCity ?? '').trim();
    final locationHeadline = cityText.isNotEmpty ? '$cityText, $countryText' : countryText;
    final ipText = (c.connectedIp ?? c.edge ?? '').trim();
    final allowNetworkTiles = c.backend.platformLabel != 'test';
    final showTileMap = allowNetworkTiles;
    final mapLat = connected && pinLat != null ? pinLat : 38.0;
    final mapLon = connected && pinLon != null ? pinLon : 22.0;
    final tileZoom = connected && pinLat != null ? (hasExactCoords ? 6 : 5) : 2;

    _syncPulse(connected && pinLat != null && pinLon != null);

    return OxTile(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                connected ? Icons.public_rounded : Icons.location_off_rounded,
                size: 20,
                color: connected ? Ox.ok : Ox.secondary,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text('My Location', style: Ox.headline(20, weight: FontWeight.w600)),
              ),
              if (connected) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: c.locationBusy ? null : c.refreshLocation,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: c.locationBusy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF3B82F6)),
                          )
                        : Icon(Icons.refresh_rounded, size: 17, color: Ox.secondary),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: connected
                      ? Ox.ok.withValues(alpha: 0.14)
                      : (dark ? const Color(0xFF161D2C) : const Color(0xFFF1F5F9)),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: connected ? Ox.ok.withValues(alpha: 0.45) : Ox.hairline,
                  ),
                ),
                child: Text(
                  connected ? 'Protected' : 'Not Connected',
                  style: Ox.body(11.5, weight: FontWeight.w600, color: connected ? Ox.ok : Ox.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 216,
              width: double.infinity,
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF07101E) : const Color(0xFFE7F0FB),
                border: Border.all(color: Ox.hairline),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Base layer: static cached vector world map (paints once, zero 60fps polygon redraws)
                  RepaintBoundary(
                    child: CustomPaint(
                      isComplex: true,
                      willChange: false,
                      painter: _RealisticWorldMapPainter(
                        dark: dark,
                        connected: connected && !showTileMap,
                        pinLat: pinLat,
                        pinLon: pinLon,
                        pulse: 0.0,
                      ),
                    ),
                  ),
                  // Exact Web Mercator slippy-tile map centered pixel-accurately on (pinLat, pinLon)
                  if (showTileMap)
                    RepaintBoundary(
                      child: _ExactSlippyTileMap(
                        lat: mapLat,
                        lon: mapLon,
                        zoom: tileZoom,
                        dark: dark,
                      ),
                    ),
                  // Illuminated country highlight + live radar pin (RepaintBoundary + direct repaint listenable)
                  if (connected && pinLat != null && pinLon != null)
                    IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _CenterPinBeaconPainter(
                            dark: dark,
                            pulseListenable: _pulse,
                          ),
                        ),
                      ),
                    ),
                  // Top-right illuminated country badge (replaces City/Region/World)
                  if (connected && countryText.isNotEmpty)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xE6050B16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Ox.ok.withValues(alpha: 0.55)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (cc.isNotEmpty) ...[
                              CountryFlag(code: cc, size: 15),
                              const SizedBox(width: 6),
                            ],
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 165),
                              child: Text(
                                countryText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Ox.body(11.5, weight: FontWeight.w700, color: const Color(0xFFF4F6FA)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Bottom-left exact coordinates badge
                  if (connected && pinLat != null && pinLon != null)
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: dark ? const Color(0xDD060B15) : const Color(0xEEF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Ox.ok.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Ox.ok,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${pinLat.toStringAsFixed(4)}°, ${pinLon.toStringAsFixed(4)}°',
                              style: Ox.code(10.5, weight: FontWeight.w600, color: Ox.ok),
                            ),
                            if (!hasExactCoords) ...[
                              const SizedBox(width: 5),
                              Text(
                                '· Approx',
                                style: Ox.body(10, color: Ox.secondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (!connected)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: const Color(0xE8070A10),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: Ox.hairline),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.public_rounded, size: 16, color: Color(0xFF3B82F6)),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Connect to VPN to pin your live exit location',
                                style: Ox.body(12, color: Ox.secondary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (c.canToggle) ...[
                              const SizedBox(width: 10),
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: c.toggle,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2563EB),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Connect',
                                    style: Ox.body(11.5, weight: FontWeight.w600, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (connected) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (cc.isNotEmpty) ...[
                  CountryFlag(code: cc, size: 28),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        locationHeadline,
                        style: Ox.body(15, weight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (c.locationUnavailable && cc.isEmpty) ? 'Location API currently unavailable · $activeRoute' : 'Active via $activeRoute',
                        style: Ox.body(12, color: Ox.secondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (ipText.isNotEmpty)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: ipText));
                      OxToast.show(context, 'Copied IP: $ipText');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: Ox.field,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Ox.hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(ipText, style: Ox.code(11.5, color: Ox.link)),
                          const SizedBox(width: 5),
                          Icon(Icons.copy_rounded, size: 12, color: Ox.tertiary),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

}

/// Renders a pixel-accurate Web Mercator (EPSG:3857) slippy-tile viewport centered
/// precisely on (lat, lon) at [zoom], using CartoDB Dark Matter / Voyager tiles.
/// Gracefully hides any tile that fails to load so the vector map underneath stays intact.
class _ExactSlippyTileMap extends StatelessWidget {
  const _ExactSlippyTileMap({
    required this.lat,
    required this.lon,
    required this.zoom,
    required this.dark,
  });

  final double lat;
  final double lon;
  final int zoom;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final clampedLat = lat.clamp(-85.05112878, 85.05112878);
    final clampedLon = lon.clamp(-180.0, 180.0);
    final nInt = 1 << zoom;
    final n = nInt.toDouble();
    final xFloat = ((clampedLon + 180.0) / 360.0) * n;
    final latRad = clampedLat * math.pi / 180.0;
    final yFloat = (1.0 - math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) / 2.0 * n;
    final tileX = xFloat.floor();
    final tileY = yFloat.floor();
    final fracX = (xFloat - tileX) * 256.0;
    final fracY = (yFloat - tileY) * 256.0;
    // Dark obsidian Black & Blue color matrix for real Google Maps roadmap tiles
    const darkGoogleMapsMatrix = ColorFilter.matrix(<double>[
      -0.82, 0.0, 0.0, 0.0, 218.0,
      0.0, -0.78, 0.0, 0.0, 228.0,
      0.0, 0.0, -0.64, 0.0, 248.0,
      0.0, 0.0, 0.0, 1.0, 0.0,
    ]);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cx = constraints.maxWidth / 2.0;
        final cy = constraints.maxHeight / 2.0;
        final tiles = <Widget>[];

        for (var dy = -1; dy <= 1; dy++) {
          final ty = tileY + dy;
          if (ty < 0 || ty >= nInt) continue;
          for (var dx = -2; dx <= 2; dx++) {
            final tx = ((tileX + dx) % nInt + nInt) % nInt;
            final left = cx - fracX + dx * 256.0;
            final top = cy - fracY + dy * 256.0;
            if (left + 256.0 < 0 || left > constraints.maxWidth) continue;
            if (top + 256.0 < 0 || top > constraints.maxHeight) continue;
            final mt = (tx + ty) % 4;
            final googleUrl = 'https://mt$mt.google.com/vt/lyrs=m&x=$tx&y=$ty&z=$zoom&hl=en';
            final osmUrl = 'https://tile.openstreetmap.org/$zoom/$tx/$ty.png';

            final googleTile = Image.network(
              googleUrl,
              width: 256.0,
              height: 256.0,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Image.network(
                osmUrl,
                width: 256.0,
                height: 256.0,
                fit: BoxFit.fill,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            );

            tiles.add(
              Positioned(
                left: left,
                top: top,
                width: 256.0,
                height: 256.0,
                child: dark ? ColorFiltered(colorFilter: darkGoogleMapsMatrix, child: googleTile) : googleTile,
              ),
            );
          }
        }

        return ClipRect(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              ...tiles,
              Positioned(
                left: 8,
                bottom: 8,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xCC04070E),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF1A2D54)),
                    ),
                    child: Text(
                      'Google Maps',
                      style: Ox.code(9.5, weight: FontWeight.w600, color: const Color(0xFF93C5FD)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Pulsing radar beacon + subtle precision crosshair drawn at the exact center
/// of the Web Mercator tile viewport.
class _CenterPinBeaconPainter extends CustomPainter {
  _CenterPinBeaconPainter({required this.dark, required this.pulseListenable})
      : super(repaint: pulseListenable);

  final bool dark;
  final Animation<double> pulseListenable;

  @override
  void paint(Canvas canvas, Size size) {
    final pulse = pulseListenable.value;
    final c = Offset(size.width / 2, size.height / 2);

    // Bright country/region spotlight illumination on Google Maps
    final spotlightRect = Rect.fromCircle(center: c, radius: 74);
    final spotlight = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          const Color(0xFF22C55E).withValues(alpha: 0.34),
          const Color(0xFF0A6CFF).withValues(alpha: 0.22),
          const Color(0xFF0A6CFF).withValues(alpha: 0.0),
        ],
        stops: const <double>[0.0, 0.52, 1.0],
      ).createShader(spotlightRect);
    canvas.drawCircle(c, 74, spotlight);

    // Crisp illuminated country perimeter ring
    canvas.drawCircle(
      c,
      34,
      Paint()
        ..color = const Color(0xFF3B82F6).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    // Expanding radar pulse ring
    final ringR = 11.0 + pulse * 26.0;
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..color = Ox.ok.withValues(alpha: (1.0 - pulse) * 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Crisp core pin
    canvas.drawCircle(c, 7.2, Paint()..color = const Color(0xFF04070E));
    canvas.drawCircle(c, 5.4, Paint()..color = Ox.ok);
    canvas.drawCircle(c, 2.2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _CenterPinBeaconPainter old) => old.dark != dark || old.pulseListenable != pulseListenable;
}

/// Detailed equirectangular vector world map with 15 realistic landmass silhouettes,
/// graticule lines, and live radar beacon at the exact VPN exit coordinates.
class _RealisticWorldMapPainter extends CustomPainter {
  const _RealisticWorldMapPainter({
    required this.dark,
    required this.connected,
    required this.pinLat,
    required this.pinLon,
    required this.pulse,
  });

  final bool dark;
  final bool connected;
  final double? pinLat;
  final double? pinLon;
  final double pulse;

  static Offset _project(double lat, double lon, Size size) {
    final x = ((lon + 180.0) / 360.0) * size.width;
    final y = ((82.0 - lat) / 142.0) * size.height;
    return Offset(x.clamp(2.0, size.width - 2.0), y.clamp(2.0, size.height - 2.0));
  }

  static const List<List<(double, double)>> _landmasses = <List<(double, double)>>[
    // North America
    [(70, -162), (71, -140), (68, -110), (62, -94), (58, -78), (52, -56), (45, -60), (41, -70), (35, -75), (25, -80), (29, -90), (26, -97), (19, -96), (16, -86), (9, -80), (16, -94), (22, -106), (32, -117), (40, -124), (49, -125), (58, -137), (61, -150), (60, -165)],
    // Greenland
    [(82, -35), (78, -18), (68, -24), (60, -44), (66, -54), (76, -68), (82, -52)],
    // South America
    [(11, -75), (10, -62), (5, -52), (-5, -35), (-14, -39), (-23, -43), (-34, -53), (-42, -64), (-54, -68), (-53, -74), (-40, -73), (-20, -71), (-5, -81), (6, -77)],
    // UK & Ireland
    [(58, -5), (57, -2), (51, 1), (50, -5), (54, -5)],
    // Iceland
    [(66, -24), (66, -14), (64, -14), (64, -22)],
    // Scandinavia
    [(71, 28), (69, 31), (60, 21), (56, 13), (58, 6), (63, 5), (69, 16)],
    // Continental Europe
    [(55, 8), (54, 14), (56, 21), (59, 28), (54, 32), (47, 38), (44, 29), (41, 28), (37, 23), (40, 18), (45, 13), (43, 5), (36, -5), (37, -9), (43, -9), (48, -4), (51, 2)],
    // Africa
    [(36, -6), (37, 10), (32, 15), (31, 32), (22, 37), (12, 44), (11, 51), (2, 45), (-10, 40), (-25, 34), (-34, 25), (-34, 18), (-18, 12), (-5, 12), (4, 9), (5, -4), (14, -17), (28, -13)],
    // Madagascar
    [(-13, 49), (-16, 50), (-25, 47), (-25, 44), (-16, 45)],
    // Arabian Peninsula & Middle East
    [(37, 27), (41, 41), (37, 48), (30, 48), (26, 56), (22, 59), (13, 44), (20, 40), (29, 35), (35, 36)],
    // Asia (Mainland + India + SE Asia)
    [(72, 60), (74, 105), (71, 142), (66, 172), (60, 164), (52, 141), (42, 131), (35, 129), (38, 121), (31, 122), (22, 114), (15, 109), (9, 105), (14, 100), (2, 103), (8, 98), (22, 91), (16, 81), (8, 77), (22, 69), (25, 62), (30, 50), (39, 53), (46, 48), (56, 40), (66, 42)],
    // Japan
    [(45, 142), (41, 141), (35, 140), (31, 131), (34, 130), (38, 139)],
    // Indonesia / Philippines
    [(5, 96), (1, 104), (-6, 106), (-8, 116), (-6, 120), (1, 118), (6, 116)],
    // Australia
    [(-12, 131), (-11, 142), (-20, 149), (-28, 153), (-37, 150), (-38, 141), (-33, 135), (-35, 117), (-22, 114), (-15, 124)],
    // New Zealand
    [(-35, 173), (-38, 178), (-46, 168), (-44, 167), (-40, 174)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: dark ? 0.055 : 0.065)
      ..strokeWidth = 0.7;

    for (var lat = -40.0; lat <= 60.0; lat += 20.0) {
      final y = _project(lat, 0, size).dy;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    for (var lon = -150.0; lon <= 150.0; lon += 30.0) {
      final x = _project(0, lon, size).dx;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    final landFill = Paint()
      ..color = dark ? const Color(0xFF1A2942) : const Color(0xFFBBD0EA)
      ..style = PaintingStyle.fill;
    final landStroke = Paint()
      ..color = dark ? const Color(0xFF2B4268) : const Color(0xFF93B3DA)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    for (final poly in _landmasses) {
      final path = Path();
      for (var i = 0; i < poly.length; i++) {
        final pt = _project(poly[i].$1, poly[i].$2, size);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, landFill);
      canvas.drawPath(path, landStroke);
    }

    if (connected && pinLat != null && pinLon != null) {
      final pin = _project(pinLat!, pinLon!, size);

      // Dual expanding radar rings
      for (final offset in const [0.0, 0.5]) {
        final t = (pulse + offset) % 1.0;
        final r = 6.0 + t * 22.0;
        canvas.drawCircle(
          pin,
          r,
          Paint()
            ..color = Ox.ok.withValues(alpha: (1.0 - t) * 0.65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }

      // Crisp beacon core
      canvas.drawCircle(pin, 5.5, Paint()..color = Ox.ok);
      canvas.drawCircle(
        pin,
        5.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RealisticWorldMapPainter old) =>
      old.dark != dark ||
      old.connected != connected ||
      old.pinLat != pinLat ||
      old.pinLon != pinLon ||
      old.pulse != pulse;
}

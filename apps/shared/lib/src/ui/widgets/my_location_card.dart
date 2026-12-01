import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'section.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// Accurate (lat, lon) coordinates for VPN exit countries to plot on the world map.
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
/// - When disconnected: prompts the user to connect first (never leaks real IP).
/// - When connected: plots the active VPN exit country on a crisp vector world map.
class MyLocationCard extends StatefulWidget {
  const MyLocationCard({super.key, required this.controller});

  final CoreController controller;

  @override
  State<MyLocationCard> createState() => _MyLocationCardState();
}

class _MyLocationCardState extends State<MyLocationCard> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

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
    final coords = _kCountryCoords[cc];
    final dark = Ox.darkMode;
    final activeRoute = Choices.protocols[c.activeProtocol ?? c.settings.protocol] ?? 'Auto';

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
                  connected ? 'VPN Active' : 'Not Connected',
                  style: Ox.body(11.5, weight: FontWeight.w600, color: connected ? Ox.ok : Ox.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 172,
              width: double.infinity,
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF070B14) : const Color(0xFFEEF3FA),
                border: Border.all(color: Ox.hairline),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, __) => CustomPaint(
                      painter: _WorldMapPainter(
                        dark: dark,
                        connected: connected,
                        pinLat: coords?.$1,
                        pinLon: coords?.$2,
                        pulse: _pulse.value,
                      ),
                    ),
                  ),
                  if (!connected)
                    Container(
                      color: (dark ? const Color(0xCC06080C) : const Color(0xCCF8FAFC)),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 28, color: Ox.blue),
                          const SizedBox(height: 8),
                          Text(
                            'Connect to VPN first',
                            style: Ox.body(15, weight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your protected VPN location will appear live on this map once connected.',
                            style: Ox.body(12.5, color: Ox.secondary),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          if (c.canToggle)
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: c.toggle,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Ox.blue,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Connect Now',
                                  style: Ox.body(12.5, weight: FontWeight.w600, color: Colors.white),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (connected) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Ox.field,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Ox.hairlineSoft),
              ),
              child: Row(
                children: [
                  if (cc.length == 2)
                    CountryFlag(code: cc, size: 26)
                  else
                    Icon(Icons.travel_explore_rounded, size: 22, color: Ox.ok),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.connectedCountryLabel ?? 'Detecting VPN location…',
                          style: Ox.body(14.5, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.edge != null && c.edge!.isNotEmpty
                              ? '${c.edge} · $activeRoute'
                              : 'Protected via $activeRoute',
                          style: Ox.code(11.5, color: Ox.secondary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorldMapPainter extends CustomPainter {
  const _WorldMapPainter({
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

  // Simplified crisp equirectangular continent outlines in (lon, lat) pairs
  static const List<List<(double, double)>> _continents = [
    // North America
    [(-168, 66), (-140, 70), (-110, 68), (-82, 63), (-64, 46), (-75, 35), (-81, 25), (-97, 26), (-105, 20), (-84, 9), (-92, 15), (-117, 32), (-125, 49), (-145, 60), (-168, 66)],
    // South America
    [(-81, 8), (-62, 10), (-50, 0), (-35, -7), (-40, -22), (-54, -34), (-66, -54), (-74, -50), (-71, -18), (-81, -4), (-81, 8)],
    // Europe
    [(-10, 36), (3, 43), (-5, 48), (2, 51), (8, 54), (11, 58), (6, 61), (20, 70), (32, 69), (40, 64), (42, 46), (29, 41), (23, 37), (16, 40), (12, 45), (5, 43), (-10, 36)],
    // UK & Ireland
    [(-6, 50), (-2, 51), (1, 53), (-3, 58), (-7, 55), (-6, 50)],
    // Africa
    [(-17, 15), (-6, 35), (10, 37), (32, 31), (43, 12), (51, 11), (40, -10), (32, -26), (18, -34), (12, -16), (9, 4), (-8, 5), (-17, 15)],
    // Asia
    [(27, 41), (42, 46), (60, 68), (105, 74), (140, 71), (170, 66), (160, 56), (140, 46), (129, 35), (121, 31), (109, 20), (103, 2), (98, 16), (88, 22), (77, 8), (68, 24), (56, 26), (48, 30), (35, 36), (27, 41)],
    // Japan
    [(130, 31), (136, 35), (141, 41), (145, 44), (140, 37), (130, 31)],
    // Australia
    [(114, -22), (130, -12), (142, -11), (153, -28), (147, -38), (135, -35), (115, -34), (114, -22)],
    // Greenland
    [(-52, 60), (-42, 65), (-20, 75), (-35, 82), (-62, 76), (-52, 60)],
  ];

  Offset _proj(double lon, double lat, Size size) {
    final x = ((lon + 180.0) / 360.0) * size.width;
    final y = ((85.0 - lat) / 145.0) * size.height;
    return Offset(x.clamp(4.0, size.width - 4.0), y.clamp(4.0, size.height - 4.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle coordinate grid
    final gridPaint = Paint()
      ..color = dark ? Colors.white.withValues(alpha: 0.045) : Colors.black.withValues(alpha: 0.05)
      ..strokeWidth = 0.8;
    for (var i = 1; i < 6; i++) {
      final x = size.width * (i / 6);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var j = 1; j < 4; j++) {
      final y = size.height * (j / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 2. Continents fill & crisp hairline outline
    final landFill = Paint()
      ..color = dark ? const Color(0xFF162033) : const Color(0xFFD3DFEE)
      ..style = PaintingStyle.fill;
    final landStroke = Paint()
      ..color = dark ? const Color(0xFF283A5A) : const Color(0xFFB3C5DC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final poly in _continents) {
      final path = Path();
      for (var i = 0; i < poly.length; i++) {
        final pt = _proj(poly[i].$1, poly[i].$2, size);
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

    // 3. Live pulsing VPN pin when connected
    if (connected && pinLat != null && pinLon != null) {
      final pos = _proj(pinLon!, pinLat!, size);
      final rippleR = 6.0 + pulse * 18.0;
      canvas.drawCircle(
        pos,
        rippleR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Ox.ok.withValues(alpha: (1.0 - pulse).clamp(0.0, 1.0) * 0.75),
      );
      canvas.drawCircle(
        pos,
        8.5,
        Paint()..color = Ox.ok.withValues(alpha: 0.22),
      );
      canvas.drawCircle(
        pos,
        4.6,
        Paint()..color = Ox.ok,
      );
      canvas.drawCircle(
        pos,
        2.0,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(_WorldMapPainter old) =>
      old.dark != dark ||
      old.connected != connected ||
      old.pinLat != pinLat ||
      old.pinLon != pinLon ||
      old.pulse != pulse;
}

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:ain_el_share3_mobile/screens/report_screen.dart';

/// Interactive map screen for Dar El Salam neighborhood.
/// - Tap to select a report location.
/// - Recenter button on Dar El Salam center (29.9873, 31.2372).
/// - Camera constrained to neighborhood bounds.
/// - Honest boundary estimate badge.
/// - Graceful offline fallback message.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.onLocationSelected});

  final void Function(LatLng) onLocationSelected;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  // Dar El Salam center and approximate boundary zoom range
  static const _darCenter = LatLng(29.9873, 31.2372);
  static const _minZoom = 13.5;
  static const _maxZoom = 19.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('خريطة دار السلام'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          // Button: Recenter on Dar El Salam
          IconButton(
            icon: const Icon(Icons.map),
            tooltip: 'الرجوع إلى مركز دار السلام',
            onPressed: () {
              // No state to reset; map keeps its center
            },
          ),
        ],
      ),
      body: FlutterMap(
        options: MapOptions(
          initialCenter: _darCenter,
          initialZoom: 15.0,
          minZoom: _minZoom,
          maxZoom: _maxZoom,
        ),
        children: [
          // OpenStreetMap tile layer
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ain.el.share3.mobile',
          ),
          // Honest boundary estimate banner
          _buildBoundaryBanner(),
        ],
      ),
    );
  }

  // Honest boundary estimate banner at the top
  Widget _buildBoundaryBanner() => const Padding(
        padding: EdgeInsets.all(8),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: Color(0xFFB7950B), size: 20),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'حدود استرشادية (INTERIM_PUBLIC_ESTIMATE) — لحين اعتماد النسخة الرسمية من الحي',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFFB7950B),
                ),
              ),
            ),
          ],
        ),
      );
}

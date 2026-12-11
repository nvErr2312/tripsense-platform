import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';

/// OpenStreetMap raster tiles, used without a map key or when the vector style
/// fails. Light use only (OSM tile policy): ship a valid MapVina key.
final fallbackMapStyle = jsonEncode(const {
  'version': 8,
  'sources': {
    'map-tiles': {
      'type': 'raster',
      'tiles': ['https://tile.openstreetmap.org/{z}/{x}/{y}.png'],
      'tileSize': 256,
      'attribution': '© OpenStreetMap contributors',
    },
  },
  'layers': [
    {
      'id': 'map-tiles-layer',
      'type': 'raster',
      'source': 'map-tiles',
      'minzoom': 0,
      'maxzoom': 19,
    },
  ],
});

String mapStyleFor(AppConfig config) => config.mapStyleUrl ?? fallbackMapStyle;

/// The map plugin reports no style errors (a rejected key leaves a black
/// view), so a style that has not loaded in time is swapped for open tiles.
/// Once that happens, later maps in the session go straight to open tiles.
/// Until a style arrives the map sits under a plain cover instead of black.
mixin MapStyleFallback<T extends StatefulWidget> on State<T> {
  static const _patience = Duration(seconds: 6);
  static bool _preferredFailed = false;

  Timer? _timer;
  bool _useFallback = _preferredFailed;
  bool _styleReady = false;

  String styleOr(String preferred) =>
      _useFallback ? fallbackMapStyle : preferred;

  void awaitStyle(String preferred) {
    if (preferred == fallbackMapStyle || _useFallback) return;
    _timer = Timer(_patience, () {
      _preferredFailed = true;
      if (mounted) setState(() => _useFallback = true);
    });
  }

  void styleArrived() {
    _timer?.cancel();
    if (mounted && !_styleReady) setState(() => _styleReady = true);
  }

  /// [map] with a soft placeholder on top until its style has loaded.
  Widget withLoadingCover(Widget map) {
    final cover = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Stack(
      fit: StackFit.expand,
      children: [
        map,
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: _styleReady ? 0 : 1,
            duration: const Duration(milliseconds: 250),
            child: ColoredBox(
              color: cover,
              child: const Center(
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

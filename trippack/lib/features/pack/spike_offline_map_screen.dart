import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import 'maplibre_offline_service.dart';

/// Phase 0 proof screen:
/// Verifies MapLibre GL + OpenFreeMap liberty style, User-Agent header,
/// 4-request concurrency cap, and offline region persistence in airplane mode.
class SpikeOfflineMapScreen extends StatefulWidget {
  const SpikeOfflineMapScreen({super.key});

  @override
  State<SpikeOfflineMapScreen> createState() => _SpikeOfflineMapScreenState();
}

class _SpikeOfflineMapScreenState extends State<SpikeOfflineMapScreen> {
  static const _center = LatLng(12.4244, 75.7382); // Madikeri / Coorg
  String _status = 'Ready. Tap Download test area while online.';
  double _progress = 0;
  bool _busy = false;
  bool _forcedOffline = false;
  List<OfflineRegion> _regions = const [];

  @override
  void initState() {
    super.initState();
    _initAndLoadRegions();
  }

  Future<void> _initAndLoadRegions() async {
    await MapLibreOfflineService.ensureConfigured();
    await _refreshRegions();
  }

  Future<void> _refreshRegions() async {
    if (kIsWeb) return;
    try {
      final list = await getListOfRegions();
      if (mounted) setState(() => _regions = list);
    } catch (e) {
      if (mounted) setState(() => _status = 'Could not list regions: $e');
    }
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _progress = 0;
      _status = 'Starting download (User-Agent set, max 4 parallel requests)...';
    });
    try {
      await MapLibreOfflineService.downloadSpikeArea(
        center: _center,
        onEvent: (event) {
          if (!mounted) return;
          if (event is InProgress) {
            setState(() {
              _progress = event.progress / 100.0;
              _status = 'Downloading: ${event.progress.toStringAsFixed(0)}%';
            });
          } else if (event is Success) {
            setState(() {
              _busy = false;
              _progress = 1;
              _status = 'Saved offline ✓ Enable airplane mode, force-close & reopen to verify.';
            });
            _refreshRegions();
          } else if (event is Error) {
            setState(() {
              _busy = false;
              _status = 'Error: ${event.cause.message}';
            });
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = 'Download failed: $e';
        });
      }
    }
  }

  Future<void> _toggleForcedOffline(bool value) async {
    if (kIsWeb) return;
    try {
      await setOffline(value);
      setState(() {
        _forcedOffline = value;
        _status = value
            ? 'MapLibre forced offline mode ON.'
            : 'MapLibre following device network state.';
      });
    } catch (e) {
      setState(() => _status = 'Could not toggle offline switch: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phase 0 · Offline map proof')),
      body: Column(
        children: [
          Expanded(
            child: MapLibreMap(
              styleString: AppConfig.openFreeMapStyleUrl,
              initialCameraPosition: const CameraPosition(
                target: _center,
                zoom: 12,
              ),
              attributionButtonMargins: const Point(8, 8),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_status, style: Theme.of(context).textTheme.bodyMedium),
                  if (_busy) ...[
                    const SizedBox(height: AppTokens.s8),
                    LinearProgressIndicator(value: _progress > 0 ? _progress : null),
                  ],
                  const SizedBox(height: AppTokens.s8),
                  Text(
                    'Saved regions on device: ${_regions.length}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Force MapLibre offline (Android test)'),
                    value: _forcedOffline,
                    onChanged: _toggleForcedOffline,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy ? null : _download,
                          child: const Text('Download test area'),
                        ),
                      ),
                      const SizedBox(width: AppTokens.s12),
                      OutlinedButton(
                        onPressed: _refreshRegions,
                        child: const Text('Refresh'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

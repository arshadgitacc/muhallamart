import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../services/location_service.dart';
import '../theme/purchoony_theme.dart';

/// Result returned when the user confirms a pin on OpenStreetMap.
class PickedMapLocation {
  const PickedMapLocation({
    required this.latitude,
    required this.longitude,
    required this.label,
    required this.source,
  });

  final double latitude;
  final double longitude;
  final String label;
  final LocationSource source;
}

/// Lightweight OpenStreetMap coordinate picker for both customer delivery
/// location selection and shopkeeper storefront latitude/longitude pinning.
/// Uses free OpenStreetMap tiles with zero API keys or billing setup.
class MapLocationPickerScreen extends StatefulWidget {
  const MapLocationPickerScreen({
    super.key,
    required this.initialLatitude,
    required this.initialLongitude,
    required this.initialLabel,
    this.isShopPin = false,
    this.nearbyShops = const [],
    this.hasLocationPermission = false,
  });

  final double initialLatitude;
  final double initialLongitude;
  final String initialLabel;
  final bool isShopPin;
  final List<KiranaShop> nearbyShops;
  final bool hasLocationPermission;

  @override
  State<MapLocationPickerScreen> createState() =>
      _MapLocationPickerScreenState();
}

class _MapLocationPickerScreenState extends State<MapLocationPickerScreen> {
  final MapController _mapController = MapController();
  late final TextEditingController _labelCtrl;

  late LatLng _selectedCenter;
  LocationSource _source = LocationSource.manual;
  bool _isDragging = false;
  bool _locating = false;
  Timer? _addressLookupTimer;
  int _addressLookupGeneration = 0;
  bool _resolvingAddress = false;
  String? _resolvedAddress;
  String? _addressLookupError;

  @override
  void initState() {
    super.initState();
    _selectedCenter = LatLng(widget.initialLatitude, widget.initialLongitude);
    _labelCtrl = TextEditingController(text: widget.initialLabel);
    if (widget.hasLocationPermission) {
      _source = LocationSource.gps;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleAddressLookup(_selectedCenter);
    });
  }

  @override
  void dispose() {
    _addressLookupTimer?.cancel();
    _labelCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _scheduleAddressLookup(LatLng position) {
    final generation = ++_addressLookupGeneration;
    _addressLookupTimer?.cancel();
    setState(() {
      _resolvedAddress = null;
      _addressLookupError = null;
      _resolvingAddress = false;
    });
    _addressLookupTimer = Timer(const Duration(milliseconds: 1300), () {
      _lookupAddress(position, generation);
    });
  }

  Future<void> _lookupAddress(LatLng position, int generation) async {
    if (!mounted || generation != _addressLookupGeneration) return;
    setState(() {
      _resolvingAddress = true;
      _addressLookupError = null;
    });
    try {
      final address = await LocationService.reverseGeocode(
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted || generation != _addressLookupGeneration) return;
      setState(() {
        _resolvedAddress = address;
        _resolvingAddress = false;
      });
    } on Exception catch (error) {
      if (!mounted || generation != _addressLookupGeneration) return;
      debugPrint('OpenStreetMap address lookup failed: $error');
      setState(() {
        _resolvingAddress = false;
        _addressLookupError =
            'Could not find this area. Check your internet or enter a landmark below.';
      });
    }
  }

  List<Marker> _buildShopMarkers() {
    return widget.nearbyShops
        .where((s) => s.latitude != null && s.longitude != null)
        .map(
          (shop) => Marker(
            point: LatLng(shop.latitude!, shop.longitude!),
            width: 140,
            height: 36,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: PurchoonyColors.hairline),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.storefront_rounded,
                      size: 13,
                      color: PurchoonyColors.brandGreen,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        shop.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        )
        .toList();
  }

  Future<void> _recenterWithGps() async {
    setState(() => _locating = true);
    try {
      final result = await LocationService.fetchCurrentForegroundLocation(
        defaultLabel:
            widget.isShopPin ? 'GPS shop entrance' : 'Current GPS location',
      );
      if (!mounted) return;

      if (!result.permissionGranted || result.location == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message ??
                  'Could not get GPS right now. Drag OpenStreetMap manually.',
            ),
          ),
        );
        return;
      }

      final loc = result.location!;
      final target = LatLng(loc.latitude, loc.longitude);
      setState(() {
        _selectedCenter = target;
        _source = LocationSource.gps;
      });
      _mapController.move(target, 17);
      _scheduleAddressLookup(target);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _confirmLocation() {
    Navigator.of(context).pop(
      PickedMapLocation(
        latitude: _selectedCenter.latitude,
        longitude: _selectedCenter.longitude,
        label: _labelCtrl.text.trim().isEmpty
            ? (widget.isShopPin ? 'Pinned shop location' : 'Selected map pin')
            : _labelCtrl.text.trim(),
        source: _source,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isShopPin
              ? 'Pin shop on OpenStreetMap'
              : 'Select delivery location',
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _selectedCenter,
                    initialZoom: 16,
                    maxZoom: 19,
                    minZoom: 4,
                    onPositionChanged: (camera, hasGesture) {
                      setState(() {
                        _selectedCenter = camera.center;
                        if (hasGesture) {
                          _isDragging = true;
                          _source = LocationSource.manual;
                        }
                      });
                    },
                    onMapEvent: (event) {
                      if (event is MapEventMoveEnd) {
                        setState(() => _isDragging = false);
                        _scheduleAddressLookup(_selectedCenter);
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.purchoony.app',
                    ),
                    MarkerLayer(markers: _buildShopMarkers()),
                    const RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution('OpenStreetMap contributors'),
                      ],
                    ),
                  ],
                ),
                // Fixed center pin overlay
                IgnorePointer(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          transform: Matrix4.translationValues(
                            0,
                            _isDragging ? -12 : -4,
                            0,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            widget.isShopPin
                                ? 'Shop entrance here'
                                : 'Deliver here',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          transform: Matrix4.translationValues(
                            0,
                            _isDragging ? -14 : 0,
                            0,
                          ),
                          child: const Icon(
                            Icons.location_pin,
                            size: 46,
                            color: PurchoonyColors.brandGreen,
                          ),
                        ),
                        Container(
                          width: _isDragging ? 10 : 14,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 42),
                      ],
                    ),
                  ),
                ),
                // Foreground GPS recenter button
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: ElevatedButton.icon(
                    onPressed: _locating ? null : _recenterWithGps,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: PurchoonyColors.brandGreen,
                      elevation: 3,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: _locating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded, size: 18),
                    label: Text(_locating ? 'Locating...' : 'Use GPS'),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border:
                    Border(top: BorderSide(color: PurchoonyColors.hairline)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'OpenStreetMap · Lat ${_selectedCenter.latitude.toStringAsFixed(5)} · '
                    'Lng ${_selectedCenter.longitude.toStringAsFixed(5)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: PurchoonyColors.brandGreen,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: PurchoonyColors.brandGreen.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          color: PurchoonyColors.brandGreen,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'AREA AROUND PIN',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: PurchoonyColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _resolvingAddress
                                    ? 'Finding nearby area...'
                                    : _resolvedAddress ??
                                        _addressLookupError ??
                                        'Move the map and pause to find the area.',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: PurchoonyColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_resolvingAddress)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else if (_resolvedAddress != null)
                          TextButton(
                            onPressed: () {
                              _labelCtrl.text = _resolvedAddress!;
                            },
                            child: const Text('Use area'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _labelCtrl,
                    decoration: InputDecoration(
                      labelText: widget.isShopPin
                          ? 'Shop landmark / street'
                          : 'Area or landmark label',
                      helperText: 'Add a house, building, or delivery landmark',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _confirmLocation,
                      child: Text(
                        widget.isShopPin
                            ? 'Confirm Shop Location'
                            : 'Confirm Location',
                      ),
                    ),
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

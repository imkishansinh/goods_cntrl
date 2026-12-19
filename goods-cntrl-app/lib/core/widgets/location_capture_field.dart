import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../utils/external_launcher.dart';

class CapturedGpsLocation {
  const CapturedGpsLocation({
    required this.latitude,
    required this.longitude,
  });

  final double latitude;
  final double longitude;

  String get formatted =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  String get googleMapsUrl =>
      'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
}

class LocationCaptureField extends StatefulWidget {
  const LocationCaptureField({
    super.key,
    required this.location,
    required this.onLocationCaptured,
    this.isRequired = true,
    this.label = 'Current Business GPS Location',
  });

  final CapturedGpsLocation? location;
  final ValueChanged<CapturedGpsLocation> onLocationCaptured;
  final bool isRequired;
  final String label;

  @override
  State<LocationCaptureField> createState() => _LocationCaptureFieldState();
}

class _LocationCaptureFieldState extends State<LocationCaptureField> {
  bool _capturing = false;

  Future<void> _capture(FormFieldState<CapturedGpsLocation> field) async {
    setState(() => _capturing = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Location services are turned off. Please enable GPS in device settings.',
              ),
            ),
          );
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Location permission is required to capture your business GPS location.',
              ),
              action: permission == LocationPermission.deniedForever
                  ? SnackBarAction(
                      label: 'Settings',
                      onPressed: Geolocator.openAppSettings,
                    )
                  : null,
            ),
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final captured = CapturedGpsLocation(
        latitude: pos.latitude,
        longitude: pos.longitude,
      );
      widget.onLocationCaptured(captured);
      field.didChange(captured);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not capture GPS location: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return FormField<CapturedGpsLocation>(
      initialValue: widget.location,
      validator: (val) {
        final effective = widget.location ?? val;
        if (widget.isRequired && effective == null) {
          return 'Please capture your current GPS location';
        }
        return null;
      },
      builder: (field) {
        final loc = widget.location;
        final hasError = field.hasError;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasError
                      ? colorScheme.error
                      : colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        loc != null
                            ? Icons.my_location_rounded
                            : Icons.location_searching_rounded,
                        size: 20,
                        color: loc != null
                            ? Colors.green
                            : colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.label}${widget.isRequired ? ' *' : ''}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (loc != null)
                        TextButton.icon(
                          onPressed: () =>
                              launchExternalUrl(context, loc.googleMapsUrl),
                          icon: const Icon(Icons.map_outlined, size: 16),
                          label: const Text('Maps'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    loc != null
                        ? 'Captured: ${loc.formatted}'
                        : 'Tap below to record your store / office coordinates.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: _capturing ? null : () => _capture(field),
                      icon: _capturing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.gps_fixed_rounded, size: 18),
                      label: Text(
                        _capturing
                            ? 'Capturing GPS...'
                            : (loc == null
                                  ? 'Capture Current Location'
                                  : 'Update Current Location'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  field.errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../ble/device_mapping.dart' show MappingException;
import '../../core/api_error.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// Message for the user of a failed server or Bluetooth step.
String deviceErrorText(Object e) => switch (e) {
  ApiError(:final fieldErrors, :final message) =>
    fieldErrors.isEmpty
        ? message
        : fieldErrors.values.expand((m) => m).join(' '),
  MappingException(:final message) => message,
  _ => 'Something went wrong. Please try again.',
};

String signalText(int rssi) => rssi >= -60
    ? 'Strong signal'
    : rssi >= -75
    ? 'Medium signal'
    : 'Weak signal';

/// One line of a list to choose from: a device type or a nearby device.
class DeviceChoice extends StatelessWidget {
  const DeviceChoice({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final String title, subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      selected: selected,
      child: AquaCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    subtitle,
                    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.circle_outlined,
              color: selected ? Aqua.primary : Aqua.outlineVariant,
            ),
          ],
        ),
      ),
    ),
  );
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';

/// The tank fields shared by the Add site and Edit site dialogs. Put
/// [fields] inside a [Form]; read [value] after it validates. All but the
/// height are required.
class TankFields {
  TankFields([TankInfo tank = const TankInfo()])
    : _type = tank.type,
      _sensors = tank.sensorCount,
      _height = TextEditingController(text: tank.heightCm?.toString() ?? ''),
      _capacity = TextEditingController(text: tank.capacityL?.toString() ?? '');

  String? _type;
  int? _sensors;
  final TextEditingController _height, _capacity;

  TankInfo get value => TankInfo(
    type: _type,
    heightCm: int.tryParse(_height.text),
    capacityL: int.tryParse(_capacity.text),
    sensorCount: _sensors,
  );

  List<Widget> fields() => [
    DropdownButtonFormField<String>(
      key: const Key('tankType'),
      initialValue: _type,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Tank type'),
      items: [
        for (final e in TankInfo.types.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
        // A type this app version does not know: keep it.
        if (_type != null && !TankInfo.types.containsKey(_type))
          DropdownMenuItem(value: _type, child: Text(_type!)),
      ],
      onChanged: (v) => _type = v,
      validator: (v) => v == null ? 'Choose the tank type.' : null,
    ),
    const SizedBox(height: 12),
    _number(
      'tankHeight',
      _height,
      'Tank height (optional)',
      'cm',
      TankInfo.heightError,
    ),
    const SizedBox(height: 12),
    _number(
      'tankCapacity',
      _capacity,
      'Capacity',
      'litres',
      (l) => l == null ? 'Enter the capacity.' : TankInfo.capacityError(l),
    ),
    const SizedBox(height: 12),
    DropdownButtonFormField<int>(
      key: const Key('tankSensors'),
      initialValue: _sensors,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Number of sensors'),
      items: [
        for (var n = 1; n <= TankInfo.maxSensors; n++)
          DropdownMenuItem(value: n, child: Text('$n')),
        if (_sensors != null &&
            (_sensors! < 1 || _sensors! > TankInfo.maxSensors))
          DropdownMenuItem(value: _sensors, child: Text('$_sensors')),
      ],
      onChanged: (v) => _sensors = v,
      validator: (v) => v == null ? 'Choose the number of sensors.' : null,
    ),
  ];

  Widget _number(
    String key,
    TextEditingController controller,
    String label,
    String unit,
    String? Function(int?) check,
  ) => TextFormField(
    key: Key(key),
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(9),
    ],
    decoration: InputDecoration(labelText: label, suffixText: unit),
    validator: (v) => check(int.tryParse(v ?? '')),
  );
}

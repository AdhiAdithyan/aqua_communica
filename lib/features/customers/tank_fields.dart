import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';

/// The tank fields shared by the Add site and Edit site dialogs. Put
/// [fields] inside a [Form]; read [value] after it validates. All but the
/// height are required. Material, shape and width are optional: sites saved
/// before they existed have none.
class TankFields {
  TankFields([TankInfo tank = const TankInfo()])
    : _type = tank.type,
      _sensors = tank.sensorCount,
      _material = tank.material,
      _shape = tank.shape,
      _typeName = TextEditingController(text: tank.typeName ?? ''),
      _materialName = TextEditingController(text: tank.materialName ?? ''),
      _height = TextEditingController(text: tank.heightCm?.toString() ?? ''),
      _width = TextEditingController(text: tank.widthCm?.toString() ?? ''),
      _capacity = TextEditingController(text: tank.capacityL?.toString() ?? '');

  String? _type, _material, _shape;
  int? _sensors;
  final TextEditingController _typeName,
      _materialName,
      _height,
      _width,
      _capacity;

  TankInfo get value => TankInfo(
    type: _type,
    typeName: _type == TankInfo.otherType ? _typeName.text.trim() : null,
    heightCm: int.tryParse(_height.text),
    capacityL: int.tryParse(_capacity.text),
    sensorCount: _sensors,
    material: _material,
    materialName: _material == TankInfo.otherMaterial
        ? _materialName.text.trim()
        : null,
    shape: _shape,
    widthCm: int.tryParse(_width.text),
  );

  /// Frees the controllers. Call from the owning dialog's dispose().
  void dispose() {
    _typeName.dispose();
    _materialName.dispose();
    _height.dispose();
    _width.dispose();
    _capacity.dispose();
  }

  List<Widget> fields() => [
    // Other opens a box for the user's own words.
    StatefulBuilder(
      builder: (context, setState) => Column(
        children: [
          DropdownButtonFormField<String>(
            key: const Key('tankType'),
            initialValue: _type,
            isExpanded: true,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(labelText: 'Tank type'),
            items: [
              for (final e in TankInfo.types.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
              // A type this app version does not know: keep it.
              if (_type != null && !TankInfo.types.containsKey(_type))
                DropdownMenuItem(value: _type, child: Text(_type!)),
            ],
            onChanged: (v) => setState(() => _type = v),
            validator: (v) => v == null ? 'Choose the tank type.' : null,
          ),
          if (_type == TankInfo.otherType) ...[
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('tankTypeName'),
              controller: _typeName,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(TankInfo.maxTypeName),
              ],
              decoration: const InputDecoration(
                labelText: 'Enter the tank type',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter the tank type.' : null,
            ),
          ],
        ],
      ),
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
      autovalidateMode: AutovalidateMode.onUserInteraction,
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
    const SizedBox(height: 12),
    // Other opens a box for the user's own words, as for the tank type.
    StatefulBuilder(
      builder: (context, setState) => Column(
        children: [
          DropdownButtonFormField<String>(
            key: const Key('tankMaterial'),
            initialValue: _material,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Tank material (optional)',
            ),
            items: [
              for (final e in TankInfo.materials.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
              if (_material != null &&
                  !TankInfo.materials.containsKey(_material))
                DropdownMenuItem(value: _material, child: Text(_material!)),
            ],
            onChanged: (v) => setState(() => _material = v),
          ),
          if (_material == TankInfo.otherMaterial) ...[
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('tankMaterialName'),
              controller: _materialName,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(TankInfo.maxMaterialName),
              ],
              decoration: const InputDecoration(
                labelText: 'Enter the tank material',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter the tank material.' : null,
            ),
          ],
        ],
      ),
    ),
    const SizedBox(height: 12),
    // The width label follows the shape: a cylinder has a diameter.
    StatefulBuilder(
      builder: (context, setState) => Column(
        children: [
          DropdownButtonFormField<String>(
            key: const Key('tankShape'),
            initialValue: _shape,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Tank shape (optional)',
            ),
            items: [
              for (final e in TankInfo.shapes.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
              if (_shape != null && !TankInfo.shapes.containsKey(_shape))
                DropdownMenuItem(value: _shape, child: Text(_shape!)),
            ],
            onChanged: (v) => setState(() => _shape = v),
          ),
          const SizedBox(height: 12),
          _number(
            'tankWidth',
            _width,
            _shape == TankInfo.cylindricalShape
                ? 'Diameter (optional)'
                : 'Width (optional)',
            'cm',
            TankInfo.widthError,
          ),
        ],
      ),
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

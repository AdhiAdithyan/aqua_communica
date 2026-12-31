// Data shapes. Auth follows the live APK API; the rest follows
// AQUA API Specification v1.1 section 12.

import '../core/api_error.dart';

/// A device uid is used in URLs: a missing one must not turn into "null".
String _deviceUid(Object? v) {
  final s = v == null ? '' : '$v';
  if (s.isEmpty) throw ApiError('Device in the server reply has no uid.');
  return s;
}

/// Server numbers may arrive as numbers or as numeric strings.
int? _int(Object? v) => (v is num ? v : num.tryParse('${v ?? ''}'))?.toInt();

/// A device or site entry that is not a JSON object is a bad response.
Map _map(Object? v) =>
    v is Map ? v : throw const FormatException('Bad server entry.');

enum UserRole {
  superadmin,
  executive,
  dealer,

  /// Works for one dealer, in one district. View-only on the server.
  dealerExecutive,
  production,
  parentUser,
  childUser,

  /// Known to the server, but it gives this role no customer data: neither
  /// app lets it in.
  technician,
  unknown;

  static UserRole parse(String? s) => switch (s) {
    'superadmin' => superadmin,
    'executive' => executive,
    'dealer' => dealer,
    'dealer_executive' => dealerExecutive,
    'production' => production,
    'parent_user' => parentUser,
    'child_user' => childUser,
    'technician' => technician,
    _ => unknown,
  };

  String get label => switch (this) {
    superadmin => 'Super admin',
    executive => 'Company executive',
    dealer => 'Dealer',
    dealerExecutive => 'Dealer executive',
    production => 'Production',
    parentUser => 'Customer',
    childUser => 'Customer (family member)',
    technician => 'Technician',
    unknown => 'User',
  };

  /// Only the production role may create devices (APK create-device).
  bool get canRegisterDevices => this == production;

  /// See and set up the customers allocated to them. A dealer executive does
  /// so for the dealer's customers in their district.
  bool get canManageCustomers =>
      this == dealer || this == executive || this == dealerExecutive;

  /// Customer accounts: the holder (parent_user) and family (child_user).
  bool get isCustomer => this == parentUser || this == childUser;

  /// Start and stop pumps (internet or Bluetooth): staff and customers.
  /// Production only registers devices.
  bool get canControlPumps => canManageCustomers || isCustomer;

  /// Add and rename sites, assign, replace and remove devices, change the pump and
  /// alarm settings and the Receiver pump mode: staff for their customers,
  /// the account holder for their own account. Not family members.
  bool get canEditSites => canManageCustomers || this == parentUser;

  /// Add and remove family members (child_user): staff and the holder.
  bool get canManageFamily => canManageCustomers || this == parentUser;

  /// Hand the own account's tanks and devices to a new owner.
  bool get canTransferOwnership => this == parentUser;
}

class AppUser {
  AppUser({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.role,
  });

  final int id;
  final String email, firstName, lastName;
  final UserRole role;

  String get name {
    final n = '$firstName $lastName'.trim();
    return n.isEmpty ? email : n;
  }

  factory AppUser.fromJson(Map j) => AppUser(
    id: _int(j['id']) ?? 0,
    email: '${j['email'] ?? ''}',
    firstName: '${j['first_name'] ?? ''}',
    lastName: '${j['last_name'] ?? ''}',
    role: UserRole.parse(j['role'] == null ? null : '${j['role']}'),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'first_name': firstName,
    'last_name': lastName,
    'role': switch (role) {
      UserRole.parentUser => 'parent_user',
      UserRole.childUser => 'child_user',
      UserRole.dealerExecutive => 'dealer_executive',
      _ => role.name,
    },
  };
}

class SiteDevice {
  SiteDevice({required this.uid, required this.cls, this.type, this.name});
  final String uid;

  /// TX, RX, GW, FR
  final String cls;
  final String? type, name;

  factory SiteDevice.fromJson(Map j) => SiteDevice(
    uid: _deviceUid(j['uid']),
    cls: '${j['cls'] ?? ''}',
    type: j['type'] as String?,
    name: j['name'] as String?,
  );
}

/// The physical tank at a site. Information only: levels and alerts do not
/// depend on it. The Add and Edit site forms require all but the
/// height; sites saved before that may lack the others.
class TankInfo {
  const TankInfo({
    this.type,
    this.typeName,
    this.heightCm,
    this.capacityL,
    this.sensorCount,
    this.material,
    this.materialName,
    this.shape,
    this.widthCm,
  });

  /// A key of [types].
  final String? type;

  /// The user's own words for a tank of type `other`.
  final String? typeName;
  final int? heightCm, capacityL;

  /// Level probes fitted in the tank, 1–4 (R1–R4).
  final int? sensorCount;

  /// A key of [materials].
  final String? material;

  /// The user's own words for a material of `other`.
  final String? materialName;

  /// A key of [shapes].
  final String? shape;

  /// Width of a rectangular or square tank; the diameter of a cylindrical one.
  final int? widthCm;

  static const types = {
    'overhead': 'Overhead tank',
    'underground': 'Underground tank / sump',
    'ground': 'Ground-level tank',
    'other': 'Other',
  };
  static const otherType = 'other';
  static const maxTypeName = 40;
  static const maxSensors = 4;

  static const materials = {
    'plastic': 'Plastic',
    'concrete': 'Concrete',
    'aluminium': 'Aluminium',
    'steel': 'Steel',
    'fibreglass': 'Fibreglass',
    'brick': 'Brick',
    'other': 'Other',
  };
  static const otherMaterial = 'other';
  static const maxMaterialName = 40;

  static const shapes = {
    'cylindrical': 'Cylindrical',
    'rectangular': 'Rectangular',
    'square': 'Square',
    'other': 'Other',
  };
  static const cylindricalShape = 'cylindrical';

  bool get isEmpty =>
      type == null &&
      heightCm == null &&
      capacityL == null &&
      sensorCount == null &&
      material == null &&
      shape == null &&
      widthCm == null;

  static String? heightError(int? cm) => cm != null && (cm < 10 || cm > 3000)
      ? 'Tank height must be 10–3000 cm.'
      : null;

  static String? widthError(int? cm) => cm != null && (cm < 10 || cm > 3000)
      ? 'Tank width must be 10–3000 cm.'
      : null;

  static String? capacityError(int? l) => l != null && (l < 1 || l > 1000000)
      ? 'Capacity must be 1–1000000 litres.'
      : null;

  /// First problem, or null when the values are in range.
  String? validate() {
    if (type != null && !types.containsKey(type)) return 'Unknown tank type.';
    if ((typeName?.length ?? 0) > maxTypeName) {
      return 'The tank type must be $maxTypeName characters or less.';
    }
    if (material != null && !materials.containsKey(material)) {
      return 'Unknown tank material.';
    }
    if (material == otherMaterial && (materialName ?? '').trim().isEmpty) {
      return 'Enter the tank material.';
    }
    if ((materialName?.length ?? 0) > maxMaterialName) {
      return 'The tank material must be $maxMaterialName characters or less.';
    }
    if (shape != null && !shapes.containsKey(shape)) {
      return 'Unknown tank shape.';
    }
    final n = sensorCount;
    if (n != null && (n < 1 || n > maxSensors)) {
      return 'Number of sensors must be 1–$maxSensors.';
    }
    return heightError(heightCm) ??
        widthError(widthCm) ??
        capacityError(capacityL);
  }

  /// One line for the site page, or null when nothing is set.
  String? get summary => isEmpty
      ? null
      : [
          if (type != null) typeName ?? types[type] ?? type!,
          if (material != null)
            material == otherMaterial
                ? materialName ?? materials[material]!
                : materials[material] ?? material!,
          if (shape != null) shapes[shape] ?? shape!,
          if (heightCm != null) '$heightCm cm high',
          if (widthCm != null) '$widthCm cm wide',
          if (capacityL != null) '$capacityL litres',
          if (sensorCount != null)
            '$sensorCount ${sensorCount == 1 ? 'sensor' : 'sensors'}',
        ].join(' · ');

  factory TankInfo.fromJson(Map? j) => j == null
      ? const TankInfo()
      : TankInfo(
          type: j['type'] as String?,
          typeName: j['type'] == otherType ? _text(j['typeName']) : null,
          heightCm: _int(j['heightCm']),
          capacityL: _int(j['capacityL']),
          sensorCount: _int(j['sensorCount']),
          material: j['material'] as String?,
          materialName: j['material'] == otherMaterial
              ? _text(j['materialName'])
              : null,
          shape: j['shape'] as String?,
          widthCm: _int(j['widthCm']),
        );

  static String? _text(Object? v) {
    final s = '${v ?? ''}'.trim();
    return s.isEmpty ? null : s;
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'typeName': typeName,
    'heightCm': heightCm,
    'capacityL': capacityL,
    'sensorCount': sensorCount,
    'material': material,
    'materialName': material == otherMaterial ? materialName : null,
    'shape': shape,
    'widthCm': widthCm,
  };
}

class Site {
  Site({
    required this.siteId,
    required this.name,
    this.location,
    required this.devices,
    this.tank = const TankInfo(),
  });
  final String siteId, name;
  final String? location;
  final List<SiteDevice> devices;
  final TankInfo tank;

  SiteDevice? byCls(String c) {
    for (final d in devices) {
      if (d.cls == c) return d;
    }
    return null;
  }

  factory Site.fromJson(Map j) {
    final siteId = j['siteId'];
    if (siteId == null || '$siteId'.isEmpty) {
      throw const FormatException('Site without siteId.');
    }
    return Site(
      siteId: '$siteId',
      name: '${j['name'] ?? ''}',
      location: j['location']?.toString(),
      devices: [
        for (final d in (j['devices'] as List? ?? const []))
          SiteDevice.fromJson(_map(d)),
      ],
      tank: TankInfo.fromJson(j['tank'] as Map?),
    );
  }
}

enum PumpPhase { idle, running, stopping, unknown }

class PumpState {
  PumpState(this.phase, this.leftS);
  final PumpPhase phase;
  final int leftS;

  factory PumpState.fromJson(Map? j) =>
      PumpState(switch ('${j?['phase']}'.toUpperCase()) {
        'IDLE' => PumpPhase.idle,
        'RUNNING' => PumpPhase.running,
        'STOPPING' => PumpPhase.stopping,
        _ => PumpPhase.unknown,
      }, _int(j?['leftS']) ?? 0);
}

/// GET /sites/{siteId}/level
class TankLevel {
  TankLevel({
    required this.tx,
    this.lvl,
    this.flow = false,
    this.patFault = false,
    this.lowAlarm = false,
    this.fullFlow = false,
    this.batt,
    this.battMv,
    this.at,
    required this.ageS,
    required this.state,
    required this.pump,
    DateTime? receivedAt,
  }) : receivedAt = receivedAt ?? DateTime.now();

  /// When this phone got the answer: the age grows from here.
  final DateTime receivedAt;

  final String tx;
  final int? lvl;
  final bool flow, patFault, lowAlarm, fullFlow;
  final int? batt, battMv;
  final DateTime? at;
  final int ageS;
  final String state;
  final PumpState pump;

  factory TankLevel.fromJson(Map j, {DateTime? receivedAt}) => TankLevel(
    receivedAt: receivedAt,
    tx: '${j['tx'] ?? ''}',
    lvl: _int(j['lvl']),
    flow: j['flow'] == true,
    patFault: j['patFault'] == true,
    lowAlarm: j['lowAlarm'] == true,
    fullFlow: j['fullFlow'] == true,
    batt: _int(j['batt']),
    battMv: _int(j['battMv']),
    at: j['at'] == null ? null : DateTime.tryParse('${j['at']}'),
    ageS: _int(j['ageS']) ?? 1 << 30,
    state: '${j['state'] ?? 'UNKNOWN'}',
    pump: PumpState.fromJson(j['pump'] as Map?),
  );
}

class DeviceInfo {
  DeviceInfo({
    required this.uid,
    required this.cls,
    this.fw,
    required this.online,
    this.lastSeen,
    this.reporting = true,
    this.warningText,
  });
  final String uid, cls;
  final String? fw;
  final bool online;
  final DateTime? lastSeen;

  /// Something the user should know about the device (a Gateway whose clock
  /// is not set), or null.
  final String? warningText;

  /// False for a device the server gets no data from (a Receiver): offline
  /// there means "not reported", not "failed".
  final bool reporting;

  factory DeviceInfo.fromJson(Map j) => DeviceInfo(
    uid: _deviceUid(j['uid']),
    cls: '${j['cls'] ?? ''}',
    fw: j['fw'] as String?,
    online: j['online'] == true,
    lastSeen: j['lastSeen'] == null
        ? null
        : DateTime.tryParse('${j['lastSeen']}'),
    reporting: j['reporting'] != false,
    warningText: j['warningText'] as String?,
  );
}

class LevelPoint {
  LevelPoint(this.t, this.lvl, this.flow);
  final DateTime t;
  final int? lvl;
  final bool flow;

  factory LevelPoint.fromJson(Map j) => LevelPoint(
    DateTime.tryParse('${j['t']}') ??
        (throw const FormatException('Bad level time.')),
    _int(j['lvl']),
    j['flow'] == true,
  );

  /// Skips a point with no usable time, so one bad point keeps the rest.
  static List<LevelPoint> listFromJson(Iterable items) => [
    for (final p in items)
      if (p is Map && DateTime.tryParse('${p['t']}') != null)
        LevelPoint.fromJson(p),
  ];
}

enum AlertSeverity { info, warning, critical }

class AquaAlert {
  AquaAlert({
    required this.id,
    required this.type,
    required this.severity,
    required this.siteId,
    required this.uid,
    required this.active,
    required this.raisedAt,
    this.clearedAt,
    this.detail,
    this.ackBy,
    this.ackAt,
    this.note,
  });

  final String id, type, siteId, uid;
  final AlertSeverity severity;
  final bool active;
  final DateTime raisedAt;
  final DateTime? clearedAt, ackAt;
  final String? detail, ackBy, note;

  bool get acked => ackAt != null;

  factory AquaAlert.fromJson(Map j) => AquaAlert(
    id: '${j['id']}',
    type: '${j['type']}',
    severity: switch ('${j['severity']}'.toLowerCase()) {
      'critical' => AlertSeverity.critical,
      'warning' => AlertSeverity.warning,
      _ => AlertSeverity.info,
    },
    siteId: '${j['siteId'] ?? ''}',
    uid: '${j['uid'] ?? ''}',
    active: '${j['state']}' == 'ACTIVE',
    raisedAt:
        DateTime.tryParse('${j['raisedAt']}') ??
        (throw const FormatException('Bad alert time.')),
    clearedAt: j['clearedAt'] == null
        ? null
        : DateTime.tryParse('${j['clearedAt']}'),
    detail: j['detail'] as String?,
    ackBy: j['ackBy'] as String?,
    ackAt: j['ackAt'] == null ? null : DateTime.tryParse('${j['ackAt']}'),
    note: j['note'] as String?,
  );

  /// Drops an alert with no usable raisedAt, so the poll keeps the others.
  static List<AquaAlert> listFromJson(Iterable items) => [
    for (final a in items)
      if (a is Map && DateTime.tryParse('${a['raisedAt']}') != null)
        AquaAlert.fromJson(a),
  ];
}

enum CommandState { sent, done, expired }

class CommandStatus {
  CommandStatus({
    required this.cmdId,
    required this.state,
    this.res,
    this.code,
    this.leftS,
  });
  final String cmdId;
  final CommandState state;
  final int? res;
  final String? code;
  final int? leftS;

  factory CommandStatus.fromJson(Map j) => CommandStatus(
    cmdId: '${j['cmdId']}',
    state: switch ('${j['state']}') {
      'DONE' => CommandState.done,
      'EXPIRED' => CommandState.expired,
      _ => CommandState.sent,
    },
    res: _int(j['res']),
    code: j['code'] as String?,
    leftS: _int(j['leftS']),
  );
}

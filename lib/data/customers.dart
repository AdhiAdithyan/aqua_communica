import 'package:dio/dio.dart';

import '../core/api_error.dart';
import '../core/config.dart';
import 'models.dart';

// Staff app: the customers allocated to a dealer or executive, and the set-up
// they do at the customer's place. Not on the server yet: the contract is in
// docs/STAFF_CUSTOMERS_API.md, and [FakeStaffApi] serves the same shapes.

/// Per-site settings the server stores and applies (alerts, pump guard).
class SiteSettings {
  const SiteSettings({
    this.pumpMaxRunMin = 30,
    this.lowAlarmPct = 25,
    this.offlineAlertMin = 15,
  });

  /// Longest pump run the server allows per start, 5–120 min.
  final int pumpMaxRunMin;

  /// Low-water alert at or below this level: 0 (off), 25 or 50 %.
  final int lowAlarmPct;

  /// Raise "device offline" after this many minutes without data, 10–120.
  final int offlineAlertMin;

  static const lowAlarmChoices = [0, 25, 50];

  /// First problem, or null when the values are in range.
  String? validate() {
    if (pumpMaxRunMin < 5 || pumpMaxRunMin > 120) {
      return 'Pump run limit must be 5–120 minutes.';
    }
    if (!lowAlarmChoices.contains(lowAlarmPct)) {
      return 'Low-water alert must be off, 25 % or 50 %.';
    }
    if (offlineAlertMin < 10 || offlineAlertMin > 120) {
      return 'Offline alert must be 10–120 minutes.';
    }
    return null;
  }

  SiteSettings copyWith({
    int? pumpMaxRunMin,
    int? lowAlarmPct,
    int? offlineAlertMin,
  }) => SiteSettings(
    pumpMaxRunMin: pumpMaxRunMin ?? this.pumpMaxRunMin,
    lowAlarmPct: lowAlarmPct ?? this.lowAlarmPct,
    offlineAlertMin: offlineAlertMin ?? this.offlineAlertMin,
  );

  factory SiteSettings.fromJson(Map? j) => j == null
      ? const SiteSettings()
      : SiteSettings(
          pumpMaxRunMin: (j['pumpMaxRunMin'] as num?)?.toInt() ?? 30,
          lowAlarmPct: (j['lowAlarmPct'] as num?)?.toInt() ?? 25,
          offlineAlertMin: (j['offlineAlertMin'] as num?)?.toInt() ?? 15,
        );

  Map<String, dynamic> toJson() => {
    'pumpMaxRunMin': pumpMaxRunMin,
    'lowAlarmPct': lowAlarmPct,
    'offlineAlertMin': offlineAlertMin,
  };
}

class CustomerSite {
  CustomerSite({
    required this.siteId,
    required this.name,
    this.location,
    this.devices = const [],
    this.settings = const SiteSettings(),
  });
  final String siteId, name;
  final String? location;
  final List<SiteDevice> devices;
  final SiteSettings settings;

  /// For the tank screens, which take a [Site].
  Site get asSite =>
      Site(siteId: siteId, name: name, location: location, devices: devices);

  /// Classes a working tank needs. The Gateway is optional: a Receiver can
  /// take the TX directly and upload itself (Receiver profile path 1, phone
  /// interface spec v0.9 section 2.4). Repeaters are optional too.
  static const requiredClasses = ['TX', 'RX'];
  List<String> get missing => [
    for (final c in requiredClasses)
      if (!devices.any((d) => d.cls == c)) c,
  ];

  factory CustomerSite.fromJson(Map j) => CustomerSite(
    siteId: '${j['siteId']}',
    name: '${j['name'] ?? ''}',
    location: j['location'] as String?,
    devices: [
      for (final d in (j['devices'] as List? ?? const []))
        SiteDevice.fromJson(d as Map),
    ],
    settings: SiteSettings.fromJson(j['settings'] as Map?),
  );
}

class CustomerUser {
  CustomerUser({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
  });
  final int id;
  final String email, name;

  /// parent_user (the account holder) or child_user (family member).
  final UserRole role;

  factory CustomerUser.fromJson(Map j) => CustomerUser(
    id: (j['id'] as num).toInt(),
    email: '${j['email'] ?? ''}',
    name: '${j['name'] ?? ''}',
    role: UserRole.parse(j['role'] as String?),
  );
}

class Customer {
  Customer({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.address,
    this.sites = const [],
    this.users = const [],
  });
  final String id, name, email;
  final String? phone, address;
  final List<CustomerSite> sites;
  final List<CustomerUser> users;

  int get deviceCount => sites.fold(0, (n, s) => n + s.devices.length);

  /// Sites still missing a TX or Receiver.
  int get incompleteSites => sites.where((s) => s.missing.isNotEmpty).length;

  bool matches(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return true;
    return [
      name,
      email,
      phone ?? '',
      address ?? '',
      for (final x in sites) x.name,
    ].any((v) => v.toLowerCase().contains(s));
  }

  factory Customer.fromJson(Map j) => Customer(
    id: '${j['id']}',
    name: '${j['name'] ?? ''}',
    email: '${j['email'] ?? ''}',
    phone: j['phone'] as String?,
    address: j['address'] as String?,
    sites: [
      for (final s in (j['sites'] as List? ?? const []))
        CustomerSite.fromJson(s as Map),
    ],
    users: [
      for (final u in (j['users'] as List? ?? const []))
        CustomerUser.fromJson(u as Map),
    ],
  );
}

/// Device class shown on a site for each registration type.
String clsForType(String deviceType) => switch (deviceType) {
  'transmitter' => 'TX',
  'receiver' => 'RX',
  'gateway' => 'GW',
  'repeater_l1' || 'repeater_l2' => 'FR',
  'pump_controller' => 'PC',
  _ => deviceType.toUpperCase(),
};

/// Staff (dealer, executive) customer set-up. The server checks that the
/// customer is allocated to the caller (403 otherwise).
abstract class StaffApi {
  /// GET /customers: the caller's allocated customers.
  Future<List<Customer>> customers();
  Future<Customer> customer(String id);

  /// GET /customers/me: a customer's own account (for a family member, the
  /// account they belong to).
  Future<Customer> myAccount();

  Future<CustomerSite> addSite(
    String customerId, {
    required String name,
    String? location,
  });
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
  });

  /// Assigns a registered (production) device to the site by serial number.
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  });
  Future<void> removeDevice(String siteId, String uid);

  Future<SiteSettings> saveSettings(String siteId, SiteSettings s);

  /// Adds a family member (child_user); the server emails them a set-password link.
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  });
  Future<void> removeUser(String customerId, int userId);
}

class HttpStaffApi implements StaffApi {
  HttpStaffApi(this._dio);
  final Dio _dio;
  static const _p = AppConfig.dataApiPath;

  Future<T> _call<T>(
    Future<Response> Function() f,
    T Function(dynamic) map,
  ) async {
    try {
      return map((await f()).data);
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  List _items(dynamic d) => d is List ? d : (d as Map)['items'] as List;

  @override
  Future<List<Customer>> customers() => _call(
    () => _dio.get('$_p/customers'),
    (d) => [for (final c in _items(d)) Customer.fromJson(c as Map)],
  );

  @override
  Future<Customer> customer(String id) => _call(
    () => _dio.get('$_p/customers/$id'),
    (d) => Customer.fromJson(d as Map),
  );

  @override
  Future<Customer> myAccount() => _call(
    () => _dio.get('$_p/customers/me'),
    (d) => Customer.fromJson(d as Map),
  );

  @override
  Future<CustomerSite> addSite(
    String customerId, {
    required String name,
    String? location,
  }) => _call(
    () => _dio.post(
      '$_p/customers/$customerId/sites',
      data: {'name': name, 'location': ?location},
    ),
    (d) => CustomerSite.fromJson(d as Map),
  );

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
  }) => _call(
    () => _dio.patch(
      '$_p/sites/$siteId',
      data: {'name': name, 'location': location},
    ),
    (d) => CustomerSite.fromJson(d as Map),
  );

  @override
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  }) => _call(
    () => _dio.post(
      '$_p/sites/$siteId/devices',
      data: {'serial_number': serialNumber, 'device_type': deviceType},
    ),
    (d) => SiteDevice.fromJson(d as Map),
  );

  @override
  Future<void> removeDevice(String siteId, String uid) =>
      _call(() => _dio.delete('$_p/sites/$siteId/devices/$uid'), (_) {});

  @override
  Future<SiteSettings> saveSettings(String siteId, SiteSettings s) => _call(
    () => _dio.put('$_p/sites/$siteId/settings', data: s.toJson()),
    (d) => SiteSettings.fromJson(d as Map),
  );

  @override
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  }) => _call(
    () => _dio.post(
      '$_p/customers/$customerId/users',
      data: {'email': email, 'first_name': firstName, 'last_name': lastName},
    ),
    (d) => CustomerUser.fromJson(d as Map),
  );

  @override
  Future<void> removeUser(String customerId, int userId) => _call(
    () => _dio.delete('$_p/customers/$customerId/users/$userId'),
    (_) {},
  );
}

/// In-memory customers for the demo and tests. Sites S1–S3 match
/// [FakeAquaApi], so "Open tank" shows live demo data.
///
/// Demo rules: serials starting `USED` are on another site (409), `NONE` are
/// not registered (404); a site takes one TX, one GW and one RX.
class FakeStaffApi implements StaffApi {
  FakeStaffApi({this.delay = const Duration(milliseconds: 250)}) {
    _data = [
      _c(
        'C1',
        'Anil Kumar',
        'anil.k@example.in',
        '+91 98470 11111',
        'Thrissur, Kerala',
        [
          CustomerSite(
            siteId: 'S1',
            name: 'Home – overhead tank',
            location: 'Thrissur',
            devices: [
              SiteDevice(uid: '10000001', cls: 'TX'),
              SiteDevice(uid: '30000001', cls: 'GW'),
              SiteDevice(uid: '50000001', cls: 'RX'),
            ],
          ),
        ],
        [
          CustomerUser(
            id: 11,
            email: 'anil.k@example.in',
            name: 'Anil Kumar',
            role: UserRole.parentUser,
          ),
          CustomerUser(
            id: 12,
            email: 'devi.k@example.in',
            name: 'Devi Kumar',
            role: UserRole.childUser,
          ),
        ],
      ),
      _c(
        'C2',
        'Meera Nair',
        'meera.n@example.in',
        '+91 94460 22222',
        'Palakkad, Kerala',
        [
          CustomerSite(
            siteId: 'S2',
            name: 'Farm sump',
            location: 'Palakkad',
            devices: [
              SiteDevice(uid: '10000002', cls: 'TX'),
              SiteDevice(uid: '30000002', cls: 'FR'),
              SiteDevice(uid: '20000002', cls: 'GW'),
              SiteDevice(uid: '50000002', cls: 'RX'),
            ],
            settings: const SiteSettings(pumpMaxRunMin: 45),
          ),
        ],
        [
          CustomerUser(
            id: 21,
            email: 'meera.n@example.in',
            name: 'Meera Nair',
            role: UserRole.parentUser,
          ),
        ],
      ),
      _c(
        'C3',
        'Lakeview Apartments',
        'office@lakeview.example.in',
        null,
        'Kochi, Kerala',
        [
          CustomerSite(
            siteId: 'S3',
            name: 'Office terrace tank',
            location: 'Kochi',
            devices: [
              SiteDevice(uid: '10000003', cls: 'TX'),
              SiteDevice(uid: '20000003', cls: 'GW'),
              SiteDevice(uid: '50000003', cls: 'RX'),
            ],
          ),
        ],
        [
          CustomerUser(
            id: 31,
            email: 'office@lakeview.example.in',
            name: 'Lakeview Office',
            role: UserRole.parentUser,
          ),
        ],
      ),
      _c(
        'C4',
        'Joseph Varghese',
        'joseph.v@example.in',
        '+91 90370 44444',
        'Kottayam, Kerala',
        [CustomerSite(siteId: 'S4', name: 'New house', location: 'Kottayam')],
        [
          CustomerUser(
            id: 41,
            email: 'joseph.v@example.in',
            name: 'Joseph Varghese',
            role: UserRole.parentUser,
          ),
        ],
      ),
    ];
  }

  final Duration delay;
  late final List<_FakeCustomer> _data;
  int _nextSite = 5, _nextUser = 100, _nextUid = 0x60000001;

  static _FakeCustomer _c(
    String id,
    String name,
    String email,
    String? phone,
    String address,
    List<CustomerSite> sites,
    List<CustomerUser> users,
  ) => _FakeCustomer(id, name, email, phone, address, sites, users);

  Future<void> _wait() => Future<void>.delayed(delay);

  _FakeCustomer _find(String id) => _data.firstWhere(
    (c) => c.id == id,
    orElse: () => throw ApiError('Customer not found.', status: 404),
  );

  /// Site holding device [uid], or null (for the demo FakeAquaApi).
  String? siteOfDevice(String uid) {
    for (final c in _data) {
      for (final s in c.sites) {
        if (s.devices.any((d) => d.uid == uid)) return s.siteId;
      }
    }
    return null;
  }

  /// Whether [siteId] exists (for the demo FakeAquaApi).
  bool hasSite(String siteId) =>
      _data.any((c) => c.sites.any((s) => s.siteId == siteId));

  (_FakeCustomer, int) _site(String siteId) {
    for (final c in _data) {
      final i = c.sites.indexWhere((s) => s.siteId == siteId);
      if (i >= 0) return (c, i);
    }
    throw ApiError('Site not found.', status: 404);
  }

  @override
  Future<List<Customer>> customers() async {
    await _wait();
    return [for (final c in _data) c.view];
  }

  @override
  Future<Customer> customer(String id) async {
    await _wait();
    return _find(id).view;
  }

  /// Demo: every customer account (customer@, family@) is Anil Kumar's.
  static const demoAccountId = 'C1';

  @override
  Future<Customer> myAccount() => customer(demoAccountId);

  /// The demo account's sites now, for FakeAquaApi's tank list.
  List<CustomerSite> get demoAccountSites => _find(demoAccountId).sites;

  @override
  Future<CustomerSite> addSite(
    String customerId, {
    required String name,
    String? location,
  }) async {
    await _wait();
    if (name.trim().isEmpty) {
      throw ApiError('Site name is required.', status: 400);
    }
    final s = CustomerSite(
      siteId: 'S${_nextSite++}',
      name: name.trim(),
      location: location,
    );
    _find(customerId).sites.add(s);
    return s;
  }

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
  }) async {
    await _wait();
    if (name.trim().isEmpty) {
      throw ApiError('Site name is required.', status: 400);
    }
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    return c.sites[i] = CustomerSite(
      siteId: o.siteId,
      name: name.trim(),
      location: location,
      devices: o.devices,
      settings: o.settings,
    );
  }

  @override
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  }) async {
    await _wait();
    final serial = serialNumber.trim().toUpperCase();
    if (serial.startsWith('NONE')) {
      throw ApiError(
        'No registered device has this serial number.',
        status: 404,
      );
    }
    if (serial.startsWith('USED')) {
      throw ApiError(
        'This device is already assigned to another site.',
        status: 409,
        code: 'device_assigned',
      );
    }
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    final cls = clsForType(deviceType);
    // Repeaters and pump controllers are not limited (STAFF_CUSTOMERS_API.md).
    if (cls != 'FR' && cls != 'PC' && o.devices.any((d) => d.cls == cls)) {
      throw ApiError(
        'This site already has a $cls. Remove it first.',
        status: 409,
        code: 'class_taken',
      );
    }
    final d = SiteDevice(
      uid: (_nextUid++).toRadixString(16).toUpperCase(),
      cls: cls,
      type: deviceType,
      name: serial,
    );
    c.sites[i] = CustomerSite(
      siteId: o.siteId,
      name: o.name,
      location: o.location,
      devices: [...o.devices, d],
      settings: o.settings,
    );
    return d;
  }

  @override
  Future<void> removeDevice(String siteId, String uid) async {
    await _wait();
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    c.sites[i] = CustomerSite(
      siteId: o.siteId,
      name: o.name,
      location: o.location,
      devices: [
        for (final d in o.devices)
          if (d.uid != uid) d,
      ],
      settings: o.settings,
    );
  }

  @override
  Future<SiteSettings> saveSettings(String siteId, SiteSettings s) async {
    await _wait();
    final bad = s.validate();
    if (bad != null) throw ApiError(bad, status: 400);
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    c.sites[i] = CustomerSite(
      siteId: o.siteId,
      name: o.name,
      location: o.location,
      devices: o.devices,
      settings: s,
    );
    return s;
  }

  @override
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  }) async {
    await _wait();
    final c = _find(customerId);
    final e = email.trim().toLowerCase();
    if (_data.any((x) => x.users.any((u) => u.email.toLowerCase() == e))) {
      throw ApiError(
        'A user with this email already exists.',
        status: 400,
        fieldErrors: {
          'email': ['A user with this email already exists.'],
        },
      );
    }
    final u = CustomerUser(
      id: _nextUser++,
      email: email.trim(),
      name: [
        firstName.trim(),
        lastName.trim(),
      ].where((s) => s.isNotEmpty).join(' '),
      role: UserRole.childUser,
    );
    c.users.add(u);
    return u;
  }

  @override
  Future<void> removeUser(String customerId, int userId) async {
    await _wait();
    final c = _find(customerId);
    final u = c.users.where((u) => u.id == userId).firstOrNull;
    if (u == null) throw ApiError('User not found.', status: 404);
    if (u.role == UserRole.parentUser) {
      throw ApiError('The account holder cannot be removed.', status: 403);
    }
    c.users.remove(u);
  }
}

class _FakeCustomer {
  _FakeCustomer(
    this.id,
    this.name,
    this.email,
    this.phone,
    this.address,
    this.sites,
    this.users,
  );
  final String id, name, email, address;
  final String? phone;
  final List<CustomerSite> sites;
  final List<CustomerUser> users;

  Customer get view => Customer(
    id: id,
    name: name,
    email: email,
    phone: phone,
    address: address,
    sites: List.of(sites),
    users: List.of(users),
  );
}

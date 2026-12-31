import 'package:dio/dio.dart';

import '../ble/device_mapping.dart' show FreeDevice;
import '../core/api_error.dart';
import '../core/config.dart';
import 'auth_repository.dart' show CustomerRegistration;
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

  /// Longest pump run per start, 5–60 min (the Receiver holds at most 60).
  final int pumpMaxRunMin;

  /// Low-water alert at or below this level: 0 (off), 25 or 50 %.
  final int lowAlarmPct;

  /// Delay before the no-data alert, 10–120 min.
  final int offlineAlertMin;

  static const lowAlarmChoices = [0, 25, 50];

  /// First problem, or null when the values are in range.
  String? validate() {
    if (pumpMaxRunMin < 5 || pumpMaxRunMin > 60) {
      return 'Pump run limit must be 5–60 minutes.';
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

  /// The contract lists all three fields as required, so a missing one is an
  /// error: a default here would show a value the server never sent.
  factory SiteSettings.fromJson(Map? j) {
    if (j == null) {
      throw ApiError('Site settings are missing from the server reply.');
    }
    int field(String k) {
      final v = j[k];
      if (v is! num) {
        throw ApiError('Site setting $k is missing from the server reply.');
      }
      if (v % 1 != 0) {
        throw ApiError('Site setting $k must be a whole number.');
      }
      return v.toInt();
    }

    final s = SiteSettings(
      pumpMaxRunMin: field('pumpMaxRunMin'),
      lowAlarmPct: field('lowAlarmPct'),
      offlineAlertMin: field('offlineAlertMin'),
    );
    final problem = s.validate();
    if (problem != null) {
      throw ApiError(
        'Site settings in the server reply are not valid: $problem',
      );
    }
    return s;
  }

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
    this.tank = const TankInfo(),
    this.active = true,
  });

  /// False when the site was switched off on the server's website: its live
  /// level answers 404 site_inactive (A-5).
  final bool active;
  final String siteId, name;
  final String? location;
  final List<SiteDevice> devices;
  final SiteSettings settings;
  final TankInfo tank;

  /// For the tank screens, which take a [Site].
  Site get asSite => Site(
    siteId: siteId,
    name: name,
    location: location,
    devices: devices,
    tank: tank,
  );

  /// Classes a working tank needs. The Gateway is optional: a Receiver can
  /// take the TX directly and upload itself (Receiver profile path 1, phone
  /// interface spec v0.9 section 2.4). Repeaters are optional too.
  static const requiredClasses = ['TX', 'RX'];
  List<String> get missing => [
    for (final c in requiredClasses)
      if (!devices.any((d) => d.cls == c)) c,
  ];

  factory CustomerSite.fromJson(Map j) {
    // The id goes into /sites/{id} URLs: a missing one must not turn into "null".
    final id = j['siteId'];
    if (id == null || '$id'.isEmpty) {
      throw ApiError('Site in the server reply has no siteId.');
    }
    return CustomerSite(
      siteId: '$id',
      name: '${j['name'] ?? ''}',
      location: j['location'] as String?,
      devices: [
        for (final d in (j['devices'] as List? ?? const []))
          SiteDevice.fromJson(d as Map),
      ],
      settings: SiteSettings.fromJson(j['settings'] as Map?),
      tank: TankInfo.fromJson(j['tank'] as Map?),
      active: j['active'] != false,
    );
  }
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

/// One bad site must not hide the customer's other sites: it is left out.
CustomerSite? _siteOrNull(Object? s) {
  try {
    return CustomerSite.fromJson(s as Map);
  } on ApiError {
    return null;
  } on TypeError {
    return null;
  }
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

  /// A device shared by several tanks counts once.
  int get deviceCount => {
    for (final s in sites)
      for (final d in s.devices) d.uid,
  }.length;

  /// The other sites that use device [uid].
  List<CustomerSite> sharedWith(CustomerSite site, String uid) => [
    for (final s in sites)
      if (s.siteId != site.siteId && s.devices.any((d) => d.uid == uid)) s,
  ];

  /// Gateways and repeaters of the customer's other tanks that [site] can
  /// use too. A site takes one Gateway, so none is offered once it has one.
  List<SiteDevice> shareableFor(CustomerSite site) {
    final hasGateway = site.devices.any((d) => d.cls == 'GW');
    final own = {for (final d in site.devices) d.uid};
    return {
      for (final s in sites)
        for (final d in s.devices)
          if (shareableClasses.contains(d.cls) &&
              !own.contains(d.uid) &&
              !(d.cls == 'GW' && hasGateway))
            d.uid: d,
    }.values.toList();
  }

  /// Sites still missing a TX or Receiver.
  int get incompleteSites => sites.where((s) => s.missing.isNotEmpty).length;

  /// Sites by place, in list order: one location can have several tanks, each
  /// its own site. Case and outer spaces do not matter; sites without a place
  /// come last, under null.
  List<(String?, List<CustomerSite>)> get sitesByPlace {
    final groups = <String, (String?, List<CustomerSite>)>{};
    for (final s in sites) {
      final place = s.location?.trim() ?? '';
      groups
          .putIfAbsent(
            place.toLowerCase(),
            () => (place.isEmpty ? null : place, []),
          )
          .$2
          .add(s);
    }
    final noPlace = groups.remove('');
    return [...groups.values, ?noPlace];
  }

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
    sites: [for (final s in (j['sites'] as List? ?? const [])) ?_siteOrNull(s)],
    users: [
      for (final u in (j['users'] as List? ?? const []))
        CustomerUser.fromJson(u as Map),
    ],
  );
}

/// Communication devices that several tanks of one customer may share. A
/// Transmitter reads one tank and a Receiver follows one Transmitter (its
/// profile holds one TX UID), so those belong to one tank.
const shareableClasses = {'GW', 'FR'};

/// Device class shown on a site for each registration type.
String clsForType(String deviceType) => switch (deviceType) {
  'transmitter' => 'TX',
  'receiver' => 'RX',
  'gateway' => 'GW',
  'repeater' || 'repeater_l1' || 'repeater_l2' => 'FR',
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
    TankInfo tank = const TankInfo(),
  });
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
    required TankInfo tank,
  });

  /// POST apk/check-device-serial/: the device's details when nobody has it
  /// yet. 409 when it is already mapped, 404 when it is not registered.
  Future<FreeDevice> checkDevice(String serialNumber);

  /// Assigns a registered (production) device to the site by serial number.
  /// The server marks it as mapped to the customer, so call it only after the
  /// device confirmed (DeviceMapping).
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  });

  /// Puts a new registered device in the place of [uid], on this site and on
  /// every other site of the customer that shares [uid]. All or nothing: when
  /// the new device is not available, the old one stays.
  Future<SiteDevice> replaceDevice(
    String siteId,
    String uid, {
    required String serialNumber,
    required String deviceType,
    required String oldUnit,
  });

  /// Uses a Gateway or repeater of another of the same customer's sites on
  /// this site too.
  Future<SiteDevice> shareDevice(String siteId, String uid);

  /// Takes the device off this site only; other sites sharing it keep it.
  Future<void> removeDevice(String siteId, String uid);

  Future<SiteSettings> saveSettings(String siteId, SiteSettings s);

  /// Adds a family member (child_user); the server emails them their login
  /// email and a password.
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  });
  Future<void> removeUser(String customerId, int userId);

  /// Step 1 of a transfer: asks the server to move every site with its devices
  /// and settings from [customerId] to a new account for [owner]. Nothing
  /// moves yet; the server emails a code to the account holder.
  /// [idempotencyKey]: reused when the same details are sent again, so a lost
  /// answer sends no second code.
  Future<TransferRequest> requestTransfer(
    String customerId,
    CustomerRegistration owner, {
    required String idempotencyKey,
  });

  /// Step 2: the [code] from the email moves the sites; the server emails the
  /// new owner the username and password. [idempotencyKey]: reused when the
  /// code of the same request is sent again.
  Future<void> confirmTransfer(
    String customerId,
    int transferId,
    String code, {
    required String idempotencyKey,
  });
}

/// The server's answer to step 1 of a transfer.
class TransferRequest {
  const TransferRequest({
    required this.id,
    required this.sentTo,
    this.completed = false,
  });
  final int id;

  /// The masked email address the code was sent to.
  final String sentTo;

  /// This request was already confirmed earlier (its answer was lost).
  final bool completed;

  factory TransferRequest.fromJson(Map j) => TransferRequest(
    id: (j['transfer_id'] as num).toInt(),
    sentTo: '${j['otp_sent_to'] ?? 'your email address'}',
    completed: j['status'] == 'completed',
  );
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
      final data = (await f()).data;
      try {
        return map(data);
      } on TypeError {
        throw ApiError('Unexpected reply from server.');
      } on FormatException {
        throw ApiError('Unexpected reply from server.');
      }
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
    () => _dio.get('$_p/customers/${Uri.encodeComponent(id)}'),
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
    TankInfo tank = const TankInfo(),
  }) => _call(
    () => _dio.post(
      '$_p/customers/${Uri.encodeComponent(customerId)}/sites',
      // The server requires the tank on a new site.
      data: {'name': name, 'location': ?location, 'tank': tank.toJson()},
    ),
    (d) => CustomerSite.fromJson(d as Map),
  );

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
    required TankInfo tank,
  }) => _call(
    () => _dio.patch(
      '$_p/sites/${Uri.encodeComponent(siteId)}',
      data: {'name': name, 'location': location, 'tank': tank.toJson()},
    ),
    (d) => CustomerSite.fromJson(d as Map),
  );

  @override
  Future<FreeDevice> checkDevice(String serialNumber) => _call(
    () => _dio.post(
      '${AppConfig.apkPrefix}/check-device-serial/',
      data: {'serial_number': serialNumber},
    ),
    (d) => FreeDevice.fromJson((d as Map)['data'] as Map),
  );

  @override
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  }) => _call(
    () => _dio.post(
      '$_p/sites/${Uri.encodeComponent(siteId)}/devices',
      data: {'serial_number': serialNumber, 'device_type': deviceType},
    ),
    (d) => SiteDevice.fromJson(d as Map),
  );

  @override
  Future<SiteDevice> replaceDevice(
    String siteId,
    String uid, {
    required String serialNumber,
    required String deviceType,
    required String oldUnit,
  }) => _call(
    () => _dio.put(
      '$_p/sites/${Uri.encodeComponent(siteId)}/devices/${Uri.encodeComponent(uid)}',
      data: {
        'serial_number': serialNumber,
        'device_type': deviceType,
        // 'cleared' (answered the Bluetooth clear) or 'released' (dead or lost).
        'old_unit': oldUnit,
      },
    ),
    (d) => SiteDevice.fromJson(d as Map),
  );

  @override
  Future<SiteDevice> shareDevice(String siteId, String uid) => _call(
    () => _dio.post(
      '$_p/sites/${Uri.encodeComponent(siteId)}/devices',
      data: {'uid': uid},
    ),
    (d) => SiteDevice.fromJson(d as Map),
  );

  @override
  Future<void> removeDevice(String siteId, String uid) => _call(
    () => _dio.delete(
      '$_p/sites/${Uri.encodeComponent(siteId)}/devices/${Uri.encodeComponent(uid)}',
    ),
    (_) {},
  );

  @override
  Future<SiteSettings> saveSettings(String siteId, SiteSettings s) => _call(
    () => _dio.put(
      '$_p/sites/${Uri.encodeComponent(siteId)}/settings',
      data: s.toJson(),
    ),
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
      '$_p/customers/${Uri.encodeComponent(customerId)}/users',
      data: {'email': email, 'first_name': firstName, 'last_name': lastName},
    ),
    (d) => CustomerUser.fromJson(d as Map),
  );

  @override
  Future<void> removeUser(String customerId, int userId) => _call(
    () => _dio.delete(
      '$_p/customers/${Uri.encodeComponent(customerId)}/users/$userId',
    ),
    (_) {},
  );

  @override
  Future<TransferRequest> requestTransfer(
    String customerId,
    CustomerRegistration owner, {
    required String idempotencyKey,
  }) => _call(
    () => _dio.post(
      '$_p/customers/${Uri.encodeComponent(customerId)}/transfer-ownership/request',
      data: owner.toJson(),
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    ),
    (d) => TransferRequest.fromJson(d as Map),
  );

  @override
  Future<void> confirmTransfer(
    String customerId,
    int transferId,
    String code, {
    required String idempotencyKey,
  }) => _call(
    () => _dio.post(
      '$_p/customers/${Uri.encodeComponent(customerId)}/transfer-ownership/confirm',
      data: {'transfer_id': transferId, 'otp': code},
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    ),
    (_) {},
  );
}

/// In-memory customers for the demo and tests. Sites S1–S3 match
/// [FakeAquaApi], so "Open tank" shows live demo data.
///
/// Demo rules: serials starting `USED` are on another site (409), `NONE` are
/// not registered (404); a site takes one TX, one GW and one RX.
class FakeStaffApi implements StaffApi {
  /// [registration]: the signed-in customer's own registration when they
  /// created their account in the demo, else null. [onNewOwner]: creates the
  /// sign-in of a transfer's new owner.
  FakeStaffApi({
    this.delay = const Duration(milliseconds: 250),
    this.registration,
    this.onNewOwner,
  }) {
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
              SiteDevice(uid: '40000001', cls: 'GW'),
              SiteDevice(uid: '50000001', cls: 'RX'),
            ],
            tank: const TankInfo(
              type: 'overhead',
              heightCm: 150,
              capacityL: 1000,
              sensorCount: 4,
            ),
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
              SiteDevice(uid: '20000002', cls: 'FR'),
              SiteDevice(uid: '40000002', cls: 'GW'),
              SiteDevice(uid: '50000002', cls: 'RX'),
            ],
            tank: const TankInfo(
              type: 'underground',
              heightCm: 250,
              capacityL: 10000,
              sensorCount: 4,
            ),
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
              SiteDevice(uid: '40000003', cls: 'GW'),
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
  final CustomerRegistration? Function()? registration;
  final Future<void> Function(CustomerRegistration owner)? onNewOwner;

  /// The code every demo transfer accepts.
  static const demoTransferCode = '123456';

  /// Transfers by id: who, to whom, and the request's key.
  final _transfers =
      <int, ({String customerId, CustomerRegistration owner, String key})>{};
  final _transferred = <int>{};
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

  /// Demo: the built-in customer accounts (customer@, family@) are Anil
  /// Kumar's. An account created in the demo is its own customer.
  static const demoAccountId = 'C1';

  @override
  Future<Customer> myAccount() async {
    await _wait();
    return _account.view;
  }

  /// The signed-in customer. A newly registered one starts with no sites.
  _FakeCustomer get _account {
    final r = registration?.call();
    if (r == null) return _find(demoAccountId);
    final email = r.email.trim().toLowerCase();
    final known = _data.where((c) => c.email == email).firstOrNull;
    if (known != null) return known;
    return _add(r);
  }

  _FakeCustomer _add(
    CustomerRegistration r, [
    List<CustomerSite> sites = const [],
  ]) {
    final email = r.email.trim().toLowerCase();
    final name = '${r.firstName} ${r.lastName}';
    final c = _c(
      'C${_data.length + 1}',
      name,
      email,
      r.phoneNumber,
      '${r.address}, ${r.district}, ${r.state} ${r.pincode}',
      [...sites],
      [
        CustomerUser(
          id: _nextUser++,
          email: email,
          name: name,
          role: UserRole.parentUser,
        ),
      ],
    );
    _data.add(c);
    return c;
  }

  /// The demo account's sites now, for FakeAquaApi's tank list.
  List<CustomerSite> get demoAccountSites => _account.sites;

  /// False for a site without a Transmitter: nothing measures its level.
  bool hasTransmitter(String siteId) {
    final (c, i) = _site(siteId);
    return c.sites[i].devices.any((d) => d.cls == 'TX');
  }

  @override
  Future<CustomerSite> addSite(
    String customerId, {
    required String name,
    String? location,
    TankInfo tank = const TankInfo(),
  }) async {
    await _wait();
    if (name.trim().isEmpty) {
      throw ApiError('Site name is required.', status: 400);
    }
    final bad = tank.validate();
    if (bad != null) throw ApiError(bad, status: 400);
    final s = CustomerSite(
      siteId: 'S${_nextSite++}',
      name: name.trim(),
      location: location,
      tank: tank,
    );
    _find(customerId).sites.add(s);
    return s;
  }

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
    required TankInfo tank,
  }) async {
    await _wait();
    if (name.trim().isEmpty) {
      throw ApiError('Site name is required.', status: 400);
    }
    final bad = tank.validate();
    if (bad != null) throw ApiError(bad, status: 400);
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    return c.sites[i] = CustomerSite(
      siteId: o.siteId,
      name: name.trim(),
      location: location,
      devices: o.devices,
      settings: o.settings,
      tank: tank,
    );
  }

  @override
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  }) async {
    await _wait();
    final serial = _available(serialNumber);
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    final cls = clsForType(deviceType);
    for (final owner in _data) {
      for (final s in owner.sites) {
        for (final d in s.devices.where((d) => d.name == serial)) {
          if (d.cls != cls) {
            throw ApiError(
              'This serial number is registered as another device type.',
              status: 400,
            );
          }
          if (owner != c) {
            throw _assigned();
          }
          return _share(siteId, d);
        }
      }
    }
    // Repeaters are not limited (STAFF_CUSTOMERS_API.md).
    if (cls != 'FR' && o.devices.any((d) => d.cls == cls)) {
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
      tank: o.tank,
    );
    return d;
  }

  /// Demo: the type comes from the serial (SN-TX-9 is a Transmitter); other
  /// serials fit any type.
  @override
  Future<FreeDevice> checkDevice(String serialNumber) async {
    await _wait();
    final serial = _available(serialNumber);
    if (_data.any(
      (c) => c.sites.any((s) => s.devices.any((d) => d.name == serial)),
    )) {
      throw _assigned();
    }
    return FreeDevice(
      serialNumber: serial,
      encryptedUuid: 'v1\$ZGVtbw\$ZGVtbw',
      deviceType: switch (RegExp('-(TX|RX|GW)-').firstMatch(serial)?[1]) {
        'TX' => 'transmitter',
        'RX' => 'receiver',
        'GW' => 'gateway',
        _ => null,
      },
    );
  }

  /// The serial number as stored, or the server's error for the demo's
  /// NONE… (not registered) and USED… (on another customer's site) numbers.
  String _available(String serialNumber) {
    final serial = serialNumber.trim().toUpperCase();
    if (serial.startsWith('NONE')) {
      throw ApiError(
        'No registered device has this serial number.',
        status: 404,
      );
    }
    if (serial.startsWith('USED')) throw _assigned();
    return serial;
  }

  static ApiError _assigned() => ApiError(
    'This device is already assigned to another site.',
    status: 409,
    code: 'device_assigned',
  );

  @override
  Future<SiteDevice> replaceDevice(
    String siteId,
    String uid, {
    required String serialNumber,
    required String deviceType,
    required String oldUnit,
  }) async {
    await _wait();
    final serial = _available(serialNumber);
    final (c, i) = _site(siteId);
    final old = c.sites[i].devices.where((d) => d.uid == uid).firstOrNull;
    if (old == null) {
      throw ApiError('This device is not on this site.', status: 404);
    }
    if (clsForType(deviceType) != old.cls) {
      throw ApiError(
        'The new device must be the same type as the old one.',
        status: 400,
      );
    }
    // Only a device that is on no site at all can take over.
    if (_data.any(
      (x) => x.sites.any((s) => s.devices.any((d) => d.name == serial)),
    )) {
      throw _assigned();
    }
    final d = SiteDevice(
      uid: (_nextUid++).toRadixString(16).toUpperCase(),
      cls: old.cls,
      type: deviceType,
      name: serial,
    );
    for (final (k, o) in c.sites.indexed.toList()) {
      if (!o.devices.any((x) => x.uid == uid)) continue;
      c.sites[k] = CustomerSite(
        siteId: o.siteId,
        name: o.name,
        location: o.location,
        devices: [for (final x in o.devices) x.uid == uid ? d : x],
        settings: o.settings,
        tank: o.tank,
      );
    }
    return d;
  }

  @override
  Future<SiteDevice> shareDevice(String siteId, String uid) async {
    await _wait();
    final (c, _) = _site(siteId);
    for (final s in c.sites) {
      for (final d in s.devices) {
        if (d.uid == uid) return _share(siteId, d);
      }
    }
    throw ApiError('This customer has no such device.', status: 404);
  }

  /// Puts [d], already on one of the same customer's sites, on this site too.
  SiteDevice _share(String siteId, SiteDevice d) {
    final (c, i) = _site(siteId);
    final o = c.sites[i];
    if (!shareableClasses.contains(d.cls) ||
        o.devices.any((x) => x.uid == d.uid)) {
      throw ApiError(
        'This device is already assigned to a site.',
        status: 409,
        code: 'device_assigned',
      );
    }
    if (d.cls == 'GW' && o.devices.any((x) => x.cls == 'GW')) {
      throw ApiError(
        'This site already has a GW. Remove it first.',
        status: 409,
        code: 'class_taken',
      );
    }
    c.sites[i] = CustomerSite(
      siteId: o.siteId,
      name: o.name,
      location: o.location,
      devices: [...o.devices, d],
      settings: o.settings,
      tank: o.tank,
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
      tank: o.tank,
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
      tank: o.tank,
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
      email: e,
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

  @override
  Future<TransferRequest> requestTransfer(
    String customerId,
    CustomerRegistration owner, {
    required String idempotencyKey,
  }) async {
    await _wait();
    final old = _find(customerId);
    TransferRequest answer(int id) => TransferRequest(
      id: id,
      sentTo: old.email,
      completed: _transferred.contains(id),
    );
    for (final t in _transfers.entries) {
      if (t.value.key == idempotencyKey) return answer(t.key);
    }
    if (old.sites.isEmpty) {
      throw ApiError('There are no sites to transfer.', status: 400);
    }
    _checkNewOwner(owner);
    // A new request cancels an open one.
    _transfers.removeWhere(
      (id, t) => t.customerId == customerId && !_transferred.contains(id),
    );
    final id = ++_lastTransfer;
    _transfers[id] = (
      customerId: customerId,
      owner: owner,
      key: idempotencyKey,
    );
    return answer(id);
  }

  int _lastTransfer = 0;

  void _checkNewOwner(CustomerRegistration owner) {
    final e = owner.email.trim().toLowerCase();
    if (_data.any((x) => x.users.any((u) => u.email.toLowerCase() == e))) {
      throw ApiError(
        'A user with this email already exists.',
        status: 400,
        fieldErrors: {
          'email': ['A user with this email already exists.'],
        },
      );
    }
  }

  @override
  Future<void> confirmTransfer(
    String customerId,
    int transferId,
    String code, {
    required String idempotencyKey,
  }) async {
    await _wait();
    final t = _transfers[transferId];
    if (t == null || t.customerId != customerId) {
      throw ApiError(
        'This ownership transfer is no longer pending.',
        status: 409,
        code: 'transfer_not_pending',
      );
    }
    if (_transferred.contains(transferId)) return; // already done
    if (code != demoTransferCode) {
      throw ApiError(
        'The code is not correct.',
        status: 400,
        code: 'invalid_otp',
      );
    }
    _checkNewOwner(t.owner);
    final old = _find(customerId);
    _transferred.add(transferId);
    try {
      await onNewOwner?.call(t.owner);
    } catch (_) {
      _transferred.remove(transferId);
      rethrow;
    }
    _add(t.owner, old.sites);
    old.sites.clear();
    old.users.removeWhere((u) => u.role == UserRole.childUser);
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

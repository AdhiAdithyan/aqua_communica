class CustomerRegistrationForm {
  const CustomerRegistrationForm({
    this.phoneNumber = '',
    this.gstNumber = '',
    this.customerName = '',
    this.customerContactPerson = '',
    this.customerAddress = '',
    this.customerAddress2 = '',
    this.customerCity = '',
    this.customerState = '',
    this.customerZip = '',
    this.customerContact = '',
    this.customerEmail = '',
    this.username = '',
    this.password = '',
    this.confirmPassword = '',
  });

  final String phoneNumber;
  final String gstNumber;
  final String customerName;
  final String customerContactPerson;
  final String customerAddress;
  final String customerAddress2;
  final String customerCity;
  final String customerState;
  final String customerZip;
  final String customerContact;
  final String customerEmail;
  final String username;
  final String password;
  final String confirmPassword;

  CustomerRegistrationForm copyWith({
    String? phoneNumber,
    String? gstNumber,
    String? customerName,
    String? customerContactPerson,
    String? customerAddress,
    String? customerAddress2,
    String? customerCity,
    String? customerState,
    String? customerZip,
    String? customerContact,
    String? customerEmail,
    String? username,
    String? password,
    String? confirmPassword,
  }) {
    return CustomerRegistrationForm(
      phoneNumber: phoneNumber ?? this.phoneNumber,
      gstNumber: gstNumber ?? this.gstNumber,
      customerName: customerName ?? this.customerName,
      customerContactPerson:
          customerContactPerson ?? this.customerContactPerson,
      customerAddress: customerAddress ?? this.customerAddress,
      customerAddress2: customerAddress2 ?? this.customerAddress2,
      customerCity: customerCity ?? this.customerCity,
      customerState: customerState ?? this.customerState,
      customerZip: customerZip ?? this.customerZip,
      customerContact: customerContact ?? this.customerContact,
      customerEmail: customerEmail ?? this.customerEmail,
      username: username ?? this.username,
      password: password ?? this.password,
      confirmPassword: confirmPassword ?? this.confirmPassword,
    );
  }

  Map<String, dynamic> toJson() => {
    'phoneNumber': phoneNumber,
    'gstNumber': gstNumber,
    'customerName': customerName,
    'customerContactPerson': customerContactPerson,
    'customerAddress': customerAddress,
    'customerAddress2': customerAddress2,
    'customerCity': customerCity,
    'customerState': customerState,
    'customerZip': customerZip,
    'customerContact': customerContact,
    'customerEmail': customerEmail,
    'username': username,
  };

  /// True when the user has entered any registration field.
  bool get hasUserInput =>
      phoneNumber.trim().isNotEmpty ||
      gstNumber.trim().isNotEmpty ||
      customerName.trim().isNotEmpty ||
      customerContactPerson.trim().isNotEmpty ||
      customerAddress.trim().isNotEmpty ||
      customerAddress2.trim().isNotEmpty ||
      customerCity.trim().isNotEmpty ||
      customerState.trim().isNotEmpty ||
      customerZip.trim().isNotEmpty ||
      customerContact.trim().isNotEmpty ||
      customerEmail.trim().isNotEmpty;

  factory CustomerRegistrationForm.fromJson(Map<String, dynamic> json) {
    return CustomerRegistrationForm(
      phoneNumber: json['phoneNumber'] as String? ?? '',
      gstNumber: json['gstNumber'] as String? ?? '',
      customerName: json['customerName'] as String? ?? '',
      customerContactPerson: json['customerContactPerson'] as String? ?? '',
      customerAddress: json['customerAddress'] as String? ?? '',
      customerAddress2: json['customerAddress2'] as String? ?? '',
      customerCity: json['customerCity'] as String? ?? '',
      customerState: json['customerState'] as String? ?? '',
      customerZip: json['customerZip'] as String? ?? '',
      customerContact: json['customerContact'] as String? ?? '',
      customerEmail: json['customerEmail'] as String? ?? '',
      username: json['username'] as String? ?? '',
    );
  }
}

/// Persisted Softland license snapshot (SharedPreferences + SQLite summary).
class LicenseInfo {
  const LicenseInfo({
    required this.customerId,
    this.licenseActiveTo,
    this.licenseActiveFrom,
    this.deviceRegistrationId = 0,
    this.productRegistrationId = 0,
    this.projectName,
    this.baseUrl,
    this.projectUrl,
    this.deviceStatus,
    this.message,
    this.customerName,
    this.customerContactPerson,
    this.customerContact,
    this.numberOfLicence,
    this.isMandatoryUpdate,
    this.apkVersion,
    this.apkVersionCode,
    this.downloadUrl,
    this.mandDataSync,
    this.notificationIdentifier,
    this.partnerCode,
    this.merchantInfo,
    this.upiId,
    this.bankingName,
    this.currency,
    this.gprsEnable,
    this.authStatus,
    this.uniqueIdentifier,
    this.projectCode,
  });

  final int customerId;
  final String? licenseActiveTo;
  final String? licenseActiveFrom;
  final int deviceRegistrationId;
  final int productRegistrationId;
  final String? projectName;

  /// Softland CheckDeviceStatus `BaseUrl` — root for non-license app APIs.
  final String? baseUrl;

  /// Softland `ProjectUrl` (separate from [baseUrl]).
  final String? projectUrl;
  final int? deviceStatus;
  final String? message;
  final String? customerName;
  final String? customerContactPerson;
  final String? customerContact;
  final int? numberOfLicence;
  final int? isMandatoryUpdate;
  final String? apkVersion;
  final int? apkVersionCode;
  final String? downloadUrl;
  final int? mandDataSync;
  final String? notificationIdentifier;
  final String? partnerCode;
  final String? merchantInfo;
  final String? upiId;
  final String? bankingName;
  final String? currency;
  final String? gprsEnable;
  final String? authStatus;
  final String? uniqueIdentifier;
  final String? projectCode;

  Map<String, dynamic> toJson() => {
    'customerId': customerId,
    'licenseActiveTo': licenseActiveTo,
    'licenseActiveFrom': licenseActiveFrom,
    'deviceRegistrationId': deviceRegistrationId,
    'productRegistrationId': productRegistrationId,
    'projectName': projectName,
    'baseUrl': baseUrl,
    'projectUrl': projectUrl,
    'deviceStatus': deviceStatus,
    'message': message,
    'customerName': customerName,
    'customerContactPerson': customerContactPerson,
    'customerContact': customerContact,
    'numberOfLicence': numberOfLicence,
    'isMandatoryUpdate': isMandatoryUpdate,
    'apkVersion': apkVersion,
    'apkVersionCode': apkVersionCode,
    'downloadUrl': downloadUrl,
    'mandDataSync': mandDataSync,
    'notificationIdentifier': notificationIdentifier,
    'partnerCode': partnerCode,
    'merchantInfo': merchantInfo,
    'upiId': upiId,
    'bankingName': bankingName,
    'currency': currency,
    'gprsEnable': gprsEnable,
    'authStatus': authStatus,
    'uniqueIdentifier': uniqueIdentifier,
    'projectCode': projectCode,
  };

  factory LicenseInfo.fromJson(Map<String, dynamic> json) {
    return LicenseInfo(
      customerId: _readInt(json['customerId']) ?? 0,
      licenseActiveTo: json['licenseActiveTo'] as String?,
      licenseActiveFrom: json['licenseActiveFrom'] as String?,
      deviceRegistrationId: _readInt(json['deviceRegistrationId']) ?? 0,
      productRegistrationId: _readInt(json['productRegistrationId']) ?? 0,
      projectName: json['projectName'] as String?,
      baseUrl:
          _readNonEmptyString(json['baseUrl']) ??
          _readNonEmptyString(json['BaseUrl']),
      projectUrl:
          _readNonEmptyString(json['projectUrl']) ??
          _readNonEmptyString(json['ProjectUrl']),
      deviceStatus: _readInt(json['deviceStatus']),
      message: json['message'] as String?,
      customerName: json['customerName'] as String?,
      customerContactPerson: json['customerContactPerson'] as String?,
      customerContact: json['customerContact'] as String?,
      numberOfLicence: _readInt(json['numberOfLicence']),
      isMandatoryUpdate: _readInt(json['isMandatoryUpdate']),
      apkVersion: json['apkVersion'] as String?,
      apkVersionCode: _readInt(json['apkVersionCode']),
      downloadUrl: _readNonEmptyString(json['downloadUrl']),
      mandDataSync: _readInt(json['mandDataSync']),
      notificationIdentifier: json['notificationIdentifier'] as String?,
      partnerCode: json['partnerCode'] as String?,
      merchantInfo: json['merchantInfo'] as String?,
      upiId: json['upiId'] as String?,
      bankingName: json['bankingName'] as String?,
      currency: json['currency'] as String?,
      gprsEnable: json['gprsEnable']?.toString(),
      authStatus: json['authStatus'] as String?,
      uniqueIdentifier: json['uniqueIdentifier'] as String?,
      projectCode: json['projectCode'] as String?,
    );
  }

  /// Builds a prefs/SQLite snapshot from a successful Softland validate result.
  factory LicenseInfo.fromValidationResult({
    required int customerId,
    required LicenseValidationResult result,
  }) {
    return LicenseInfo(
      customerId: customerId,
      licenseActiveTo: result.licenseActiveTo,
      licenseActiveFrom: result.licenseActiveFrom,
      deviceRegistrationId: result.deviceRegistrationId,
      productRegistrationId: result.productRegistrationId,
      projectName: result.projectName,
      baseUrl: result.baseUrl,
      projectUrl: result.projectUrl,
      deviceStatus: result.deviceStatus,
      message: result.message,
      customerName: result.customerName,
      customerContactPerson: result.customerContactPerson,
      customerContact: result.customerContact,
      numberOfLicence: result.numberOfLicence,
      isMandatoryUpdate: result.isMandatoryUpdate,
      apkVersion: result.apkVersion,
      apkVersionCode: result.apkVersionCode,
      downloadUrl: result.downloadUrl,
      mandDataSync: result.mandDataSync,
      notificationIdentifier: result.notificationIdentifier,
      partnerCode: result.partnerCode,
      merchantInfo: result.merchantInfo,
      upiId: result.upiId,
      bankingName: result.bankingName,
      currency: result.currency,
      gprsEnable: result.gprsEnable,
      authStatus: result.authStatus,
      uniqueIdentifier: result.uniqueIdentifier,
      projectCode: result.projectCode,
    );
  }
}

int? _readInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

String? _readNonEmptyString(dynamic value) {
  final s = value?.toString().trim();
  if (s == null || s.isEmpty) return null;
  return s;
}

class LicenseValidationResult {
  const LicenseValidationResult({
    required this.valid,
    this.message,
    this.licenseActiveTo,
    this.licenseActiveFrom,
    this.deviceRegistrationId = 0,
    this.productRegistrationId = 0,
    this.projectName,
    this.baseUrl,
    this.projectUrl,
    this.deviceStatus,
    this.customerName,
    this.customerContactPerson,
    this.customerContact,
    this.numberOfLicence,
    this.isMandatoryUpdate,
    this.apkVersion,
    this.apkVersionCode,
    this.downloadUrl,
    this.mandDataSync,
    this.notificationIdentifier,
    this.partnerCode,
    this.merchantInfo,
    this.upiId,
    this.bankingName,
    this.currency,
    this.gprsEnable,
    this.authStatus,
    this.uniqueIdentifier,
    this.projectCode,
    this.productAuthResponse,
    this.deviceRegResponse,
    this.checkStatusResponse,
  });

  final bool valid;
  final String? message;
  final String? licenseActiveTo;
  final String? licenseActiveFrom;
  final int deviceRegistrationId;
  final int productRegistrationId;
  final String? projectName;
  final String? baseUrl;
  final String? projectUrl;
  final int? deviceStatus;
  final String? customerName;
  final String? customerContactPerson;
  final String? customerContact;
  final int? numberOfLicence;
  final int? isMandatoryUpdate;
  final String? apkVersion;
  final int? apkVersionCode;
  final String? downloadUrl;
  final int? mandDataSync;
  final String? notificationIdentifier;
  final String? partnerCode;
  final String? merchantInfo;
  final String? upiId;
  final String? bankingName;
  final String? currency;
  final String? gprsEnable;
  final String? authStatus;
  final String? uniqueIdentifier;
  final String? projectCode;
  final Map<String, dynamic>? productAuthResponse;
  final Map<String, dynamic>? deviceRegResponse;
  final Map<String, dynamic>? checkStatusResponse;
}

class CustomerRegistrationResult {
  const CustomerRegistrationResult({
    required this.success,
    this.customerId,
    this.message,
    this.rawResponse,
    this.baseUrl,
  });

  final bool success;
  final int? customerId;
  final String? message;
  final Map<String, dynamic>? rawResponse;
  final String? baseUrl;
}

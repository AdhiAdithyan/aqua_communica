/// Command code of a Receiver restart (AQRC 0x30, [RxCmd.restart]).
const _restartCmd = 0x30;

/// Result codes shared by the server command API and the Bluetooth AQRA frame
/// (spec v1.1 sections 15 and 16.3). One table for every device.
///
/// [cmd] is the command the result answers, when known: code 3 (BUSY) means a
/// stop hold for a pump start or stop, but the pump running or in stop hold for
/// a restart. [settings] is true for a settings write: code 3 there means the
/// pump or an update is running, not a stop hold.
String resultText(int code, {int? cmd, bool settings = false}) =>
    switch (code) {
      0 => 'OK',
      1 => 'No fresh level data',
      2 => 'Tank is full',
      3 =>
        cmd == _restartCmd
            ? 'The Receiver is busy: the pump is running or in stop hold. Restart when it is idle.'
            : settings
            ? 'The Receiver is busy: the pump is running or in stop hold. Try again shortly.'
            : 'Pump is in stop hold, try later',
      4 || 5 => 'Security check failed, try again',
      6 => 'Pump is not running',
      7 => 'Command was not understood',
      8 => 'Wrong receiver',
      9 => 'Invalid settings',
      10 => 'Could not save',
      11 => 'Command expired, or the device clock is not set',
      12 => 'This receiver or gateway does not support that command.',
      13 => 'The command values are not accepted.',
      _ => 'Unknown result ($code)',
    };

/// What an AQRA result from the Receiver means (firmware `aqua_mgmt.h`,
/// `AM_R_*`). Codes 0–8 match [resultText]. Codes 9–12 differ: on the Receiver
/// 11 is BAD_SETTINGS, not an expired command, and 12 and 13 are not sent by
/// firmware v1.2.1. Use this for every Bluetooth result, and [resultText] for
/// server results only.
String receiverResultText(int code, {int? cmd, bool settings = false}) =>
    switch (code) {
      9 => 'Settings out of range',
      10 => 'The Receiver could not save. Try again.',
      11 => 'Settings out of range',
      12 => 'This Receiver firmware does not support that command.',
      _ when code >= 0 && code <= 8 => resultText(
        code,
        cmd: cmd,
        settings: settings,
      ),
      _ => 'Unknown result ($code)',
    };

/// What a Gateway's answer means, for a Gateway command (server GATEWAY_TEXTS).
/// Code 2 is a full sender list here, not a full tank (on a Receiver, 2 is FULL).
/// [serverText] is the server's `reply.text`; when it is given, it is shown.
String gatewayResultText(int code, {String? serverText}) {
  if (serverText != null && serverText.isNotEmpty) return serverText;
  return switch (code) {
    0 => 'Done.',
    2 => "The Gateway's sender list is full.",
    3 => 'The Gateway is busy: an update is running.',
    7 => 'The Gateway did not understand the command.',
    10 => 'The Gateway could not store the change.',
    11 => 'The command expired, or the Gateway\'s clock is not set.',
    12 => "This Gateway's firmware does not have this command.",
    13 => 'The Gateway refused the values of the command.',
    _ => 'The Gateway refused the command.',
  };
}

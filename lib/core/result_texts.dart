/// Command code of a Receiver restart (AQRC 0x30, [RxCmd.restart]).
const _restartCmd = 0x30;

/// Result codes shared by the server command API and the Bluetooth AQRA frame
/// (spec v1.1 sections 15 and 16.3). One table for every device.
///
/// [cmd] is the command the result answers, when known: code 3 (BUSY) means a
/// stop hold for a pump start or stop, but a pump run or an update for a
/// restart.
String resultText(int code, {int? cmd}) => switch (code) {
  0 => 'OK',
  1 => 'No fresh level data',
  2 => 'Tank is full',
  3 =>
    cmd == _restartCmd
        ? 'The pump is running. Restart when it is idle.'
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

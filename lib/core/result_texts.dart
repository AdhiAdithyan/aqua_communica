/// Result codes shared by the server command API and the Bluetooth AQRA frame
/// (spec v1.1 sections 15 and 16.3). One table for every device.
String resultText(int code) => switch (code) {
      0 => 'OK',
      1 => 'No fresh level data',
      2 => 'Tank is full',
      3 => 'Pump is in stop hold, try later',
      4 || 5 => 'Security check failed, try again',
      6 => 'Pump is not running',
      7 => 'Command was not understood',
      8 => 'Wrong receiver',
      9 => 'Invalid settings',
      10 => 'Could not save',
      11 => 'Command expired',
      _ => 'Unknown result ($code)',
    };

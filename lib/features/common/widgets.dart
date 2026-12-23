import 'dart:math' as math;

import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/rx_frames.dart';
import '../../core/api_error.dart';
import '../../core/app_settings.dart';
import '../../data/level_rules.dart';
import 'theme.dart';

String errorText(Object e) =>
    e is ApiError ? e.message : 'Something went wrong: $e';

/// Message for a failed Bluetooth step with a Receiver.
String bleErrorText(Object e) => switch (e) {
  // A pump command that was sent says whether the pump is running (rx_link).
  TimeoutException(:final message)
      when message != null &&
          message.startsWith('No answer from the receiver. The pump') =>
    message,
  TimeoutException() =>
    'No answer from the receiver. Move closer and try again.',
  // The server signs every command: Bluetooth control needs the internet.
  ApiError(offline: true) =>
    'No internet. Bluetooth control still needs the internet for each '
        'command, because the server signs it. Move to better signal and '
        'try again.',
  FrameException(:final message) => message,
  FlutterBluePlusException() =>
    'The Bluetooth link failed. Move closer to the receiver and try again.',
  _ => errorText(e),
};

/// The user refused a phone permission (Bluetooth or Location).
bool isPermissionError(Object e) => '$e'.contains('ermission');

/// Way back for a user who refused a permission.
class OpenSettingsButton extends StatelessWidget {
  const OpenSettingsButton({super.key});

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.centerRight,
    child: TextButton(onPressed: openAppSettings, child: Text('Open settings')),
  );
}

/// Shown when a Bluetooth scan cannot start.
String scanErrorText(Object e) {
  final s = '$e';
  if (s.contains('Turn Bluetooth on')) return s;
  if (isPermissionError(e)) {
    return 'Allow Nearby devices for this app to find tanks and receivers '
        '(Location on Android 11 and older, Bluetooth on iPhone). If you '
        'chose Don\'t allow, tap Open settings.';
  }
  if (s.toLowerCase().contains('location')) {
    return 'Turn on Location: this phone needs it to scan for Bluetooth '
        'devices.';
  }
  return 'Could not scan for devices. Check that Bluetooth is on and try '
      'again.';
}

/// Shown when the link to a Receiver could not be set up.
String bleConnectError(Object e) => e is FrameException
    ? e.message
    : 'Could not connect to the receiver. Move closer, check that it has '
          'power, and try again.';

/// Shown when the link to a Receiver drops while a screen uses it.
const bleLostText =
    'The Bluetooth link to the receiver was lost. Move closer and reconnect.';

class ErrorView extends StatelessWidget {
  const ErrorView(
    this.error, {
    super.key,
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  /// A String is a message written for the user and is shown as it is.
  final Object error;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const IconTile(
            Icons.cloud_off,
            color: Aqua.error,
            background: Aqua.errorContainer,
            size: 56,
          ),
          const SizedBox(height: 16),
          Text(
            error is String ? error as String : errorText(error),
            textAlign: TextAlign.center,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: Text(retryLabel)),
          ],
        ],
      ),
    ),
  );
}

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  // A server time ahead of the phone clock is not "-42 s ago".
  if (d.isNegative) return 'just now';
  if (d.inSeconds < 60) return '${d.inSeconds} s ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return DateFormat('d MMM, HH:mm').format(t.toLocal());
}

String mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Rounded square with an icon: the brand mark and list leading icons.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.color = Aqua.primary,
    this.background = Aqua.surfaceLow,
    this.size = 40,
  });
  final IconData icon;
  final Color color, background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// Teal drop tile used as the app's mark in headers.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => IconTile(
    Icons.water_drop_outlined,
    color: Colors.white,
    background: Aqua.primary,
    size: size,
  );
}

/// [BrandMark] with water moving in the drop, for the loading screen. The
/// same drawing as the Android launch animation (launch_logo_animated.xml).
/// Stands still when the phone asks for less motion.
class AnimatedBrandMark extends StatefulWidget {
  const AnimatedBrandMark({super.key, this.size = 48});
  final double size;

  @override
  State<AnimatedBrandMark> createState() => _AnimatedBrandMarkState();
}

class _AnimatedBrandMarkState extends State<AnimatedBrandMark>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
    value: 0.5, // filled, where the Android launch animation ends
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: widget.size,
    height: widget.size,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Aqua.primary,
      borderRadius: BorderRadius.circular(widget.size * 0.3),
    ),
    child: CustomPaint(
      painter: _DropWater(_c),
      child: Icon(
        Icons.water_drop_outlined,
        color: Colors.white,
        size: widget.size * 0.5,
      ),
    ),
  );
}

class _DropWater extends CustomPainter {
  _DropWater(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    // Inside of the drop outline (Icons.water_drop_outlined at half size).
    final drop = Path()
      ..moveTo(0.5 * s, 0.667 * s)
      ..cubicTo(
        0.4306 * s,
        0.667 * s,
        0.375 * s,
        0.6133 * s,
        0.375 * s,
        0.5371 * s,
      )
      ..cubicTo(
        0.375 * s,
        0.4883 * s,
        0.416 * s,
        0.4238 * s,
        0.5 * s,
        0.3467 * s,
      )
      ..cubicTo(
        0.584 * s,
        0.4238 * s,
        0.625 * s,
        0.4883 * s,
        0.625 * s,
        0.5371 * s,
      )
      ..cubicTo(
        0.625 * s,
        0.6133 * s,
        0.5694 * s,
        0.667 * s,
        0.5 * s,
        0.667 * s,
      )
      ..close();
    // Level: up and down once per cycle, highest in the middle.
    final rise = (1 - math.cos(2 * math.pi * t.value)) / 2;
    final surface = s * (0.62 - 0.12 * rise);
    final water = Path()..moveTo(0, s);
    for (var i = 0; i <= 32; i++) {
      final x = i / 32;
      water.lineTo(
        x * s,
        surface + s * 0.012 * math.sin(2 * math.pi * (x * 8 + t.value * 2)),
      );
    }
    water
      ..lineTo(s, s)
      ..close();
    canvas
      ..save()
      ..clipPath(drop)
      ..drawPath(water, Paint()..color = Aqua.waterSurface)
      ..restore();
  }

  @override
  bool shouldRepaint(_DropWater old) => old.t != t;
}

/// App bar title in the design: brand mark, title, and a small subtitle.
class AquaTitle extends StatelessWidget {
  const AquaTitle(this.title, {super.key, this.subtitle, this.mark = true});
  final String title;
  final String? subtitle;
  final bool mark;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        if (mark) ...[const BrandMark(size: 36), const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.titleLarge,
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

enum Tone { primary, success, warning, error, neutral }

({Color fg, Color bg}) toneColors(Tone tone) => switch (tone) {
  Tone.primary => (fg: Aqua.onSecondaryContainer, bg: Aqua.secondaryContainer),
  Tone.success => (fg: Aqua.onSuccessContainer, bg: Aqua.successContainer),
  Tone.warning => (fg: Aqua.onWarningContainer, bg: Aqua.warningContainer),
  Tone.error => (fg: Aqua.onErrorContainer, bg: Aqua.errorContainer),
  Tone.neutral => (fg: Aqua.onSurfaceVariant, bg: Aqua.surfaceContainer),
};

/// Small rounded status label, optionally with a dot or an icon.
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    super.key,
    this.tone = Tone.neutral,
    this.dot = false,
    this.icon,
  });
  final String label;
  final Tone tone;
  final bool dot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: c.fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 14, color: c.fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: c.fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// White rounded card with the design's outline and inner padding.
class AquaCard extends StatelessWidget {
  const AquaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Tinted info box (the sign-in "device keys" note).
/// Shown above data kept from the last successful refresh.
class OfflineNote extends StatelessWidget {
  const OfflineNote({super.key});

  @override
  Widget build(BuildContext context) => const NoteBox(
    'No connection. Showing the last update; it refreshes when the '
    'connection is back.',
    icon: Icons.cloud_off,
    tone: Tone.warning,
  );
}

class NoteBox extends StatelessWidget {
  const NoteBox(
    this.text, {
    super.key,
    this.icon = Icons.lock_outline,
    this.tone = Tone.neutral,
  });
  final String text;
  final IconData icon;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = tone == Tone.neutral
        ? (fg: Aqua.primary, bg: Aqua.surfaceLow)
        : toneColors(tone);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(Aqua.rMd),
        border: Border.all(
          color: tone == Tone.neutral ? Aqua.outlineVariant : c.bg,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c.fg),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tone == Tone.neutral ? Aqua.onSurfaceVariant : c.fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bold field label above an input, as in the design's forms.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.labelLarge),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Section heading with an optional mono count on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
          ),
      ],
    ),
  );
}

/// Tank drawing with water fill and R1–R4 probe marks; grey when [level] is null.
///
/// The water moves to a new level and ripples while a level is shown. With
/// [filling] (inflow reported) drops fall in. Without a level nothing moves,
/// so old data never looks live. Stands still when the phone asks for less
/// motion.
class TankGauge extends StatefulWidget {
  const TankGauge({
    super.key,
    required this.level,
    this.size = 64,
    this.probes = false,
    this.filling = false,
  });
  final int? level;
  final double size;
  final bool probes, filling;

  @override
  State<TankGauge> createState() => _TankGaugeState();
}

class _TankGaugeState extends State<TankGauge> with TickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  /// Shown fill, 0–1.
  late final _fill = AnimationController(vsync: this);

  double get _target => (widget.level ?? 0).clamp(0, 100) / 100;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(TankGauge old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) _sync();
  }

  void _sync() {
    if (widget.level == null || MediaQuery.disableAnimationsOf(context)) {
      _wave.stop();
      _fill.value = _target;
      return;
    }
    if (!_wave.isAnimating) _wave.repeat();
    if (_fill.value != _target) {
      _fill.animateTo(
        _target,
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TankGauge(:level, :size, :probes, :filling) = widget;
    final w = size * (probes ? 0.56 : 0.72);
    final radius = BorderRadius.circular(size * (probes ? 0.1 : 0.18));
    return Container(
      width: w,
      height: size,
      decoration: BoxDecoration(
        color: level == null ? Aqua.surfaceContainer : Aqua.surfaceLow,
        borderRadius: radius,
        border: Border.all(color: Aqua.outlineVariant, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (level != null)
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _TankWater(_wave, _fill, filling: filling),
                ),
              ),
            ),
          if (probes)
            for (var i = 1; i <= 4; i++)
              Positioned(
                left: 8,
                bottom: (size * i * 0.25 - 10).clamp(4, size - 26),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(
                      alpha: level != null && level >= i * 25 ? 0.9 : 0.6,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'R$i',
                    style: Aqua.monoSm.copyWith(
                      color: Aqua.onSurface,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
          if (level == null)
            const Center(
              child: Icon(Icons.cloud_off_outlined, color: Aqua.outline),
            ),
        ],
      ),
    );
  }
}

class _TankWater extends CustomPainter {
  _TankWater(this.wave, this.fill, {required this.filling})
    : super(repaint: Listenable.merge([wave, fill]));
  final Animation<double> wave, fill;
  final bool filling;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: w, height: h) = size;
    if (fill.value <= 0 && !filling) return;
    final amp = h * (filling ? 0.016 : 0.009);
    // The ripple is centred on the level; a full tank keeps it just visible.
    final y = math.max(h * (1 - fill.value), amp * 2);

    if (filling) {
      // Three drops fall from the inlet, clear of the probe marks.
      final drop = Paint()..color = Aqua.waterSurface;
      for (var i = 0; i < 3; i++) {
        final p = (wave.value * 3 + i / 3) % 1;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * 0.74, p * p * y),
            width: h * 0.022,
            height: h * 0.04,
          ),
          drop,
        );
      }
    }
    if (fill.value <= 0) return;

    // [cycles] is whole, so the repeat has no jump.
    Path surface(double phase, int cycles) {
      final path = Path()..moveTo(0, h);
      for (var i = 0; i <= 24; i++) {
        final x = i / 24;
        final a = 2 * math.pi * (x * 1.5 + wave.value * cycles + phase);
        path.lineTo(x * w, y + amp * math.sin(a));
      }
      return path
        ..lineTo(w, h)
        ..close();
    }

    canvas.drawPath(
      surface(0.4, -1).shift(Offset(0, -h * 0.012)),
      Paint()..color = Aqua.waterSurface,
    );
    canvas.drawPath(
      surface(0, filling ? 2 : 1).shift(Offset(0, h * 0.008)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Aqua.water, Aqua.waterDeep],
        ).createShader(Rect.fromLTRB(0, y, w, math.max(h, y + 1))),
    );
  }

  @override
  bool shouldRepaint(_TankWater old) =>
      old.filling != filling || old.wave != wave || old.fill != fill;
}

/// Five band rows beside the tank; the reported band is filled.
class LevelBandLadder extends StatelessWidget {
  const LevelBandLadder({super.key, required this.level});
  final int? level;

  @override
  Widget build(BuildContext context) {
    final active = level == null ? null : bandLabel(level!);
    return Column(
      children: [
        for (final (min, label) in levelBands) ...[
          _BandRow(
            label: label,
            // The probe at a band's lower edge: R1 at 25 %, ... R4 at 100 %.
            probe: min == 0 ? null : 'R${min ~/ 25}',
            state: active == null
                ? _Band.unknown
                : label == active
                ? _Band.active
                : (min < level! ? _Band.wet : _Band.dry),
          ),
          if (min != 0) const SizedBox(height: 6),
        ],
      ],
    );
  }
}

enum _Band { active, wet, dry, unknown }

class _BandRow extends StatelessWidget {
  const _BandRow({
    required this.label,
    required this.probe,
    required this.state,
  });
  final String label;
  final String? probe;
  final _Band state;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border, tag) = switch (state) {
      _Band.active => (Aqua.primary, Colors.white, Aqua.primary, 'Active'),
      _Band.wet => (
        Aqua.primaryContainer,
        Colors.white,
        Aqua.primaryContainer,
        probe == null ? '' : '$probe · Wet',
      ),
      _Band.dry => (
        Aqua.surfaceLow,
        Aqua.onSurfaceVariant,
        Aqua.outlineVariant,
        probe == null ? '' : '$probe · Dry',
      ),
      _Band.unknown => (
        Aqua.surfaceLow,
        Aqua.outline,
        Aqua.outlineVariant,
        '—',
      ),
    };
    final style = Aqua.monoSm.copyWith(
      color: fg,
      fontWeight: state == _Band.active ? FontWeight.w700 : FontWeight.w400,
    );
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Aqua.rSm),
        border: Border.all(color: border),
      ),
      // Narrow ladders drop the probe name and keep Wet/Dry.
      child: LayoutBuilder(
        builder: (context, c) {
          final shortTag = c.maxWidth < 190 && tag.contains(' · ')
              ? tag.split(' · ').last
              : tag;
          return Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              if (shortTag.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(shortTag, maxLines: 1, style: style),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Label/value pair used in the pump controller's state grid.
class StatCell extends StatelessWidget {
  const StatCell(
    this.label,
    this.value, {
    super.key,
    this.valueColor,
    this.valueKey,
  });
  final String label, value;
  final Color? valueColor;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Aqua.onSurfaceVariant),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        key: valueKey,
        style: Aqua.monoMd.copyWith(color: valueColor ?? Aqua.onSurface),
      ),
    ],
  );
}

/// A failure that is not an API answer is a bug or a broken reply. It is
/// reported (debug console, crash reporting) so it is not swallowed. The
/// screen still treats the save as unconfirmed: it may have reached the server.
void reportUnexpected(Object e, StackTrace s) => FlutterError.reportError(
  FlutterErrorDetails(exception: e, stack: s, library: 'aqua communica'),
);

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// How the levels are drawn. The user picks one; step is the default.
enum ChartKind {
  step('Step'),
  line('Line'),
  area('Area'),
  bars('Bars'),
  scatter('Scatter'),
  pie('Pie');

  const ChartKind(this.label);
  final String label;
}

/// Level bands of the pie chart, from the bottom up.
const _bandLabels = ['0–25 %', '25–50 %', '50–75 %', '75–100 %'];

/// 24 h (5 min buckets) or 7 days (1 h buckets); chart of 0–100 %, drawn in
/// the style the user picks.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key, required this.txUid, required this.title});
  final String txUid, title;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  HistoryPeriod _period = HistoryPeriod.day;
  ChartKind _kind = ChartKind.step;

  @override
  Widget build(BuildContext context) {
    final key = (tx: widget.txUid, period: _period);
    final data = ref.watch(historyProvider(key));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'History – ${widget.title}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: SegmentedButton<HistoryPeriod>(
              key: const Key('historyPeriod'),
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              segments: const [
                ButtonSegment(
                  value: HistoryPeriod.day,
                  label: Text('24 hours'),
                ),
                ButtonSegment(value: HistoryPeriod.week, label: Text('7 days')),
                ButtonSegment(
                  value: HistoryPeriod.month,
                  label: Text('30 days'),
                ),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              key: const Key('chartKind'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in ChartKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
          ),
          Expanded(
            child: data.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorView(
                e,
                onRetry: () => ref.invalidate(historyProvider(key)),
              ),
              data: (pts) => pts.isEmpty
                  ? const Center(child: Text('No readings in this period.'))
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child: AquaCard(
                        padding: const EdgeInsets.fromLTRB(4, 20, 20, 8),
                        child: _Chart(pts, period: _period, kind: _kind),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart(this.pts, {required this.period, required this.kind});
  final List<LevelPoint> pts;
  final HistoryPeriod period;
  final ChartKind kind;

  @override
  Widget build(BuildContext context) => switch (kind) {
    ChartKind.bars => BarChart(_bars()),
    ChartKind.scatter => ScatterChart(_scatter()),
    ChartKind.pie => _pie(),
    _ => LineChart(_lines()),
  };

  /// Bottom-axis time format: clock time for a day, weekday for a week, day
  /// and month for a month.
  DateFormat get _fmt => switch (period) {
    HistoryPeriod.day => DateFormat('HH:mm'),
    HistoryPeriod.week => DateFormat('E'),
    HistoryPeriod.month => DateFormat('d MMM'),
  };

  FlGridData get _grid => FlGridData(
    horizontalInterval: 25,
    drawVerticalLine: false,
    getDrawingHorizontalLine: (_) => const FlLine(
      color: Aqua.outlineVariant,
      strokeWidth: 1,
      dashArray: [4, 4],
    ),
  );

  FlBorderData get _border => FlBorderData(
    show: true,
    border: const Border(bottom: BorderSide(color: Aqua.outlineVariant)),
  );

  /// Left axis in percent; the bottom labels come from [bottom].
  FlTitlesData _titles(String Function(double v) bottom, double interval) =>
      FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 25,
            reservedSize: 44,
            getTitlesWidget: (v, _) => Text(
              '${v.toInt()}%',
              style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: interval,
            reservedSize: 28,
            getTitlesWidget: (v, _) => Text(
              bottom(v),
              style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
            ),
          ),
        ),
      );

  /// Time label for a reading index (bars and scatter: one mark per reading).
  String _indexLabel(double v) {
    final fmt = _fmt;
    return fmt.format(pts[v.round().clamp(0, pts.length - 1)].t);
  }

  double get _indexInterval {
    final n = pts.length;
    return n <= 1 ? 1 : ((n - 1) / 4).roundToDouble().clamp(1, double.infinity);
  }

  /// Step, line and area: one line over time.
  LineChartData _lines() {
    final t0 = pts.first.t.millisecondsSinceEpoch.toDouble();
    double x(DateTime t) => (t.millisecondsSinceEpoch - t0) / 60000; // minutes
    final spots = [
      for (final p in pts)
        p.lvl == null ? FlSpot.nullSpot : FlSpot(x(p.t), p.lvl!.toDouble()),
    ];
    final fmt = _fmt;
    final span = x(pts.last.t);
    final filled = kind != ChartKind.line;
    return LineChartData(
      minY: 0,
      maxY: 100,
      gridData: _grid,
      borderData: _border,
      titlesData: _titles(
        (v) => fmt.format(
          DateTime.fromMillisecondsSinceEpoch((t0 + v * 60000).toInt()),
        ),
        span <= 0 ? 1 : span / 4,
      ),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isStepLineChart: kind == ChartKind.step,
          isCurved: kind == ChartKind.line,
          color: Aqua.primary,
          barWidth: 2.5,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: filled,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Aqua.primary.withValues(alpha: 0.28),
                Aqua.primary.withValues(alpha: 0.04),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One bar per reading, in time order. A reading without a level is an
  /// empty bar.
  BarChartData _bars() {
    final n = pts.length;
    // The bar chart asks for a label at every bar, so only every
    // [every]th bar gets one; the rest stay blank.
    final every = _indexInterval.round();
    return BarChartData(
      minY: 0,
      maxY: 100,
      gridData: _grid,
      borderData: _border,
      titlesData: _titles(
        (v) => v.round() % every == 0 ? _indexLabel(v) : '',
        _indexInterval,
      ),
      barGroups: [
        for (var i = 0; i < n; i++)
          BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: (pts[i].lvl ?? 0).toDouble(),
                color: pts[i].lvl == null ? Aqua.outlineVariant : Aqua.primary,
                width: n > 60 ? 2 : 6,
                borderRadius: BorderRadius.zero,
              ),
            ],
          ),
      ],
    );
  }

  /// One dot per reading; readings without a level are left out.
  ScatterChartData _scatter() {
    final n = pts.length;
    return ScatterChartData(
      minX: 0,
      maxX: n <= 1 ? 1 : (n - 1).toDouble(),
      minY: 0,
      maxY: 100,
      gridData: _grid,
      borderData: _border,
      titlesData: _titles(_indexLabel, _indexInterval),
      scatterSpots: [
        for (var i = 0; i < n; i++)
          if (pts[i].lvl != null)
            ScatterSpot(
              i.toDouble(),
              pts[i].lvl!.toDouble(),
              dotPainter: FlDotCirclePainter(
                radius: n > 60 ? 2 : 4,
                color: Aqua.primary,
                strokeWidth: 0,
              ),
            ),
      ],
    );
  }

  /// Share of readings in each level band. Readings without a level are not
  /// counted.
  Widget _pie() {
    final counts = List.filled(_bandLabels.length, 0);
    for (final p in pts) {
      final l = p.lvl;
      if (l == null) continue;
      counts[l >= 75
          ? 3
          : l >= 50
          ? 2
          : l >= 25
          ? 1
          : 0]++;
    }
    final total = counts.fold<int>(0, (a, b) => a + b);
    if (total == 0) {
      return const Center(child: Text('No level readings in this period.'));
    }
    Color colour(int i) => Aqua.primary.withValues(alpha: 0.35 + 0.2 * i);
    return Column(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 0,
              sections: [
                for (var i = 0; i < counts.length; i++)
                  if (counts[i] > 0)
                    PieChartSectionData(
                      value: counts[i].toDouble(),
                      color: colour(i),
                      radius: 110,
                      showTitle: true,
                      title: '${(counts[i] * 100 / total).round()}%',
                      titleStyle: Aqua.monoSm.copyWith(
                        color: i >= 2 ? Colors.white : Aqua.onSurface,
                      ),
                    ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 16,
          children: [
            for (var i = 0; i < counts.length; i++)
              if (counts[i] > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 12, height: 12, color: colour(i)),
                    const SizedBox(width: 6),
                    Text(
                      _bandLabels[i],
                      style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                    ),
                  ],
                ),
          ],
        ),
      ],
    );
  }
}

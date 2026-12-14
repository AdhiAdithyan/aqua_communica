import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// 24 h (5 min buckets) or 7 days (1 h buckets); step chart of 0–100 %.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key, required this.txUid, required this.title});
  final String txUid, title;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  bool _week = false;

  @override
  Widget build(BuildContext context) {
    final key = (tx: widget.txUid, week: _week);
    final data = ref.watch(historyProvider(key));
    return Scaffold(
      appBar: AppBar(title: Text('History – ${widget.title}')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              segments: const [
                ButtonSegment(value: false, label: Text('24 hours')),
                ButtonSegment(value: true, label: Text('7 days')),
              ],
              selected: {_week},
              onSelectionChanged: (s) => setState(() => _week = s.first),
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
                        child: _Chart(pts, week: _week),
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
  const _Chart(this.pts, {required this.week});
  final List<LevelPoint> pts;
  final bool week;

  @override
  Widget build(BuildContext context) {
    final t0 = pts.first.t.millisecondsSinceEpoch.toDouble();
    double x(DateTime t) => (t.millisecondsSinceEpoch - t0) / 60000; // minutes
    final spots = [
      for (final p in pts)
        p.lvl == null ? FlSpot.nullSpot : FlSpot(x(p.t), p.lvl!.toDouble()),
    ];
    final fmt = week ? DateFormat('E') : DateFormat('HH:mm');
    final span = x(pts.last.t);
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: 100,
        gridData: FlGridData(
          horizontalInterval: 25,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: Aqua.outlineVariant,
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: const Border(bottom: BorderSide(color: Aqua.outlineVariant)),
        ),
        titlesData: FlTitlesData(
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
              interval: span <= 0 ? 1 : span / 4,
              reservedSize: 28,
              getTitlesWidget: (v, _) => Text(
                fmt.format(
                  DateTime.fromMillisecondsSinceEpoch((t0 + v * 60000).toInt()),
                ),
                style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
              ),
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isStepLineChart: true,
            color: Aqua.primary,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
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
      ),
    );
  }
}

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

Widget barChartDemo(BuildContext context) => const BarChartDemo();

const _regions = [
  'North America',
  'Europe',
  'Asia Pacific',
  'Latin America',
  'Middle East',
  'Africa',
];

List<BeuiBarChartSeries> _series(int seed) {
  var state = seed;
  double random() {
    state = (state * 16807) % 2147483647;
    return state / 2147483647;
  }

  const scale = [1, .85, .7, .4, .3, .2];
  List<num> row(int base) => [
    for (final factor in scale) (base * factor * (.55 + random())).round(),
  ];
  return [
    BeuiBarChartSeries(
      id: 'subscriptions',
      name: 'Subscriptions',
      color: '#2563eb',
      values: row(120),
    ),
    BeuiBarChartSeries(
      id: 'services',
      name: 'Services',
      color: '#38bdf8',
      values: row(70),
    ),
    BeuiBarChartSeries(
      id: 'marketplace',
      name: 'Marketplace',
      color: '#0d9488',
      values: row(45),
    ),
  ];
}

/// Source preview controls and the deterministic seed-11 chart data.
class BarChartDemo extends StatefulWidget {
  const BarChartDemo({super.key});

  @override
  State<BarChartDemo> createState() => _BarChartDemoState();
}

class _BarChartDemoState extends State<BarChartDemo> {
  var _layout = BeuiBarChartLayout.grouped;
  var _orientation = BeuiBarChartOrientation.vertical;
  var _sorted = false;
  var _seed = 11;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 768),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Revenue by region',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          Text(
            'Demo data, in thousands of dollars',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Pills(
                values: BeuiBarChartLayout.values,
                value: _layout,
                onChanged: (value) => setState(() => _layout = value),
              ),
              _Pills(
                values: BeuiBarChartOrientation.values,
                value: _orientation,
                onChanged: (value) => setState(() => _orientation = value),
              ),
              BeuiButton(
                variant: BeuiButtonVariant.ghost,
                size: BeuiButtonSize.sm,
                onPressed: () => setState(() => _sorted = !_sorted),
                child: Text(_sorted ? 'Sorted by total' : 'Sort by total'),
              ),
              BeuiButton(
                variant: BeuiButtonVariant.ghost,
                size: BeuiButtonSize.sm,
                onPressed: () =>
                    setState(() => _seed = (_seed * 48271) % 2147483647),
                child: const Text('New data'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          BeuiBarChart(
            key: ValueKey(_orientation),
            series: _series(_seed),
            categories: _regions,
            layout: _layout,
            orientation: _orientation,
            sort: _sorted ? BeuiBarChartSort.descending : BeuiBarChartSort.none,
            label: 'Illustrative revenue by region',
            formatValue: (value) => '\$${value.toStringAsFixed(0)}K',
            formatTick: (value) =>
                value == 0 ? '\$0' : '\$${value.toStringAsFixed(0)}K',
          ),
        ],
      ),
    ),
  );
}

/// The preview's quiet pill tabs: the selected one is the page color
/// (`indicatorClassName="bg-background"`), not a primary fill.
class _Pills<T extends Enum> extends StatelessWidget {
  const _Pills({
    required this.values,
    required this.value,
    required this.onChanged,
  });

  final List<T> values;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BeuiColors.resolve(context);
    return Theme(
      data: theme.copyWith(
        extensions: [
          ...theme.extensions.values.where((e) => e is! BeuiColors),
          colors.copyWith(
            primary: colors.background,
            primaryForeground: colors.foreground,
          ),
        ],
      ),
      child: BeuiTabs<T>(
        value: value,
        onChanged: onChanged,
        // Two short tabs: hug them instead of filling a scrolling row.
        wrap: true,
        tabs: [
          for (final item in values)
            BeuiTab(
              value: item,
              label: Text(item.name[0].toUpperCase() + item.name.substring(1)),
            ),
        ],
      ),
    );
  }
}

/// Caller-data composition matching the source's stacked, descending example.
class BarChartUsageDemo extends StatelessWidget {
  const BarChartUsageDemo({
    super.key,
    required this.series,
    required this.categories,
  });
  final List<BeuiBarChartSeries> series;
  final List<String> categories;

  @override
  Widget build(BuildContext context) => BeuiBarChart(
    series: series,
    categories: categories,
    layout: BeuiBarChartLayout.stacked,
    sort: BeuiBarChartSort.descending,
    label: 'Revenue by region',
    formatValue: (value) => '\$${value.toStringAsFixed(0)}',
    child: const Column(
      children: [
        BeuiBarChartPlot(),
        SizedBox(height: 12),
        BeuiBarChartTooltip(),
        SizedBox(height: 12),
        BeuiBarChartLegend(),
      ],
    ),
  );
}

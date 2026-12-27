import 'package:flutter/material.dart';

class Bar {
  const Bar(
      {required this.value,
      required this.label,
      required this.details,
      this.strong = true});

  final double value;

  /// Under the bar.
  final String label;

  /// Shown when the bar is pressed.
  final String details;

  /// Strong bars are days with the goal completed.
  final bool strong;
}

class BarChart extends StatefulWidget {
  const BarChart({super.key, required this.bars, required this.hint});

  final List<Bar> bars;
  final String hint;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? _selected;

  @override
  void didUpdateWidget(BarChart old) {
    super.didUpdateWidget(old);
    if (old.bars.length != widget.bars.length) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final bars = widget.bars;
    final top = bars.fold(0.0, (m, b) => b.value > m ? b.value : m);
    // Too many labels would run into one another.
    final every = (bars.length / 8).ceil();
    final selected = _selected;
    return Column(
      children: [
        Text(
            selected != null && selected < bars.length
                ? bars[selected].details
                : widget.hint,
            textAlign: TextAlign.center,
            style: small),
        const SizedBox(height: 8),
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, bar) in bars.indexed)
                Expanded(
                  child: Semantics(
                    label: bar.details,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _selected = i),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: bars.length > 14 ? 1 : 4),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            widthFactor: 1,
                            heightFactor: top == 0 ? 0 : bar.value / top,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: i == selected
                                    ? colors.tertiary
                                    : bar.strong
                                        ? colors.primary
                                        : colors.primary
                                            .withValues(alpha: 0.4),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        ExcludeSemantics(
          child: SizedBox(
            height: 20,
            child: Row(
              children: [
                for (final (i, bar) in bars.indexed)
                  Expanded(
                    child: i % every == 0
                        ? OverflowBox(
                            minWidth: 48,
                            maxWidth: 48,
                            child: Text(bar.label,
                                textAlign: TextAlign.center,
                                style: small,
                                maxLines: 1))
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

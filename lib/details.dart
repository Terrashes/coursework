import 'package:flutter/material.dart';

import 'history.dart';
import 'rates.dart';
import 'rates_api.dart';
import 'main.dart' show LoadError;

class Details extends StatefulWidget {
  const Details(this.item, this.date, this.api, {super.key});
  final Currency item;
  final DateTime date;
  final RatesApi api;

  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  int days = 30;
  late Future<History> data = load();
  Future<History> load() => widget.api.history(widget.item, widget.date, days);
  void change(int period) => setState(() {
    days = period;
    data = load();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.item.code)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(widget.item.name, style: Theme.of(context).textTheme.titleLarge),
        Text(
          '${widget.item.rate.toStringAsFixed(4)} ₽',
          style: Theme.of(context).textTheme.displaySmall,
        ),
        Text('За 1 ${widget.item.code} на ${dateLabel(widget.date)}'),
        const SizedBox(height: 24),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 7, label: Text('7 дней')),
            ButtonSegment(value: 30, label: Text('30 дней')),
            ButtonSegment(value: 365, label: Text('Год')),
          ],
          selected: {days},
          onSelectionChanged: (selected) => change(selected.first),
        ),
        const SizedBox(height: 24),
        FutureBuilder(
          future: data,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return LoadError(
                retry: () => change(days),
                message: snapshot.error.toString(),
              );
            }
            final history = snapshot.requireData;
            return Column(
              children: [
                RateChart(history, key: ValueKey(days)),
                Text(
                  history.source,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class RateChart extends StatefulWidget {
  const RateChart(this.history, {super.key});
  final History history;
  @override
  State<RateChart> createState() => _RateChartState();
}

class _RateChartState extends State<RateChart> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final h = widget.history;
    final index = selected ?? h.values.length - 1;
    return Card(
      color: Colors.white,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              '${h.days[index]}  ·  ${h.values[index].toStringAsFixed(4)} ₽',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, box) {
                void select(double x) => setState(
                  () => selected =
                      (x.clamp(0, box.maxWidth) /
                              box.maxWidth *
                              (h.values.length - 1))
                          .round(),
                );
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (event) => select(event.localPosition.dx),
                  onHorizontalDragUpdate: (event) =>
                      select(event.localPosition.dx),
                  child: CustomPaint(
                    size: Size(box.maxWidth, 180),
                    painter: LinePainter(h, index),
                  ),
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(h.days.first), Text(h.days.last)],
            ),
            const Divider(height: 32),
            Wrap(
              spacing: 18,
              children: [
                Text('Мин. ${h.low.toStringAsFixed(4)}'),
                Text('Макс. ${h.high.toStringAsFixed(4)}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class LinePainter extends CustomPainter {
  LinePainter(this.history, this.index);
  final History history;
  final int index;
  @override
  void paint(Canvas canvas, Size size) {
    final h = history;
    final range = h.high - h.low;
    Offset point(int i) {
      final x = h.values.length == 1 ? 0.5 : i / (h.values.length - 1);
      final y = range == 0 ? 0.5 : (h.high - h.values[i]) / range;
      return Offset(x * size.width, 8 + y * (size.height - 16));
    }

    final line = Paint()
      ..color = const Color(0xff007660)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (int i = 1; i < h.values.length; i++) {
      canvas.drawLine(point(i - 1), point(i), line);
    }
    canvas.drawCircle(point(index), 6, line);
  }

  @override
  bool shouldRepaint(LinePainter old) =>
      old.history != history || old.index != index;
}

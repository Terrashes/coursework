import 'details.dart';

import 'package:flutter/material.dart';

import 'rates.dart';
import 'rates_bloc.dart';

class RatesList extends StatefulWidget {
  const RatesList({
    super.key,
    required this.rates,
    required this.bloc,
    required this.onlyFavorites,
  });
  final Rates rates;
  final RatesBloc bloc;
  final bool onlyFavorites;
  @override
  State<RatesList> createState() => _RatesListState();
}

class _RatesListState extends State<RatesList> {
  String query = '';

  Future<void> editTarget(Currency item) async {
    final bloc = widget.bloc;
    final value = await showDialog<String>(
      context: context,
      builder: (context) {
        final form = GlobalKey<FormState>();
        String input = bloc.targets[item.code]?.toString() ?? '';
        return AlertDialog(
          title: Text('Уведомить, когда ${item.code} ≥'),
          content: Form(
            key: form,
            child: TextFormField(
              initialValue: input,
              autofocus: true,
              decoration: const InputDecoration(suffixText: '₽'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (text) => input = text,
              validator: (text) {
                try {
                  positive(text);
                  return null;
                } on FormatException {
                  return 'Введите курс больше нуля';
                }
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Отключить'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, input);
                }
              },
              child: const Text('Сохранить'),
            ),
          ],
        );
      },
    );
    if (value != null && mounted) {
      await bloc.setTarget(item.code, value.isEmpty ? null : positive(value));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloc = widget.bloc;
    final items = widget.rates.items
        .where(
          (item) =>
              item.matches(query) &&
              (!widget.onlyFavorites || bloc.favorites.contains(item.code)),
        )
        .toList();
    return RefreshIndicator(
      onRefresh: bloc.refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            pinned: true,
            title: Text(widget.onlyFavorites ? 'Избранное' : 'Курсы валют'),
            actions: [
              IconButton(
                onPressed: bloc.refresh,
                tooltip: 'Обновить',
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ЦБ РФ  ·  ${dateLabel(widget.rates.date)}  ·  ₽ за 1 единицу',
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    onChanged: (value) => setState(() => query = value),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Название или код валюты',
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  query.isEmpty
                      ? 'Отметьте валюты звёздочкой'
                      : 'Ничего не найдено',
                ),
              ),
            ),
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final target = bloc.targets[item.code];
              return Card(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Column(
                  children: [
                    RateTile(
                      item: item,
                      selected: bloc.favorites.contains(item.code),
                      toggle: () => bloc.toggle(item.code),
                      open: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              Details(item, widget.rates.date, bloc.api),
                        ),
                      ),
                    ),
                    if (widget.onlyFavorites)
                      TextButton.icon(
                        onPressed: () => editTarget(item),
                        icon: const Icon(Icons.notifications_none),
                        label: Text(
                          target == null
                              ? 'Задать курс'
                              : 'При курсе от $target ₽',
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class RateTile extends StatelessWidget {
  const RateTile({
    super.key,
    required this.item,
    required this.selected,
    required this.toggle,
    required this.open,
  });
  final Currency item;
  final bool selected;
  final VoidCallback toggle, open;
  @override
  Widget build(BuildContext context) {
    final previous = item.previous;
    final change = previous == null ? null : item.rate - previous;
    return ListTile(
      onTap: open,
      contentPadding: const EdgeInsets.only(left: 4, right: 16),
      leading: IconButton(
        tooltip: selected ? 'Убрать из избранного' : 'В избранное',
        onPressed: toggle,
        icon: Icon(
          selected ? Icons.star : Icons.star_border,
          color: selected ? Colors.orange.shade800 : null,
        ),
      ),
      title: Text(
        item.code,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${item.rate.toStringAsFixed(4)} ₽',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            change == null
                ? '—'
                : "${change > 0 ? '+' : ''}${change.toStringAsFixed(4)}",
            style: TextStyle(
              color: change == null
                  ? Colors.grey
                  : (change < 0 ? Colors.red.shade800 : Colors.teal.shade800),
            ),
          ),
        ],
      ),
    );
  }
}

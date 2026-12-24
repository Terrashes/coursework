import 'converter.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'rates_api.dart';
import 'rates_bloc.dart';
import 'rates_list.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(Tracker(SharedPreferences.getInstance()));
}

class Tracker extends StatelessWidget {
  const Tracker(this.storage, {super.key, this.client});
  final http.Client? client;
  final Future<SharedPreferences> storage;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Currency Tracker',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xff006857),
      scaffoldBackgroundColor: const Color(0xfff4f6f7),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: FutureBuilder(
      future: storage,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return const Scaffold(
            body: Center(child: Text('Не удалось открыть хранилище')),
          );
        if (!snapshot.hasData)
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        return Home(storage: snapshot.data!, client: client);
      },
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.storage, this.client});
  final http.Client? client;
  final SharedPreferences storage;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final RatesBloc bloc;
  late final StreamSubscription<String> subscription;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    bloc = RatesBloc(RatesApi(widget.client ?? http.Client(), widget.storage));
    subscription = bloc.alerts.listen((message) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    });
    bloc.refresh();
  }

  @override
  void dispose() {
    subscription.cancel();
    bloc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (index) => setState(() => tab = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.show_chart), label: 'Курсы'),
        NavigationDestination(icon: Icon(Icons.swap_horiz), label: 'Конвертер'),
        NavigationDestination(
          icon: Icon(Icons.star_outline),
          label: 'Избранное',
        ),
      ],
    ),
    body: SafeArea(
      child: StreamBuilder(
        stream: bloc.states,
        initialData: bloc.state,
        builder: (context, snapshot) {
          final state = snapshot.requireData;
          final rates = state.rates;
          if (rates == null) {
            if (state.loading)
              return const Center(child: CircularProgressIndicator());
            return LoadError(retry: bloc.refresh, message: state.error);
          }
          return Column(
            children: [
              if (state.loading) const LinearProgressIndicator(),
              if (state.offline)
                const Text('Нет обновлений · сохранённые данные'),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: tab == 1
                      ? Converter(
                          rates,
                          key: ValueKey(
                            rates.items.map((item) => item.code).join(),
                          ),
                        )
                      : RatesList(
                          key: ValueKey(tab),
                          rates: rates,
                          bloc: bloc,
                          onlyFavorites: tab == 2,
                        ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.retry, this.message});
  final VoidCallback retry;
  final String? message;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_outlined, size: 42),
        const Text('Не удалось загрузить курсы'),
        if (message != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              message!,
              textAlign: TextAlign.center,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        FilledButton(onPressed: retry, child: const Text('Повторить')),
      ],
    ),
  );
}

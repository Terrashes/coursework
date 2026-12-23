import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'rates.dart';
import 'rates_api.dart';

class RatesState {
  const RatesState(
    this.rates, {
    this.loading = false,
    this.offline = false,
    this.error,
  });
  final Rates? rates;
  final bool loading, offline;
  final String? error;
}

/// The screens send actions here and listen for changes in the same list.
class RatesBloc {
  RatesBloc(this.api) {
    state = RatesState(api.cached(), loading: true);
    favorites.addAll(api.storage.getStringList('favorites') ?? []);
    final saved = api.storage.getString('targets');
    if (saved != null) {
      targets.addAll(Map<String, double>.from(jsonDecode(saved)));
    }
  }

  final RatesApi api;
  final favorites = <String>{};
  final targets = <String, double>{};
  final _states = StreamController<RatesState>.broadcast();
  final _alerts = StreamController<String>.broadcast();
  Stream<RatesState> get states => _states.stream;
  Stream<String> get alerts => _alerts.stream;
  late RatesState state;
  bool _busy = false;

  void _emit(RatesState next) {
    state = next;
    if (!_states.isClosed) _states.add(next);
  }

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    final old = state.rates;
    _emit(RatesState(old, loading: true));
    try {
      final rates = await api.fetch();
      if (_states.isClosed) return;
      _emit(RatesState(rates));
      for (final item in rates.items) {
        final target = targets[item.code];
        if (target != null && item.rate >= target) {
          _alerts.add(
            '${item.code} достиг курса ${item.rate.toStringAsFixed(4)} ₽',
          );
          targets.remove(item.code);
        }
      }
      await _saveTargets();
    } catch (error) {
      debugPrint('Rates refresh failed: $error');
      _emit(RatesState(old, offline: true, error: error.toString()));
    } finally {
      _busy = false;
    }
  }

  Future<void> toggle(String code) async {
    if (!favorites.add(code)) {
      favorites.remove(code);
      targets.remove(code);
      await _saveTargets();
    }
    _emit(
      RatesState(state.rates, loading: state.loading, offline: state.offline),
    );
    await api.storage.setStringList('favorites', favorites.toList());
  }

  Future<void> setTarget(String code, double? value) async {
    if (value == null) {
      targets.remove(code);
    } else {
      if (!favorites.contains(code)) throw ArgumentError.value(code);
      targets[code] = positive(value);
    }
    _emit(
      RatesState(state.rates, loading: state.loading, offline: state.offline),
    );
    await _saveTargets();
  }

  Future<bool> _saveTargets() =>
      api.storage.setString('targets', jsonEncode(targets));

  void dispose() {
    _states.close();
    _alerts.close();
    api.client.close();
  }
}

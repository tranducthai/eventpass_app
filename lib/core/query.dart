import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api_client.dart';

/// A small cache of server data shared between screens: the role React Query plays on the web.
/// Keys are paths like "event/<id>", so a whole family can be invalidated by its prefix.
final queries = QueryStore();

class QueryStore {
  final Map<String, QueryEntry> _entries = {};

  QueryEntry entry(String key) => _entries.putIfAbsent(key, () => QueryEntry(key));

  /// Refetches what is on screen and marks the rest stale.
  void invalidate(String prefix) {
    for (final e in _entries.values.toList()) {
      if (e.key == prefix || e.key.startsWith('$prefix/')) e.invalidate();
    }
  }

  void invalidateAll() {
    for (final e in _entries.values.toList()) {
      e.invalidate();
    }
  }

  /// Signed out: nothing of the account may stay.
  void reset() {
    for (final e in _entries.values.toList()) {
      e.drop();
    }
    _entries.removeWhere((_, e) => !e.hasListeners);
  }

  void remove(String key) => _entries[key]?.drop();

  T? peek<T>(String key) {
    final d = _entries[key]?.data;
    return d is T ? d : null;
  }

  void set<T>(String key, T data) => entry(key).setData(data);

  void update<T>(String key, T Function(T? old) f) {
    final e = entry(key);
    final d = e.data;
    e.setData(f(d is T ? d : null));
  }
}

class QueryEntry {
  final String key;
  QueryEntry(this.key);

  Object? data;
  Object? error;
  bool fetching = false;
  bool stale = false;
  DateTime? updatedAt;

  Future<Object?> Function()? _fetch;
  Duration? Function()? _interval;
  Timer? _timer;
  Duration? _armed;
  int _generation = 0;
  int _retries = 1;
  final Set<VoidCallback> _listeners = {};

  bool get hasListeners => _listeners.isNotEmpty;

  void listen(VoidCallback f) => _listeners.add(f);

  void unlisten(VoidCallback f) {
    _listeners.remove(f);
    if (_listeners.isEmpty) _disarm();
  }

  void _notify() {
    for (final l in _listeners.toList()) {
      l();
    }
  }

  void setData(Object? value) {
    data = value;
    error = null;
    stale = false;
    updatedAt = DateTime.now();
    _notify();
  }

  void invalidate() {
    stale = true;
    if (hasListeners && _fetch != null) unawaited(refetch());
  }

  void drop() {
    _generation++;
    data = null;
    error = null;
    updatedAt = null;
    fetching = false;
    _disarm();
    if (hasListeners && _fetch != null) {
      unawaited(refetch());
    }
  }

  bool olderThan(Duration age) => stale || updatedAt == null || DateTime.now().difference(updatedAt!) > age;

  Future<void> refetch() async {
    final fetch = _fetch;
    if (fetch == null) return;
    final gen = ++_generation; // a newer fetch wins over one still under way
    fetching = true;
    _notify();
    Object? result;
    Object? failure;
    for (var attempt = 0;; attempt++) {
      failure = null;
      try {
        result = await fetch();
        break;
      } catch (e) {
        failure = e;
        final retryable = e is! ApiException || e.status >= 500;
        if (!retryable || attempt >= _retries) break;
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (gen != _generation) return;
      }
    }
    if (gen != _generation) return;
    fetching = false;
    stale = false;
    if (failure == null) {
      data = result;
      error = null;
      updatedAt = DateTime.now();
    } else {
      error = failure;
    }
    _notify();
    _armed = null;
    _arm();
  }

  /// Schedules the next poll; a changed interval takes effect at once.
  void _arm() {
    final next = hasListeners ? _interval?.call() : null;
    if (next == null) return _disarm();
    if (_timer != null && _timer!.isActive && _armed == next) return;
    _timer?.cancel();
    _armed = next;
    _timer = Timer(next, () => unawaited(refetch()));
  }

  void _disarm() {
    _timer?.cancel();
    _timer = null;
    _armed = null;
  }
}

class QueryResult<T> {
  final T? data;
  final Object? error;
  final bool fetching;
  final Future<void> Function() refetch;
  const QueryResult(this.data, this.error, this.fetching, this.refetch);

  bool get isLoading => data == null && error == null;
  bool get isError => data == null && error != null;
}

/// Lets a State read cached server data from its build method:
///
///   final event = query('event/$id', () => eventsApi.getById(id));
///
/// The widget rebuilds when the data changes, and stops listening to a key its last build didn't ask for.
mixin QueryMixin<W extends StatefulWidget> on State<W> {
  final Map<String, QueryEntry> _subs = {};
  Set<String> _used = {};
  bool _cleanupScheduled = false;

  QueryResult<T> query<T>(
    String key,
    Future<T> Function() fetch, {
    bool enabled = true,
    Duration staleTime = const Duration(seconds: 2),
    Duration? Function(T? data)? interval,
    int retries = 1,
  }) {
    if (!enabled) return QueryResult<T>(null, null, false, () async {});
    final e = queries.entry(key);
    e._fetch = fetch;
    e._retries = retries;
    e._interval = interval == null
        ? null
        : () {
            final d = e.data;
            return interval(d is T ? d : null);
          };
    _used.add(key);
    _scheduleCleanup();
    if (!_subs.containsKey(key)) {
      _subs[key] = e;
      e.listen(_onQueryChange);
      if (!e.fetching && e.olderThan(staleTime)) {
        // After this build: fetching notifies listeners.
        scheduleMicrotask(() {
          if (!e.fetching && e.hasListeners) unawaited(e.refetch());
        });
      }
    }
    if (!e.fetching) e._arm();
    final d = e.data;
    return QueryResult<T>(d is T ? d : null, e.error, e.fetching, e.refetch);
  }

  void _scheduleCleanup() {
    if (_cleanupScheduled) return;
    _cleanupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cleanupScheduled = false;
      final used = _used;
      _used = {};
      if (!mounted) return;
      _subs.removeWhere((key, e) {
        if (used.contains(key)) return false;
        e.unlisten(_onQueryChange);
        return true;
      });
    });
  }

  void _onQueryChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final e in _subs.values) {
      e.unlisten(_onQueryChange);
    }
    _subs.clear();
    super.dispose();
  }
}

/// busy + error around one action, for forms and buttons.
mixin ActionMixin<W extends StatefulWidget> on State<W> {
  bool busy = false;
  String? error;

  /// True when it went through.
  Future<bool> act(Future<void> Function() f, {String? fallback}) async {
    if (busy) return false;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
      return true;
    } catch (e) {
      if (mounted) setState(() => error = errorText(e, fallback));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

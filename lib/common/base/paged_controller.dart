import 'package:flutter/foundation.dart';

typedef PageLoader<T> = Future<List<T>> Function(int page, int pageSize);

/// 页码从 1 开始。失败时保留已提交的内容和页码，重试同一页。
class PagedController<T> extends ChangeNotifier {
  PagedController(this._load, {this.pageSize = 20}) {
    if (pageSize <= 0) throw ArgumentError.value(pageSize, 'pageSize');
  }

  final PageLoader<T> _load;
  final int pageSize;
  List<T> _items = const [];
  List<T> get items => _items;
  int _page = 0;
  int get page => _page;
  bool _hasMore = true;
  bool get hasMore => _hasMore;
  Object? _error;
  Object? get error => _error;
  bool _loading = false;
  bool get loading => _loading;
  bool _disposed = false;
  int _generation = 0;

  int _lastRequested = 1;
  bool get refreshFailed => _error != null && _lastRequested == 1;

  Future<void> retry() async {
    if (!_loading && _error != null) await _fetch(_lastRequested);
  }

  Future<void> refresh() => _fetch(1);

  Future<void> loadMore() async {
    if (!_loading && _hasMore) await _fetch(_page + 1);
  }

  Future<void> _fetch(int next) async {
    if (_disposed) return;
    final generation = ++_generation;
    _lastRequested = next;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final rows = await _load(next, pageSize);
      if (_disposed || generation != _generation) return;
      _items = List<T>.unmodifiable([if (next > 1) ..._items, ...rows]);
      _page = next;
      _hasMore = rows.length >= pageSize;
    } catch (e) {
      if (!_disposed && generation == _generation) _error = e;
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

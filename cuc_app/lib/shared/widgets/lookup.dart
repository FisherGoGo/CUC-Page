import 'package:cuc_page/core/sync/contracts.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:material_ui/material_ui.dart';

/// Used by views which exist only after the user requests a lookup. A rebuild
/// or a clock tick must not repeat a query. Dispose cancels any queued read.
class CampusLookup<T> extends StatefulWidget {
  const CampusLookup({
    super.key,
    required this.data,
    required this.read,
    required this.label,
    required this.builder,
  });
  final CampusData data;
  final Future<T> Function() read;
  final String label;
  final Widget Function(T result, VoidCallback refresh) builder;
  @override
  State<CampusLookup<T>> createState() => _CampusLookupState<T>();
}

class _CampusLookupState<T> extends State<CampusLookup<T>> {
  T? _result;
  String? _error;
  bool _waiting = false;
  late final CampusData _data = widget.data;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _request();
    });
  }

  void _request() {
    if (!mounted) return;
    if (_data.busy) {
      if (!_waiting) setState(() => _waiting = true);
      _data.addListener(_ready);
    } else {
      if (_waiting) setState(() => _waiting = false);
      _load();
    }
  }

  void _ready() {
    if (_data.busy) return;
    _data.removeListener(_ready);
    // Let the previous operation finish notifying listeners. Another
    // waiting widget may have acquired the shared WebView in the meantime.
    Future.microtask(_request);
  }

  void _refresh() {
    setState(() {
      _result = null;
      _error = null;
    });
    _request();
  }

  Future<void> _load() async {
    try {
      final result = await widget.read();
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = lookupMessage(error));
    }
  }

  @override
  void dispose() {
    _data.removeListener(_ready);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result != null) return widget.builder(result, _refresh);
    if (_error != null) return LookupError(_error!, retry: _refresh);
    return LookupLoading(_waiting ? '等待当前查询完成' : widget.label);
  }
}

String lookupMessage(Object error) =>
    error is SyncIssue ? error.label : '未能获取信息，请稍后重试';

class LookupLoading extends StatelessWidget {
  const LookupLoading(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 26),
    child: Row(
      children: [
        const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, style: style(15, color: context.muted)),
        ),
      ],
    ),
  );
}

class LookupError extends StatelessWidget {
  const LookupError(this.message, {super.key, required this.retry});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(message, style: style(15, color: context.muted)),
        ),
        TextButton(onPressed: retry, child: const Text('重试')),
      ],
    ),
  );
}

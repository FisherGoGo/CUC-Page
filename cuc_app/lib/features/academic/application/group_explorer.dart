import 'package:cuc_page/features/academic/domain/audit_snapshot.dart';

/// Expansion belongs to a particular snapshot. Filtering traverses collapsed
/// branches without altering which groups the user had expanded manually.
final class GroupExplorer {
  GroupExplorer(this.data);
  final AuditSnapshot data;
  final _expanded = <int>{};
  bool incomplete = false;
  bool _searching = false;
  String searchText = '';
  bool get searching => _searching;
  String get query => searchText.trim().toLowerCase();
  bool get filtered => incomplete || query.isNotEmpty;

  void toggleSearch() {
    _searching = !_searching;
    searchText = '';
  }

  bool expanded(int i) => _expanded.contains(i);
  void toggle(int i) {
    if (!_expanded.remove(i)) _expanded.add(i);
  }

  List<(int, int)> visible() {
    final flat = <(int, int)>[];
    final query = this.query;
    int priority(int i) => data.nodes[i].result.index;
    final stack = <(int, int)>[];
    void add(List<int> children, int depth) {
      final sorted = children.toList()
        ..sort((a, b) {
          final order = priority(a) - priority(b);
          return order == 0 ? a - b : order;
        });
      stack.addAll(sorted.reversed.map((i) => (i, depth)));
    }

    add(data.roots, 0);
    while (stack.isNotEmpty) {
      final (i, depth) = stack.removeLast();
      final n = data.nodes[i];
      if ((!incomplete || n.result == AuditStatus.incomplete) &&
          (query == '' ||
              [
                n.name,
                n.code,
                n.type,
                n.rule?.description,
                n.rule?.type,
              ].any((s) => s?.toLowerCase().contains(query) ?? false))) {
        flat.add((i, depth));
      }
      if (expanded(i) || incomplete || query != '') {
        add(n.children, depth + 1);
      }
    }
    return flat;
  }
}

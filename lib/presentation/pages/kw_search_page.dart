// lib/presentation/pages/kw_search_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../domain/repositories/kw_repository.dart';
import 'kw_person_detail_page.dart';

// SearchResult 타입을 강제하지 않고, repo.search(...) 반환값을 그대로 사용
final _searchProvider = FutureProvider.family.autoDispose((ref, String q) async {
  final KWRepository repo = await ref.watch(kwRepositoryProvider.future);
  return repo.search(q, limitPerSection: 30);
});

class KWSearchPage extends ConsumerStatefulWidget {
  const KWSearchPage({super.key});
  @override
  ConsumerState<KWSearchPage> createState() => _KWSearchPageState();
}

class _KWSearchPageState extends ConsumerState<KWSearchPage> {
  final _ctrl = TextEditingController();
  String _q = '';
  Timer? _deb;

  @override
  void dispose() {
    _deb?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _setQuery(String v) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 300), () {
      setState(() => _q = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = (_q.isEmpty) ? null : ref.watch(_searchProvider(_q));

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(
                      hintText: '이름, 조직, 직함, 자산 상세…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: _setQuery,
                    onSubmitted: _setQuery,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _setQuery(_ctrl.text),
                  child: const Text('Go'),
                ),
              ],
            ),
          ),
          if (async == null)
            const Expanded(
              child: Center(child: Text('검색어를 입력하세요')),
            )
          else
            Expanded(
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, st) => Center(child: Text('Error: $e')),
                data: (r) {
                  // r은 repo.search(...)가 돌려준 객체(dynamic)
                  final persons = (r.persons as List?) ?? const [];
                  final assets = (r.assets as List?) ?? const [];
                  final holdings = (r.holdings as List?) ?? const [];

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                    children: [
                      _Section(
                        title: 'Persons',
                        children: persons.map((h) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.person_outline),
                              title: Text('${h.title}'),
                              subtitle: Text('${h.subtitle}'),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => KWPersonDetailPage(personId: '${h.id}'),
                                  ),
                                );
                              },
                            )),
                      ),
                      _Section(
                        title: 'Assets',
                        children: assets.map((h) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.inventory_2_outlined),
                              title: Text('${h.title}'),
                              subtitle: Text('${h.subtitle}'),
                              onTap: () => _showAssetDetail(context, '${h.id}'),
                            )),
                      ),
                      _Section(
                        title: 'Holdings',
                        children: holdings.map((h) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.stacked_bar_chart_outlined),
                              title: Text('${h.title}'),
                              subtitle: Text('${h.subtitle}'),
                            )),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showAssetDetail(BuildContext context, String assetId) async {
    final repo = await ref.read(kwRepositoryProvider.future);
    final raw = await repo.getAssetById(assetId);
    if (raw == null) {
      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (_) => const AlertDialog(content: Text('Asset not found')),
      );
      return;
    }
    if (!context.mounted) return;
    
    
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final Iterable<Widget> children;

  @override
  Widget build(BuildContext context) {
    final items = children.toList();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        children: items,
      ),
    );
  }
}

class _PrettyJsonEncoder {
  const _PrettyJsonEncoder();
  String convert(Map<String, dynamic> m, {int indent = 2}) {
    final sb = StringBuffer();
    void writeObj(dynamic v, int level) {
      final pad = ' ' * (level * indent);
      if (v is Map) {
        sb.writeln('{');
        final it = v.entries.toList();
        for (var i = 0; i < it.length; i++) {
          final e = it[i];
          sb.write('$pad${' ' * indent}');
          sb.write('"${e.key}": ');
          writeObj(e.value, level + 1);
          if (i != it.length - 1) sb.writeln(',');
        }
        sb.writeln();
        sb.write('$pad}');
      } else if (v is List) {
        sb.writeln('[');
        for (var i = 0; i < v.length; i++) {
          sb.write('$pad${' ' * indent}');
          writeObj(v[i], level + 1);
          if (i != v.length - 1) sb.writeln(',');
        }
        sb.writeln();
        sb.write('$pad]');
      } else if (v is String) {
        sb.write('"${v.replaceAll('"', '\\"')}"');
      } else {
        sb.write('$v');
      }
    }

    writeObj(m, 0);
    return sb.toString();
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:collection/collection.dart';

import '../../core/di/kw_providers.dart';
import '../../data/datasources/kw_local_ds.dart';

class KWPersonDetailPage extends ConsumerWidget {
  const KWPersonDetailPage({super.key, required this.personId});
  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncLocal = ref.watch(kwLocalDsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Person Detail')),
      body: asyncLocal.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (local) => _Body(local: local, personId: personId),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.local, required this.personId});
  final KWLocalDS local;
  final String personId;

  @override
  Widget build(BuildContext context) {
    final pObj = local.persons.get(personId);
    if (pObj is! Map) {
      return const Center(child: Text('Person not found'));
    }
    final p = Map<String, dynamic>.from(pObj);
    final personName = (p['name'] ?? '').toString();
    final personOrg = (p['org'] ?? '').toString();
    final personTitle = (p['title'] ?? '').toString();

    // filings → assets
    final filingIds = <String>{};
    for (final key in local.filings.keys) {
      final fo = local.filings.get(key);
      if (fo is! Map) continue;
      final fm = Map<String, dynamic>.from(fo);
      if (fm['personId'] == personId) {
        filingIds.add((fm['id'] ?? '').toString());
      }
    }

    final assets = <Map<String, dynamic>>[];
    for (final key in local.assets.keys) {
      final ao = local.assets.get(key);
      if (ao is! Map) continue;
      final am = Map<String, dynamic>.from(ao);
      if (filingIds.contains(am['filingId'])) {
        assets.add(am);
      }
    }

    // composition by type
    final byType = <String, _Agg>{};
    int totalVal = 0;
    for (final a in assets) {
      final t = (a['type'] ?? 'other').toString();
      final v = (a['valuation'] as int?) ?? 0;
      final ag = byType.putIfAbsent(t, () => _Agg());
      ag.count += 1;
      ag.sum += v;
      totalVal += v;
    }

    final compRows = byType.entries
        .map((e) => (type: e.key, count: e.value.count, sum: e.value.sum))
        .sorted((a, b) => b.sum.compareTo(a.sum))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _Header(name: personName, org: personOrg, title: personTitle, filings: filingIds.length, assets: assets.length),
        const SizedBox(height: 16),
        _SectionTitle('Asset Composition'),
        Card(
          child: Column(
            children: [
              for (final r in compRows)
                ListTile(
                  dense: true,
                  title: Text(r.type),
                  subtitle: Text('assets: ${r.count}'),
                  trailing: Text(_fmtKRW(r.sum), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              const Divider(height: 1),
              ListTile(
                dense: true,
                title: const Text('Total'),
                trailing: Text(_fmtKRW(totalVal), style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionTitle('Recent Assets (up to 50)'),
        Card(
          child: Column(
            children: [
              for (final a in assets.take(50))
                ListTile(
                  dense: true,
                  title: Text((a['detail'] ?? a['type']).toString()),
                  subtitle: Text('type: ${a['type']} · owner: ${a['owner']}'),
                  trailing: Text(_fmtKRW((a['valuation'] as int?) ?? 0)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _fmtKRW(num v) {
    final s = v.toString();
    final buf = StringBuffer();
    var cnt = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      buf.write(s[i]);
      cnt++;
      if (cnt == 3 && i != 0) {
        buf.write(',');
        cnt = 0;
      }
    }
    return '₩${buf.toString().split('').reversed.join()}';
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.org, required this.title, required this.filings, required this.assets});
  final String name, org, title;
  final int filings, assets;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        subtitle: Text('$org · $title'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('filings $filings', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
            Text('assets $assets', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800)));
}

class _Agg {
  int count = 0;
  int sum = 0;
}

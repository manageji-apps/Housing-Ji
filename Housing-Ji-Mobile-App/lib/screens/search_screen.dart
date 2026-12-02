import 'package:flutter/material.dart';

import '../core/db.dart';
import '../core/store.dart';
import '../ui.dart';
import '../widgets.dart';
import 'forms.dart';

/// Search across everything this person may see: records.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  static const _types = [tOcc, tPrem, tDue, tReq];

  Future<Map<String, List<Rec>>> _load() async => {for (final t in _types) t: await Store.sorted(t)};

  @override
  Widget build(BuildContext context) {
    return SkyScaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          style: const TextStyle(color: Colors.black87),
          decoration: searchDecoration('Search members, flats and plots, bills ...'),
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
        ),
      ),
      body: Live<Map<String, List<Rec>>>(
        load: _load,
        builder: (c, d) {
          if (_q.length < 2) return const EmptyState(Icons.search, 'Type at least two letters.');
          final children = <Widget>[];
          for (final t in _types) {
            final spec = specs[t]!;
            final hits = [for (final r in d[t]!) if ('${spec.titleOf(r)} ${spec.subtitleOf(r)} ${r.data.values.join(' ')}'.toLowerCase().contains(_q)) r].take(8).toList();
            if (hits.isEmpty) continue;
            children.add(SectionTitle(spec.plural));
            for (final r in hits) {
              children.add(RecordRow(rec: r, spec: spec, onTap: () => openRecord(context, r)));
            }
          }
          return children.isEmpty ? const EmptyState(Icons.search_off, 'Nothing found.') : ListView(padding: const EdgeInsets.only(bottom: 40), children: children);
        },
      ),
    );
  }
}

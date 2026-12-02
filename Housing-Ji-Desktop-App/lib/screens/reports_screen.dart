import 'package:flutter/material.dart';

import '../core/export.dart';
import '../core/report_data.dart';
import '../core/util.dart';
import '../ui.dart';
import '../widgets.dart';

class ReportsScreen extends StatelessWidget {
  final String? focus;
  const ReportsScreen({super.key, this.focus});

  @override
  Widget build(BuildContext context) {
    final names = focus == null ? reportNames : [for (final n in reportNames) if (n.contains(focus!)) n];
    return SkyScaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: ListView(padding: const EdgeInsets.only(top: 12, bottom: 40), children: [
        const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 8), child: Text('Every figure is calculated from the records you can see. Choose a report, pick the period, then view or download it as Excel, PDF or CSV.')),
        for (final n in names)
          RowCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportViewScreen(name: n))),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: accentSky.withValues(alpha: 0.18), child: Icon(Icons.table_chart_outlined, color: accentSky)),
              title: Text(n, style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
      ]),
    );
  }
}

class ReportViewScreen extends StatefulWidget {
  final String name;
  const ReportViewScreen({super.key, required this.name});
  @override
  State<ReportViewScreen> createState() => _ReportViewScreenState();
}

class _ReportViewScreenState extends State<ReportViewScreen> {
  String _period = 'This month';
  DateTime? _from, _to;
  Future<ReportTable>? _future;

  DateRange get _range {
    final t = today();
    switch (_period) {
      case 'Last month':
        return DateRange(DateTime(t.year, t.month - 1, 1), DateTime(t.year, t.month, 0));
      case 'This year':
        return DateRange(DateTime(t.year, 1, 1), DateTime(t.year, 12, 31));
      case 'Financial year':
        final y = t.month >= 4 ? t.year : t.year - 1;
        return DateRange(DateTime(y, 4, 1), DateTime(y + 1, 3, 31));
      case 'All time':
        return DateRange(DateTime(2000), DateTime(2100));
      case 'Custom':
        return DateRange(_from ?? DateTime(t.year, t.month, 1), _to ?? t);
      default:
        return DateRange(DateTime(t.year, t.month, 1), DateTime(t.year, t.month + 1, 0));
    }
  }

  @override
  void initState() {
    super.initState();
    _future = buildReport(widget.name, _range);
  }

  void _reload() => setState(() => _future = buildReport(widget.name, _range));

  Future<void> _pick(bool from) async {
    final d = await showDatePicker(context: context, initialDate: (from ? _from : _to) ?? today(), firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null) return;
    _period = 'Custom';
    if (from) {
      _from = d;
    } else {
      _to = d;
    }
    _reload();
  }

  Future<void> _export(ReportTable t, String kind) async {
    try {
      if (kind == 'xlsx') await Exporter.excel(t);
      if (kind == 'csv') await Exporter.csv(t);
      if (kind == 'pdf') await Exporter.pdf(t);
    } catch (e) {
      if (mounted) toast(context, 'Could not create the file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyScaffold(
      appBar: AppBar(title: Text(widget.name, style: serif(20, color: Colors.white))),
      body: FutureBuilder<ReportTable>(
        future: _future,
        builder: (c, snap) {
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
            SizedBox(
              height: 46,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in ['This month', 'Last month', 'This year', 'Financial year', 'All time'])
                  Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(p), selected: _period == p, onSelected: (_) { _period = p; _reload(); })),
                ActionChip(avatar: const Icon(Icons.date_range, size: 18), label: Text(_period == 'Custom' ? _range.label : 'Custom'), onPressed: () => _pick(true)),
                const SizedBox(width: 8),
                if (_period == 'Custom') ActionChip(label: const Text('Set end date'), onPressed: () => _pick(false)),
              ]),
            ),
            if (!snap.hasData) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (snap.hasData) ...[
              const SizedBox(height: 8),
              Text(snap.data!.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                FilledButton.icon(onPressed: () => _export(snap.data!, 'xlsx'), icon: const Icon(Icons.grid_on), label: const Text('Excel')),
                OutlinedButton.icon(onPressed: () => _export(snap.data!, 'pdf'), icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('PDF')),
                OutlinedButton.icon(onPressed: () => _export(snap.data!, 'csv'), icon: const Icon(Icons.description_outlined), label: const Text('CSV')),
              ]),
              const SizedBox(height: 12),
              if (snap.data!.rows.isEmpty) const EmptyState(Icons.inbox_outlined, 'No records in this period.') else _Table(snap.data!),
              for (final n in snap.data!.notes) Padding(padding: const EdgeInsets.only(top: 8), child: Text(n, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5))),
            ],
          ]);
        },
      ),
    );
  }
}

class _Table extends StatelessWidget {
  final ReportTable t;
  const _Table(this.t);
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: cardColor(context), borderRadius: BorderRadius.circular(20), boxShadow: softShadow(context)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(brandBlue.withValues(alpha: 0.12)),
          columnSpacing: 22, dataRowMinHeight: 38, dataRowMaxHeight: 64, headingRowHeight: 42,
          columns: [for (final h in t.headers) DataColumn(label: Text(h, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)))],
          rows: [for (final r in t.rows) DataRow(cells: [for (final x in r) DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: Text(x, style: const TextStyle(fontSize: 12.5))))])],
        ),
      ),
    );
  }
}

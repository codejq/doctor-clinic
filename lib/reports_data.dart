import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A report section: a title and its (label, value) rows.
typedef Section = (String, List<(String, String)>);

/// The reports listed on the Reports page besides the summary and
/// commissions, which have their own screens.
const reportKinds = [
  'doctor_report',
  'patients_report',
  'appointments_report',
  'diagnosis_report',
  'insurance_report',
  'sales_report',
  'product_profit',
  'tax_report',
  'expense_report',
  'purchase_report',
  'receivables',
  'payables',
  'inventory_report',
];

/// Reports that show the current state rather than a period.
const snapshotReports = {'receivables', 'payables', 'inventory_report'};

/// Clinical reports shown first on the Reports page.
const clinicReports = ['doctor_report', 'patients_report', 'appointments_report', 'diagnosis_report', 'insurance_report'];

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;
String _m(Object? v) => app.money(_n(v));
String _pct(double part, double whole) => whole == 0 ? '' : ' (${(part / whole * 100).toStringAsFixed(1)}%)';

/// The financial summary: sales, profit, purchases and balances.
List<Section> summarySections(Report r) => [
      (tr('sales'), [
        (tr('invoices_count'), '${r.count}'),
        (tr('sales'), app.money(r.sales)),
        (tr('discount'), app.money(r.discount)),
        (tr('tax'), app.money(r.tax)),
        (tr('revenue'), app.money(r.sales - r.tax)),
        (tr('collected'), app.money(r.collected)),
      ]),
      (tr('profit'), [
        (tr('revenue'), app.money(r.sales - r.tax)),
        (tr('cogs'), '- ${app.money(r.cogs)}'),
        (tr('gross_profit'), app.money(r.gross)),
        (tr('expenses'), '- ${app.money(r.expenses)}'),
        (tr('net_profit'), app.money(r.net)),
      ]),
      (tr('purchases'), [(tr('purchases'), app.money(r.purchases))]),
      (tr('balance'), [
        (tr('receivable'), app.money(r.receivable)),
        (tr('payable'), app.money(r.payable)),
        (tr('stock_cost'), app.money(r.stockCost)),
        (tr('stock_value'), app.money(r.stockValue)),
      ]),
      if (r.top.isNotEmpty)
        (tr('top_products'), [for (final t in r.top) ('${t.$1} (${app.number(t.$2)})', app.money(t.$3))]),
      if (r.expenseByCategory.isNotEmpty)
        (tr('expenses_by_cat'), [for (final e in r.expenseByCategory) (e.$1, app.money(e.$2))]),
    ];

/// The report title with its date or period, for the PDF.
String reportTitle(String kind, DateTime from, DateTime to) => snapshotReports.contains(kind)
    ? '${tr(kind)} ${app.date(DateTime.now())}'
    : '${tr(kind)} ${app.date(from)} - ${app.date(to.subtract(const Duration(days: 1)))}';

/// The sections of report [kind] for [from]..[to] (to exclusive).
Future<List<Section>> reportSections(String kind, DateTime from, DateTime to) async {
  final d = await Db.db;
  final a = [from.toIso8601String(), to.toIso8601String()];
  switch (kind) {
    case 'financial_summary':
      return summarySections(await Db.report(from, to));

    case 'sales_report':
      final (series, monthly) = await Db.series(from, to);
      final totals = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x, SUM(discount) dis, SUM(paid) p '
              'FROM sales WHERE voided=0 AND date>=? AND date<?',
              a))
          .first;
      final byMethod = await d.rawQuery(
          "SELECT COALESCE(NULLIF(method,''),'cash') k, COUNT(*) c, SUM(total) t FROM sales "
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY t DESC',
          a);
      final byCustomer = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(s.total) t FROM sales s LEFT JOIN parties p ON p.id=s.party_id '
          'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY s.party_id ORDER BY t DESC LIMIT 50',
          a);
      final voided = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t FROM sales WHERE voided=1 AND date>=? AND date<?', a))
          .first;
      final count = (totals['c'] as int?) ?? 0;
      return [
        (tr('sales'), [
          (tr('invoices_count'), '$count'),
          (tr('total'), _m(totals['t'])),
          (tr('discount'), _m(totals['dis'])),
          (tr('tax'), _m(totals['x'])),
          (tr('collected'), _m(totals['p'])),
          (tr('due'), app.money(_n(totals['t']) - _n(totals['p']))),
          (tr('avg_invoice'), app.money(count == 0 ? 0 : _n(totals['t']) / count)),
        ]),
        (tr(monthly ? 'sales_by_month' : 'sales_by_day'), [
          for (final x in series)
            if (x.$2 != 0) (monthly ? '${x.$1.year}/${x.$1.month.toString().padLeft(2, '0')}' : app.date(x.$1), app.money(x.$2)),
        ]),
        (tr('by_method'), [for (final r in byMethod) ('${tr(r['k'] as String)} (${r['c']})', _m(r['t']))]),
        (tr('by_customer'), [
          for (final r in byCustomer) ('${(r['k'] as String?) ?? tr('walk_in')} (${r['c']})', _m(r['t'])),
        ]),
        (tr('voided'), [(tr('invoices_count'), '${voided['c'] ?? 0}'), (tr('total'), _m(voided['t']))]),
      ];

    case 'product_profit':
      final rows = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c '
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY i.name ORDER BY (t-c) DESC',
          a);
      var revenue = 0.0, cost = 0.0;
      for (final r in rows) {
        revenue += _n(r['t']);
        cost += _n(r['c']);
      }
      return [
        (tr('profit'), [
          (tr('revenue'), app.money(revenue)),
          (tr('cogs'), app.money(cost)),
          (tr('gross_profit'), app.money(revenue - cost) + _pct(revenue - cost, revenue)),
        ]),
        (tr('profit_by_product'), [
          for (final r in rows)
            ('${r['name']} (${app.number(_n(r['q']))})',
                app.money(_n(r['t']) - _n(r['c'])) + _pct(_n(r['t']) - _n(r['c']), _n(r['t']))),
        ]),
      ];

    case 'tax_report':
      final t = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x FROM sales WHERE voided=0 AND date>=? AND date<?', a))
          .first;
      final monthly = to.difference(from).inDays > 62;
      final len = monthly ? 7 : 10;
      final rows = await d.rawQuery(
          'SELECT substr(date,1,$len) k, SUM(total) t, SUM(tax) x FROM sales '
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY k',
          a);
      return [
        (tr('tax_report'), [
          (tr('invoices_count'), '${t['c'] ?? 0}'),
          (tr('taxable_amount'), app.money(_n(t['t']) - _n(t['x']))),
          (tr('tax'), _m(t['x'])),
          (tr('total_with_tax'), _m(t['t'])),
          if (app.taxNumber.isNotEmpty) (tr(app.country == 'SA' ? 'vat_number' : 'tax_number'), app.taxNumber),
        ]),
        (tr(monthly ? 'tax_by_month' : 'tax_by_day'), [
          for (final r in rows)
            ((r['k'] as String).replaceAll('-', '/'), '${_m(r['x'])}  /  ${app.money(_n(r['t']) - _n(r['x']))}'),
        ]),
      ];

    case 'expense_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(amount) t FROM expenses "
          'WHERE date>=? AND date<? GROUP BY c ORDER BY t DESC',
          a);
      final all = await d.rawQuery(
          'SELECT date, category, note, amount FROM expenses WHERE date>=? AND date<? ORDER BY date DESC', a);
      final total = byCat.fold(0.0, (s, r) => s + _n(r['t']));
      return [
        (tr('expenses_by_cat'), [
          for (final r in byCat) ('${r['c']} (${r['n']})', _m(r['t']) + _pct(_n(r['t']), total)),
          (tr('total'), app.money(total)),
        ]),
        (tr('expenses'), [
          for (final r in all)
            ([
              app.date(DateTime.parse(r['date'] as String)),
              if ((r['category'] as String? ?? '').isNotEmpty) r['category'],
              if ((r['note'] as String? ?? '').isNotEmpty) r['note'],
            ].join(' · '), _m(r['amount'])),
        ]),
      ];

    case 'purchase_report':
      final bySupplier = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(u.total) t, SUM(u.paid) p FROM purchases u '
          'LEFT JOIN parties p ON p.id=u.party_id WHERE u.date>=? AND u.date<? GROUP BY u.party_id ORDER BY t DESC',
          a);
      final top = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.cost) t FROM purchase_items i JOIN purchases u ON u.id=i.purchase_id '
          'WHERE u.date>=? AND u.date<? GROUP BY i.name ORDER BY t DESC LIMIT 50',
          a);
      final total = bySupplier.fold(0.0, (s, r) => s + _n(r['t']));
      final paid = bySupplier.fold(0.0, (s, r) => s + _n(r['p']));
      return [
        (tr('purchases'), [
          (tr('invoices_count'), '${bySupplier.fold(0, (s, r) => s + ((r['c'] as int?) ?? 0))}'),
          (tr('total'), app.money(total)),
          (tr('paid'), app.money(paid)),
          (tr('due'), app.money(total - paid)),
        ]),
        (tr('by_supplier'), [
          for (final r in bySupplier) ('${(r['k'] as String?) ?? '-'} (${r['c']})', _m(r['t'])),
        ]),
        (tr('items'), [for (final r in top) ('${r['name']} (${app.number(_n(r['q']))})', _m(r['t']))]),
      ];

    case 'doctor_report':
      // Per doctor: visits, patients, bills and what they brought in.
      final visits = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, COUNT(DISTINCT v.party_id) p FROM visits v '
          'LEFT JOIN staff st ON st.id=v.staff_id WHERE v.date>=? AND v.date<? GROUP BY v.staff_id ORDER BY c DESC',
          a);
      final money = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, SUM(s.total) t, SUM(s.total-s.tax) r, SUM(s.insurance) i '
          'FROM sales s LEFT JOIN staff st ON st.id=s.staff_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.staff_id ORDER BY t DESC',
          a);
      final com = await Db.commissions(from, to);
      return [
        (tr('visits'), [for (final r in visits) ('${r['n']}', '${r['c']}  ·  ${tr('patients')} ${r['p']}')]),
        (tr('revenue'), [
          for (final r in money)
            ('${r['n']} (${r['c']})', '${_m(r['r'])}${_n(r['i']) > 0 ? '  ·  ${tr('insurance_share')} ${_m(r['i'])}' : ''}'),
        ]),
        if (com.any((c) => c.commission > 0))
          (tr('commissions'), [for (final c in com) if (c.commission > 0) (c.name, app.money(c.commission))]),
      ];

    case 'patients_report':
      final newer = (await d.rawQuery(
              "SELECT COUNT(*) c FROM parties WHERE kind='C' AND id IN "
              '(SELECT party_id FROM visits GROUP BY party_id HAVING MIN(date)>=? AND MIN(date)<?)',
              a))
          .first;
      final seen = (await d.rawQuery(
              'SELECT COUNT(*) c, COUNT(DISTINCT party_id) p FROM visits WHERE date>=? AND date<?', a))
          .first;
      final all = (await d.rawQuery("SELECT COUNT(*) c FROM parties WHERE kind='C'")).first;
      final byGender = await d.rawQuery(
          "SELECT COALESCE(p.gender,'-') g, COUNT(DISTINCT v.party_id) c FROM visits v JOIN parties p ON p.id=v.party_id "
          'WHERE v.date>=? AND v.date<? GROUP BY g',
          a);
      final top = await d.rawQuery(
          'SELECT p.name n, p.file_no f, COUNT(*) c FROM visits v JOIN parties p ON p.id=v.party_id '
          'WHERE v.date>=? AND v.date<? GROUP BY v.party_id ORDER BY c DESC LIMIT 10',
          a);
      String g(Object? v) => v == 'M' ? tr('male') : (v == 'F' ? tr('female') : tr('unknown'));
      return [
        (tr('patients'), [
          (tr('visits'), '${seen['c'] ?? 0}'),
          (tr('patients_seen'), '${seen['p'] ?? 0}'),
          (tr('new_patients'), '${newer['c'] ?? 0}'),
          (tr('all_patients'), '${all['c'] ?? 0}'),
        ]),
        (tr('gender'), [for (final r in byGender) (g(r['g']), '${r['c']}')]),
        (tr('most_visits'), [for (final r in top) ('${r['n']}${r['f'] == null ? '' : ' #${r['f']}'}', '${r['c']}')]),
      ];

    case 'appointments_report':
      final byStatus = await d.rawQuery(
          'SELECT status s, COUNT(*) c FROM appointments WHERE start>=? AND start<? GROUP BY status ORDER BY c DESC', a);
      final byType = await d.rawQuery(
          'SELECT visit_type t, COUNT(*) c FROM appointments WHERE start>=? AND start<? GROUP BY visit_type ORDER BY c DESC',
          a);
      final byDoc = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, SUM(CASE WHEN a.status=\'no_show\' THEN 1 ELSE 0 END) x '
          'FROM appointments a LEFT JOIN staff st ON st.id=a.staff_id WHERE a.start>=? AND a.start<? '
          'GROUP BY a.staff_id ORDER BY c DESC',
          a);
      final total = byStatus.fold(0, (s, r) => s + (r['c'] as int));
      final noShow = byStatus.where((r) => r['s'] == 'no_show').fold(0, (s, r) => s + (r['c'] as int));
      return [
        (tr('appointments'), [
          (tr('total'), '$total'),
          (tr('st_no_show'), '$noShow${_pct(noShow.toDouble(), total.toDouble())}'),
          for (final r in byStatus) (tr('st_${r['s']}'), '${r['c']}'),
        ]),
        (tr('visit_type'), [for (final r in byType) (tr('type_${r['t']}'), '${r['c']}')]),
        (tr('doctor'), [for (final r in byDoc) ('${r['n']}', '${r['c']}  ·  ${tr('st_no_show')} ${r['x']}')]),
      ];

    case 'diagnosis_report':
      final rows = await d.rawQuery(
          "SELECT TRIM(diagnosis) dx, COALESCE(MAX(icd),'') icd, COUNT(*) c FROM visits "
          "WHERE date>=? AND date<? AND TRIM(COALESCE(diagnosis,''))<>'' GROUP BY LOWER(TRIM(diagnosis)) "
          'ORDER BY c DESC LIMIT 40',
          a);
      final drugs = await d.rawQuery(
          'SELECT i.drug n, COUNT(*) c FROM rx_items i JOIN prescriptions r ON r.id=i.rx_id '
          'WHERE r.date>=? AND r.date<? GROUP BY LOWER(i.drug) ORDER BY c DESC LIMIT 20',
          a);
      final tests = await d.rawQuery(
          'SELECT name n, COUNT(*) c FROM lab_orders WHERE date>=? AND date<? GROUP BY LOWER(name) ORDER BY c DESC LIMIT 20',
          a);
      return [
        (tr('diagnosis'), [
          for (final r in rows) ('${r['dx']}${(r['icd'] as String).isEmpty ? '' : '  (${r['icd']})'}', '${r['c']}'),
        ]),
        (tr('top_medicines'), [for (final r in drugs) ('${r['n']}', '${r['c']}')]),
        (tr('top_tests'), [for (final r in tests) ('${r['n']}', '${r['c']}')]),
      ];

    case 'insurance_report':
      // Each insurance company's share of the period's bills: what to claim.
      final rows = await d.rawQuery(
          'SELECT i.id, i.name n, i.balance b, COUNT(s.id) c, SUM(s.total) t, SUM(s.insurance) x FROM sales s '
          'JOIN parties i ON i.id=s.insurer_id WHERE s.voided=0 AND s.insurance>0 AND s.date>=? AND s.date<? '
          'GROUP BY s.insurer_id ORDER BY x DESC',
          a);
      final out = <Section>[
        (tr('insurance_report'), [
          (tr('claims'), '${rows.fold(0, (s, r) => s + (r['c'] as int))}'),
          (tr('insurance_share'), app.money(rows.fold(0.0, (s, r) => s + _n(r['x'])))),
        ]),
      ];
      for (final r in rows) {
        final bills = await d.rawQuery(
            'SELECT s.id, s.date, s.total, s.insurance, p.name, p.member_id FROM sales s LEFT JOIN parties p ON p.id=s.party_id '
            'WHERE s.voided=0 AND s.insurer_id=? AND s.insurance>0 AND s.date>=? AND s.date<? ORDER BY s.date',
            [r['id'], ...a]);
        out.add(('${r['n']}', [
          (tr('claims'), '${r['c']}'),
          (tr('total'), _m(r['t'])),
          (tr('insurance_share'), _m(r['x'])),
          (tr('balance'), _m(r['b'])),
          for (final b in bills)
            ('#${b['id']}  ${app.date(DateTime.parse(b['date'] as String))}  ${b['name'] ?? ''}'
                '${(b['member_id'] as String? ?? '').isEmpty ? '' : ' (${b['member_id']})'}',
                _m(b['insurance'])),
        ]));
      }
      return out;

    case 'receivables':
    case 'payables':
      final rows = await d.rawQuery(
          'SELECT name, phone, balance FROM parties WHERE kind=? AND balance>0.004 ORDER BY balance DESC',
          [kind == 'receivables' ? 'C' : 'S']);
      final total = rows.fold(0.0, (s, r) => s + _n(r['balance']));
      final insurers = kind == 'receivables'
          ? await d.rawQuery("SELECT name, balance FROM parties WHERE kind='I' AND balance>0.004 ORDER BY balance DESC")
          : const <Map<String, Object?>>[];
      return [
        (tr(kind), [
          (tr(kind == 'receivables' ? 'customers' : 'suppliers'), '${rows.length}'),
          if (insurers.isNotEmpty) (tr('insurers'), app.money(insurers.fold(0.0, (s, r) => s + _n(r['balance'])))),
          (tr('total'), app.money(total)),
        ]),
        (tr('balance'), [
          for (final r in rows)
            ([r['name'], if ((r['phone'] as String? ?? '').isNotEmpty) r['phone']].join(' · '), _m(r['balance'])),
        ]),
        if (insurers.isNotEmpty) (tr('insurers'), [for (final r in insurers) (r['name'] as String, _m(r['balance']))]),
      ];

    case 'inventory_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(stock*cost) k, SUM(stock*price) v "
          'FROM products WHERE active=1 AND track_stock=1 AND stock>0 GROUP BY c ORDER BY k DESC');
      final low = await Db.products(lowOnly: true);
      final out = await d.rawQuery(
          'SELECT COUNT(*) c FROM products WHERE active=1 AND track_stock=1 AND stock<=0');
      final cost = byCat.fold(0.0, (s, r) => s + _n(r['k']));
      final value = byCat.fold(0.0, (s, r) => s + _n(r['v']));
      return [
        (tr('inventory'), [
          (tr('stock_cost'), app.money(cost)),
          (tr('stock_value'), app.money(value)),
          (tr('expected_profit'), app.money(value - cost)),
          (tr('out_of_stock'), '${out.first['c'] ?? 0}'),
        ]),
        (tr('stock_by_cat'), [
          for (final r in byCat) ('${r['c']} (${r['n']})', '${_m(r['k'])}  /  ${_m(r['v'])}'),
        ]),
        (tr('low_stock'), [
          for (final p in low) (p.name, '${app.number(p.stock)}${p.unit == null || p.unit!.isEmpty ? '' : ' ${p.unit}'}'),
        ]),
      ];
  }
  return const [];
}

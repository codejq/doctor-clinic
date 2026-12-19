import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

double r2(num v) => (v * 100).roundToDouble() / 100;

/// All data lives in one local SQLite file. Nothing leaves the device.
class Db {
  Db._();
  static Database? _db;
  static const _name = 'quantum_clinic.db';

  /// Set at start-up on Windows (lib/windows_data.dart) and in tests; null uses sqflite's folder.
  static String? overridePath;

  static Future<String> path() async => overridePath ?? p.join(await getDatabasesPath(), _name);

  static Future<Database> get db async => _db ??= await _open();

  static Future<Database> _open() async {
    return openDatabase(await path(), version: 1, onCreate: (d, v) async {
      final b = d.batch();
      for (final sql in schema) {
        b.execute(sql);
      }
      await b.commit(noResult: true);
    });
  }

  /// The whole database, version 1.
  static const schema = [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)',
    // Medical services and supplies; services do not track stock.
    '''CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, barcode TEXT, category TEXT,
        price REAL NOT NULL DEFAULT 0, cost REAL NOT NULL DEFAULT 0, stock REAL NOT NULL DEFAULT 0,
        unit TEXT, low_stock REAL NOT NULL DEFAULT 0, track_stock INTEGER NOT NULL DEFAULT 1,
        active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_products_barcode ON products(barcode)',
    // Patients (C), suppliers (S) and insurance companies (I).
    '''CREATE TABLE parties(
        id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, name TEXT NOT NULL,
        phone TEXT, email TEXT, address TEXT, note TEXT, balance REAL NOT NULL DEFAULT 0,
        file_no TEXT, national_id TEXT, gender TEXT, dob TEXT, nationality TEXT, blood TEXT,
        allergies TEXT, chronic TEXT, emergency TEXT, insurer_id INTEGER, policy_no TEXT,
        member_id TEXT, insurance_expiry TEXT, coverage REAL NOT NULL DEFAULT 0,
        copay_cap REAL NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_parties_kind ON parties(kind, name)',
    '''CREATE TABLE sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        subtotal REAL NOT NULL, discount REAL NOT NULL DEFAULT 0, tax REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL, paid REAL NOT NULL, method TEXT, note TEXT,
        voided INTEGER NOT NULL DEFAULT 0, service REAL NOT NULL DEFAULT 0,
        staff_id INTEGER, visit_id INTEGER, insurer_id INTEGER, insurance REAL NOT NULL DEFAULT 0,
        zero_rated INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_sales_date ON sales(date)',
    '''CREATE TABLE sale_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, price REAL NOT NULL, cost REAL NOT NULL,
        staff_id INTEGER, commission_pct REAL NOT NULL DEFAULT 0)''',
    // Signed ZATCA documents: the invoice (388) of a sale, and the credit
    // note (381) issued when a signed sale is voided.
    '''CREATE TABLE zatca_docs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, type TEXT NOT NULL,
        uuid TEXT NOT NULL, icv INTEGER NOT NULL, hash TEXT NOT NULL, qr TEXT NOT NULL,
        xml TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', message TEXT, created TEXT NOT NULL)''',
    '''CREATE TABLE staff(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT,
        commission REAL NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'doctor', specialty TEXT, license TEXT, fee REAL NOT NULL DEFAULT 0,
        days TEXT, hours_from TEXT, hours_to TEXT)''',
    '''CREATE TABLE appointments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, start TEXT NOT NULL, minutes INTEGER NOT NULL DEFAULT 30,
        party_id INTEGER, name TEXT NOT NULL, phone TEXT, email TEXT, service TEXT, staff_id INTEGER,
        status TEXT NOT NULL DEFAULT 'booked', note TEXT, reminded INTEGER NOT NULL DEFAULT 0,
        visit_type TEXT NOT NULL DEFAULT 'new', queue_no INTEGER, arrived TEXT)''',
    'CREATE INDEX idx_appointments_start ON appointments(start)',
    '''CREATE TABLE visits(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        staff_id INTEGER, appointment_id INTEGER, sale_id INTEGER,
        complaint TEXT, history TEXT, exam TEXT, diagnosis TEXT, icd TEXT, plan TEXT, follow_up TEXT,
        temp REAL, sys REAL, dia REAL, pulse REAL, resp REAL, spo2 REAL, weight REAL, height REAL, glucose REAL)''',
    'CREATE INDEX idx_visits_party ON visits(party_id, date)',
    'CREATE INDEX idx_visits_date ON visits(date)',
    '''CREATE TABLE prescriptions(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        staff_id INTEGER, visit_id INTEGER, diagnosis TEXT, note TEXT)''',
    'CREATE INDEX idx_rx_party ON prescriptions(party_id, date)',
    '''CREATE TABLE rx_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, rx_id INTEGER NOT NULL, drug TEXT NOT NULL,
        dose TEXT, frequency TEXT, duration TEXT, route TEXT, instructions TEXT)''',
    '''CREATE TABLE drugs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, form TEXT, dose TEXT,
        frequency TEXT, duration TEXT, route TEXT, instructions TEXT, active INTEGER NOT NULL DEFAULT 1)''',
    '''CREATE TABLE lab_orders(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        staff_id INTEGER, visit_id INTEGER, kind TEXT NOT NULL DEFAULT 'lab', name TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'ordered', result TEXT, result_date TEXT)''',
    'CREATE INDEX idx_lab_party ON lab_orders(party_id, date)',
    '''CREATE TABLE purchases(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        total REAL NOT NULL, paid REAL NOT NULL, note TEXT)''',
    '''CREATE TABLE purchase_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, purchase_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, cost REAL NOT NULL)''',
    '''CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, category TEXT,
        amount REAL NOT NULL, note TEXT)''',
    '''CREATE TABLE payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        amount REAL NOT NULL, note TEXT)''',
  ];

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Replaces the database with [file] (a backup). Returns false if it is not one.
  static Future<bool> restore(File file) async {
    try {
      final test = await openReadOnlyDatabase(file.path);
      final t = await test.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name IN ('sales','visits')");
      await test.close();
      if (t.length < 2) return false;
    } catch (_) {
      return false;
    }
    await close();
    await file.copy(await path());
    return true;
  }

  // ---------- settings ----------
  static Future<Map<String, String>> settings() async {
    final rows = await (await db).query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] ?? '') as String};
  }

  static Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- categories ----------
  static Future<List<String>> categories() async {
    final rows = await (await db).query('categories', orderBy: 'name');
    return rows.map((r) => r['name'] as String).toList();
  }

  static Future<void> addCategory(String name) async {
    await (await db).insert('categories', {'name': name}, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  static Future<void> deleteCategory(String name) async {
    await (await db).delete('categories', where: 'name=?', whereArgs: [name]);
  }

  // ---------- products ----------
  static Future<List<Product>> products({String q = '', String? category, bool lowOnly = false}) async {
    final where = <String>['active=1'];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(name LIKE ? OR barcode = ?)');
      args.addAll(['%$q%', q]);
    }
    if (category != null) {
      where.add('category=?');
      args.add(category);
    }
    if (lowOnly) where.add('track_stock=1 AND stock<=low_stock');
    final rows = await (await db).query('products', where: where.join(' AND '), whereArgs: args, orderBy: 'name');
    return rows.map(Product.fromMap).toList();
  }

  static Future<Product?> productByBarcode(String code) async {
    final rows = await (await db).query('products', where: 'barcode=? AND active=1', whereArgs: [code], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Ticks when products change outside the products screen (a web import).
  static final productsChanged = ValueNotifier<int>(0);

  static Future<void> saveProduct(Product pr) async {
    final d = await db;
    if (pr.id == null) {
      pr.id = await d.insert('products', pr.toMap());
    } else {
      await d.update('products', pr.toMap(), where: 'id=?', whereArgs: [pr.id]);
    }
    if ((pr.category ?? '').isNotEmpty) await addCategory(pr.category!);
  }

  /// Products are hidden, not deleted, so old invoices keep their lines.
  static Future<void> deleteProduct(int id) async {
    await (await db).update('products', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> adjustStock(int id, double delta) async {
    await (await db).rawUpdate('UPDATE products SET stock=stock+? WHERE id=?', [delta, id]);
  }

  // ---------- parties (customers & suppliers) ----------
  static const _partySelect = 'SELECT p.*, i.name AS insurer_name FROM parties p LEFT JOIN parties i ON i.id=p.insurer_id ';

  /// Patients are found by name, phone, file number or ID number.
  static Future<List<Party>> parties(String kind, {String q = '', int limit = 500}) async {
    final rows = await (await db).rawQuery(
        '${_partySelect}WHERE p.kind=?'
        '${q.isEmpty ? '' : ' AND (p.name LIKE ? OR p.phone LIKE ? OR p.file_no=? OR p.national_id LIKE ?)'}'
        ' ORDER BY p.name LIMIT $limit',
        q.isEmpty ? [kind] : [kind, '%$q%', '%$q%', q, '$q%']);
    return rows.map(Party.fromMap).toList();
  }

  static Future<Party?> party(int id) async {
    final rows = await (await db).rawQuery('${_partySelect}WHERE p.id=?', [id]);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// The next patient file number: one more than the largest so far.
  static Future<String> nextFileNo() async {
    final r = (await (await db).rawQuery(
            "SELECT MAX(CAST(file_no AS INTEGER)) m FROM parties WHERE kind='C' AND file_no GLOB '[0-9]*'"))
        .first;
    return '${((r['m'] as num?)?.toInt() ?? 0) + 1}';
  }

  /// Another patient with the same national ID / iqama, if any.
  static Future<Party?> patientById(String nationalId, {int? except}) async {
    final rows = await (await db).query('parties',
        where: "kind='C' AND national_id=? AND id<>?", whereArgs: [nationalId, except ?? -1], limit: 1);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  static Future<int> saveParty(Party pa) async {
    final d = await db;
    if (pa.isPatient && (pa.fileNo ?? '').trim().isEmpty) pa.fileNo = await nextFileNo();
    final m = pa.toMap()..remove('balance');
    if (pa.id == null) return pa.id = await d.insert('parties', m);
    await d.update('parties', m, where: 'id=?', whereArgs: [pa.id]);
    return pa.id!;
  }

  static Future<bool> deleteParty(int id) async {
    final d = await db;
    final p = await party(id);
    if (p == null) return true;
    if (p.balance.abs() > 0.004) return false;
    // Patients with a medical record or invoices are kept.
    for (final t in ['visits', 'prescriptions', 'sales']) {
      final n = await d.rawQuery('SELECT 1 FROM $t WHERE party_id=? LIMIT 1', [id]);
      if (n.isNotEmpty) return false;
    }
    if (p.kind == 'I') {
      final n = await d.rawQuery('SELECT 1 FROM sales WHERE insurer_id=? LIMIT 1', [id]);
      if (n.isNotEmpty) return false;
      await d.rawUpdate('UPDATE parties SET insurer_id=NULL WHERE insurer_id=?', [id]);
    }
    await d.delete('parties', where: 'id=?', whereArgs: [id]);
    return true;
  }

  /// Positive balance = the party owes us (customer) / we owe them (supplier).
  static Future<void> addPayment(int partyId, double amount, String note) async {
    final d = await db;
    await d.transaction((t) async {
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': partyId,
        'amount': amount,
        'note': note,
      });
      await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [amount, partyId]);
    });
  }

  static Future<List<Map<String, Object?>>> partyLedger(Party pa) async {
    final d = await db;
    final docs = switch (pa.kind) {
      // A patient's part of each bill; an insurance company's share of it.
      'C' => await d.rawQuery(
          "SELECT 'sale' AS type, id, date, total-insurance AS amount, paid FROM sales WHERE party_id=? AND voided=0",
          [pa.id]),
      'I' => await d.rawQuery(
          "SELECT 'sale' AS type, id, date, insurance AS amount, 0 AS paid FROM sales "
          'WHERE insurer_id=? AND voided=0 AND insurance>0',
          [pa.id]),
      _ => await d.rawQuery(
          "SELECT 'purchase' AS type, id, date, total AS amount, paid FROM purchases WHERE party_id=?", [pa.id]),
    };
    final pays = await d.rawQuery(
        "SELECT 'payment' AS type, id, date, amount, note FROM payments WHERE party_id=?", [pa.id]);
    final all = [...docs, ...pays];
    all.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return all;
  }

  // ---------- sales ----------
  static Future<int> saveSale(Sale s) async {
    final d = await db;
    return d.transaction((t) async {
      final id = await t.insert('sales', s.toMap()..remove('id'));
      for (final it in s.items) {
        await t.insert('sale_items', {...it.toMap(), 'sale_id': id});
        if (it.productId != null) {
          await t.rawUpdate(
              'UPDATE products SET stock=stock-? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      final due = r2(s.due);
      if (s.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [due, s.partyId]);
      }
      if (s.insurerId != null && s.insurance > 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [r2(s.insurance), s.insurerId]);
      }
      if (s.visitId != null) await t.update('visits', {'sale_id': id}, where: 'id=?', whereArgs: [s.visitId]);
      return id;
    });
  }

  /// Voids an invoice: returns its items to stock and reverses any debt.
  static Future<void> voidSale(int id) async {
    final d = await db;
    final s = await sale(id);
    if (s == null || s.voided) return;
    await d.transaction((t) async {
      await t.update('sales', {'voided': 1}, where: 'id=?', whereArgs: [id]);
      for (final it in s.items) {
        if (it.productId != null) {
          await t.rawUpdate(
              'UPDATE products SET stock=stock+? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      final due = r2(s.due);
      if (s.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [due, s.partyId]);
      }
      if (s.insurerId != null && s.insurance > 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [r2(s.insurance), s.insurerId]);
      }
      if (s.visitId != null) {
        await t.update('visits', {'sale_id': null}, where: 'id=? AND sale_id=?', whereArgs: [s.visitId, id]);
      }
    });
  }

  static Future<Sale?> sale(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_saleSelect}WHERE s.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.rawQuery(
        'SELECT i.*, st.name AS staff_name FROM sale_items i LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE i.sale_id=? ORDER BY i.id',
        [id]);
    return Sale.fromMap(rows.first, items.map(SaleItem.fromMap).toList());
  }

  static const _saleSelect = 'SELECT s.*, p.name AS party_name, st.name AS staff_name, i.name AS insurer_name '
      'FROM sales s LEFT JOIN parties p ON p.id=s.party_id LEFT JOIN staff st ON st.id=s.staff_id '
      'LEFT JOIN parties i ON i.id=s.insurer_id ';

  static Future<List<Sale>> sales(DateTime from, DateTime to, {int? partyId, int? insurerId}) async {
    final rows = await (await db).rawQuery(
        '${_saleSelect}WHERE s.date>=? AND s.date<?'
        '${partyId == null ? '' : ' AND s.party_id=$partyId'}${insurerId == null ? '' : ' AND s.insurer_id=$insurerId'}'
        ' ORDER BY s.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Sale.fromMap(r, const [])).toList();
  }

  /// A patient's invoices, newest first.
  static Future<List<Sale>> patientSales(int partyId) =>
      sales(DateTime(2000), DateTime.now().add(const Duration(days: 1)), partyId: partyId);

  /// SQL for a sale line's net value (sale_items i JOIN sales s): after the
  /// invoice discount, with its share of the service charge, without tax.
  static const netLine = 'i.qty*i.price'
      ' * (CASE WHEN s.subtotal>0 THEN (s.subtotal-s.discount)/s.subtotal ELSE 1 END)'
      ' * (CASE WHEN (s.subtotal-s.discount+s.service)>0'
      ' THEN (s.total-s.tax)/(s.subtotal-s.discount+s.service) ELSE 1 END)';

  // ---------- staff ----------
  static Future<List<Staff>> staff({bool all = false, bool doctors = false}) async {
    final where = [if (!all) 'active=1', if (doctors) "role='doctor'"];
    final rows = await (await db).query('staff', where: where.isEmpty ? null : where.join(' AND '), orderBy: 'name');
    return rows.map(Staff.fromMap).toList();
  }

  static Future<List<Staff>> doctors() => staff(doctors: true);

  static Future<Staff?> staffMember(int? id) async {
    if (id == null) return null;
    final rows = await (await db).query('staff', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Staff.fromMap(rows.first);
  }

  static Future<int> saveStaff(Staff st) async {
    final d = await db;
    if (st.id == null) return st.id = await d.insert('staff', st.toMap());
    await d.update('staff', st.toMap(), where: 'id=?', whereArgs: [st.id]);
    return st.id!;
  }

  /// Staff are hidden, not deleted, so past sales keep their names.
  static Future<void> deleteStaff(int id) async {
    await (await db).update('staff', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Each staff member's sale lines in [from]..[to]: the line after the
  /// invoice discount and without tax, and the commission at the rate saved
  /// with the sale.
  static Future<List<StaffCommission>> commissions(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        'SELECT i.staff_id id, COALESCE(st.name, \'#\' || i.staff_id) name, SUM(i.qty) q, SUM($netLine) n, '
        'SUM($netLine * i.commission_pct / 100) c '
        'FROM sale_items i JOIN sales s ON s.id=i.sale_id LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE s.voided=0 AND i.staff_id IS NOT NULL AND s.date>=? AND s.date<? '
        'GROUP BY i.staff_id ORDER BY c DESC, n DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    return [
      for (final r in rows) StaffCommission(r['id'] as int, r['name'] as String, n(r['q']), r2(n(r['n'])), r2(n(r['c']))),
    ];
  }

  // ---------- appointments ----------
  static const _apptSelect =
      'SELECT a.*, st.name AS staff_name FROM appointments a LEFT JOIN staff st ON st.id=a.staff_id ';

  static Future<List<Appointment>> appointments(DateTime from, DateTime to, {int? staffId, int? partyId}) async {
    final rows = await (await db).rawQuery(
        '${_apptSelect}WHERE a.start>=? AND a.start<?'
        '${staffId == null ? '' : ' AND a.staff_id=$staffId'}${partyId == null ? '' : ' AND a.party_id=$partyId'}'
        ' ORDER BY a.start',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A patient's appointments, newest first.
  static Future<List<Appointment>> patientAppointments(int partyId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.party_id=? ORDER BY a.start DESC', [partyId]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// Today's queue: patients who arrived (waiting or with the doctor), in order.
  static Future<List<Appointment>> queue(DateTime day, {int? staffId}) async {
    final from = DateTime(day.year, day.month, day.day);
    final rows = await (await db).rawQuery(
        "${_apptSelect}WHERE a.start>=? AND a.start<? AND a.status IN ('waiting','in_room')"
        '${staffId == null ? '' : ' AND a.staff_id=$staffId'} ORDER BY a.queue_no, a.arrived',
        [from.toIso8601String(), from.add(const Duration(days: 1)).toIso8601String()]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// Marks [a] as arrived and gives it the day's next queue number.
  static Future<int> checkIn(Appointment a) async {
    final d = await db;
    final from = DateTime(a.start.year, a.start.month, a.start.day);
    final r = (await d.rawQuery('SELECT MAX(queue_no) m FROM appointments WHERE start>=? AND start<?',
            [from.toIso8601String(), from.add(const Duration(days: 1)).toIso8601String()]))
        .first;
    final n = ((r['m'] as num?)?.toInt() ?? 0) + 1;
    a
      ..status = 'waiting'
      ..queueNo = a.queueNo ?? n
      ..arrived = a.arrived ?? DateTime.now();
    await saveAppointment(a);
    return a.queueNo!;
  }

  static Future<Appointment?> appointment(int id) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.id=?', [id]);
    return rows.isEmpty ? null : Appointment.fromMap(rows.first);
  }

  static Future<int> saveAppointment(Appointment a) async {
    final d = await db;
    if (a.id == null) return a.id = await d.insert('appointments', a.toMap());
    await d.update('appointments', a.toMap(), where: 'id=?', whereArgs: [a.id]);
    return a.id!;
  }

  static Future<void> setAppointment(int id, Map<String, Object?> values) async {
    await (await db).update('appointments', values, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deleteAppointment(int id) async {
    await (await db).delete('appointments', where: 'id=?', whereArgs: [id]);
  }

  /// Another live booking of the same staff member overlapping [a].
  static Future<Appointment?> clash(Appointment a) async {
    if (a.staffId == null) return null;
    // Bookings never last more than a day, so look one day back.
    final rows = await (await db).rawQuery(
        "${_apptSelect}WHERE a.staff_id=? AND a.status IN ('booked','waiting','in_room','done') AND a.id<>? AND a.start<? AND a.start>=?",
        [a.staffId, a.id ?? -1, a.end.toIso8601String(), a.start.subtract(const Duration(days: 1)).toIso8601String()]);
    for (final r in rows) {
      final o = Appointment.fromMap(r);
      if (o.end.isAfter(a.start)) return o;
    }
    return null;
  }

  /// Ticks when appointments change on the web page.
  static final appointmentsChanged = ValueNotifier<int>(0);

  // ---------- ZATCA documents ----------
  static Future<int> addZatcaDoc(Map<String, Object?> row) async => (await db).insert('zatca_docs', row);

  static Future<Map<String, Object?>?> zatcaDoc(int saleId, String type) async {
    final rows = await (await db).query('zatca_docs',
        where: 'sale_id=? AND type=?', whereArgs: [saleId, type], orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Documents not yet accepted by ZATCA, oldest first.
  static Future<List<Map<String, Object?>>> zatcaPending() async =>
      (await db).query('zatca_docs', where: "status<>'reported'", orderBy: 'id');

  static Future<void> setZatcaStatus(int id, String status, String message) async {
    await (await db).update('zatca_docs', {'status': status, 'message': message}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- visits ----------
  static const _visitSelect = 'SELECT v.*, p.name AS party_name, st.name AS staff_name FROM visits v '
      'LEFT JOIN parties p ON p.id=v.party_id LEFT JOIN staff st ON st.id=v.staff_id ';

  static Future<List<Visit>> visits({int? partyId, DateTime? from, DateTime? to, int? staffId}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (partyId != null) {
      where.add('v.party_id=?');
      args.add(partyId);
    }
    if (staffId != null) {
      where.add('v.staff_id=?');
      args.add(staffId);
    }
    if (from != null && to != null) {
      where.add('v.date>=? AND v.date<?');
      args.addAll([from.toIso8601String(), to.toIso8601String()]);
    }
    final rows = await (await db).rawQuery(
        '$_visitSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY v.date DESC', args);
    return rows.map(Visit.fromMap).toList();
  }

  static Future<Visit?> visit(int id) async {
    final rows = await (await db).rawQuery('${_visitSelect}WHERE v.id=?', [id]);
    return rows.isEmpty ? null : Visit.fromMap(rows.first);
  }

  /// The last weight and height taken, for a new visit.
  static Future<Visit?> lastVisit(int partyId) async {
    final rows = await (await db).rawQuery('${_visitSelect}WHERE v.party_id=? ORDER BY v.date DESC LIMIT 1', [partyId]);
    return rows.isEmpty ? null : Visit.fromMap(rows.first);
  }

  /// Saves the visit and closes its appointment.
  static Future<int> saveVisit(Visit v) async {
    final d = await db;
    if (v.id == null) {
      v.id = await d.insert('visits', v.toMap());
    } else {
      await d.update('visits', v.toMap(), where: 'id=?', whereArgs: [v.id]);
    }
    if (v.appointmentId != null) {
      await d.update('appointments', {'status': 'done'},
          where: "id=? AND status IN ('booked','waiting','in_room')", whereArgs: [v.appointmentId]);
    }
    return v.id!;
  }

  static Future<void> deleteVisit(int id) async {
    final d = await db;
    await d.transaction((t) async {
      final rx = await t.query('prescriptions', columns: ['id'], where: 'visit_id=?', whereArgs: [id]);
      for (final r in rx) {
        await t.delete('rx_items', where: 'rx_id=?', whereArgs: [r['id']]);
      }
      await t.delete('prescriptions', where: 'visit_id=?', whereArgs: [id]);
      await t.delete('lab_orders', where: "visit_id=? AND status='ordered'", whereArgs: [id]);
      await t.rawUpdate('UPDATE lab_orders SET visit_id=NULL WHERE visit_id=?', [id]);
      await t.delete('visits', where: 'id=?', whereArgs: [id]);
    });
  }

  // ---------- prescriptions ----------
  static const _rxSelect = 'SELECT r.*, p.name AS party_name, st.name AS staff_name FROM prescriptions r '
      'LEFT JOIN parties p ON p.id=r.party_id LEFT JOIN staff st ON st.id=r.staff_id ';

  static Future<List<RxItem>> _rxItems(int rxId) async {
    final rows = await (await db).query('rx_items', where: 'rx_id=?', whereArgs: [rxId], orderBy: 'id');
    return rows.map(RxItem.fromMap).toList();
  }

  static Future<Prescription?> prescription(int id) async {
    final rows = await (await db).rawQuery('${_rxSelect}WHERE r.id=?', [id]);
    return rows.isEmpty ? null : Prescription.fromMap(rows.first, await _rxItems(id));
  }

  static Future<Prescription?> visitPrescription(int visitId) async {
    final rows = await (await db).rawQuery('${_rxSelect}WHERE r.visit_id=? ORDER BY r.id LIMIT 1', [visitId]);
    return rows.isEmpty ? null : Prescription.fromMap(rows.first, await _rxItems(rows.first['id'] as int));
  }

  /// Prescriptions with their medicines, newest first; [q] matches the
  /// patient's name or file number, or a medicine.
  static Future<List<Prescription>> prescriptions(
      {int? partyId, DateTime? from, DateTime? to, String q = '', int limit = 300}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (partyId != null) {
      where.add('r.party_id=?');
      args.add(partyId);
    }
    if (from != null && to != null) {
      where.add('r.date>=? AND r.date<?');
      args.addAll([from.toIso8601String(), to.toIso8601String()]);
    }
    if (q.isNotEmpty) {
      where.add('(p.name LIKE ? OR p.file_no=? OR r.id IN (SELECT rx_id FROM rx_items WHERE drug LIKE ?))');
      args.addAll(['%$q%', q, '%$q%']);
    }
    final rows = await (await db).rawQuery(
        '$_rxSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY r.date DESC LIMIT $limit', args);
    return [for (final r in rows) Prescription.fromMap(r, await _rxItems(r['id'] as int))];
  }

  /// Saves the prescription and its medicines (replacing earlier ones).
  static Future<int> savePrescription(Prescription rx) async {
    final d = await db;
    return d.transaction((t) async {
      if (rx.id == null) {
        rx.id = await t.insert('prescriptions', rx.toMap());
      } else {
        await t.update('prescriptions', rx.toMap(), where: 'id=?', whereArgs: [rx.id]);
        await t.delete('rx_items', where: 'rx_id=?', whereArgs: [rx.id]);
      }
      for (final it in rx.items) {
        await t.insert('rx_items', {...it.toMap(), 'rx_id': rx.id});
      }
      return rx.id!;
    });
  }

  static Future<void> deletePrescription(int id) async {
    final d = await db;
    await d.transaction((t) async {
      await t.delete('rx_items', where: 'rx_id=?', whereArgs: [id]);
      await t.delete('prescriptions', where: 'id=?', whereArgs: [id]);
    });
  }

  // ---------- drugs ----------
  static Future<List<Drug>> drugs({String q = ''}) async {
    final rows = await (await db).query('drugs',
        where: q.isEmpty ? 'active=1' : 'active=1 AND name LIKE ?', whereArgs: q.isEmpty ? null : ['%$q%'], orderBy: 'name');
    return rows.map(Drug.fromMap).toList();
  }

  static Future<int> saveDrug(Drug dr) async {
    final d = await db;
    if (dr.id == null) return dr.id = await d.insert('drugs', dr.toMap());
    await d.update('drugs', dr.toMap(), where: 'id=?', whereArgs: [dr.id]);
    return dr.id!;
  }

  static Future<void> deleteDrug(int id) async {
    await (await db).update('drugs', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- lab and imaging ----------
  static const _labSelect = 'SELECT l.*, p.name AS party_name, st.name AS staff_name FROM lab_orders l '
      'LEFT JOIN parties p ON p.id=l.party_id LEFT JOIN staff st ON st.id=l.staff_id ';

  static Future<List<LabOrder>> labOrders({int? partyId, int? visitId, String? status, int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (partyId != null) {
      where.add('l.party_id=?');
      args.add(partyId);
    }
    if (visitId != null) {
      where.add('l.visit_id=?');
      args.add(visitId);
    }
    if (status != null) {
      where.add('l.status=?');
      args.add(status);
    }
    final rows = await (await db).rawQuery(
        '$_labSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY l.date DESC, l.id LIMIT $limit',
        args);
    return rows.map(LabOrder.fromMap).toList();
  }

  static Future<int> saveLabOrder(LabOrder o) async {
    final d = await db;
    if (o.id == null) return o.id = await d.insert('lab_orders', o.toMap());
    await d.update('lab_orders', o.toMap(), where: 'id=?', whereArgs: [o.id]);
    return o.id!;
  }

  static Future<void> deleteLabOrder(int id) async {
    await (await db).delete('lab_orders', where: 'id=?', whereArgs: [id]);
  }

  /// Names ordered before, most used first, for suggestions.
  static Future<List<String>> labNames(String kind) async {
    final rows = await (await db).rawQuery(
        'SELECT name, COUNT(*) c FROM lab_orders WHERE kind=? GROUP BY name ORDER BY c DESC LIMIT 60', [kind]);
    return [for (final r in rows) r['name'] as String];
  }

  // ---------- clinic dashboard ----------
  /// Today's figures: (appointments, waiting, visits, revenue).
  static Future<(int, int, int, double)> today({int? staffId}) async {
    final d = await db;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day).toIso8601String();
    final to = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    final doc = staffId == null ? '' : ' AND staff_id=$staffId';
    int c(List<Map<String, Object?>> r) => (r.first['c'] as int?) ?? 0;
    final appts = c(await d.rawQuery(
        "SELECT COUNT(*) c FROM appointments WHERE start>=? AND start<? AND status NOT IN ('cancelled')$doc", [from, to]));
    final waiting = c(await d.rawQuery(
        "SELECT COUNT(*) c FROM appointments WHERE start>=? AND start<? AND status='waiting'$doc", [from, to]));
    final visits = c(await d.rawQuery('SELECT COUNT(*) c FROM visits WHERE date>=? AND date<?$doc', [from, to]));
    final rev = (await d.rawQuery('SELECT SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<?$doc', [from, to]))
        .first['t'];
    return (appts, waiting, visits, (rev as num?)?.toDouble() ?? 0);
  }

  // ---------- purchases ----------
  static Future<int> savePurchase(Purchase pu, {bool updateCost = true}) async {
    final d = await db;
    return d.transaction((t) async {
      final id = await t.insert('purchases', pu.toMap()..remove('id'));
      for (final it in pu.items) {
        await t.insert('purchase_items', {...it.toMap(), 'purchase_id': id});
        if (it.productId != null) {
          await t.rawUpdate('UPDATE products SET stock=stock+? WHERE id=?', [it.qty, it.productId]);
          if (updateCost) {
            await t.rawUpdate('UPDATE products SET cost=? WHERE id=?', [it.cost, it.productId]);
          }
        }
      }
      final due = r2(pu.total - pu.paid);
      if (pu.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [due, pu.partyId]);
      }
      return id;
    });
  }

  static Future<List<Purchase>> purchases(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        'SELECT u.*, p.name AS party_name FROM purchases u LEFT JOIN parties p ON p.id=u.party_id '
        'WHERE u.date>=? AND u.date<? ORDER BY u.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Purchase.fromMap(r, const [])).toList();
  }

  static Future<Purchase?> purchase(int id) async {
    final d = await db;
    final rows = await d.rawQuery(
        'SELECT u.*, p.name AS party_name FROM purchases u LEFT JOIN parties p ON p.id=u.party_id WHERE u.id=?',
        [id]);
    if (rows.isEmpty) return null;
    final items = await d.query('purchase_items', where: 'purchase_id=?', whereArgs: [id], orderBy: 'id');
    return Purchase.fromMap(rows.first, items.map(PurchaseItem.fromMap).toList());
  }

  // ---------- expenses ----------
  static Future<void> saveExpense(Expense e) async {
    final d = await db;
    if (e.id == null) {
      await d.insert('expenses', e.toMap()..remove('id'));
    } else {
      await d.update('expenses', e.toMap(), where: 'id=?', whereArgs: [e.id]);
    }
  }

  static Future<void> deleteExpense(int id) async {
    await (await db).delete('expenses', where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Expense>> expenses(DateTime from, DateTime to) async {
    final rows = await (await db).query('expenses',
        where: 'date>=? AND date<?', whereArgs: [from.toIso8601String(), to.toIso8601String()], orderBy: 'date DESC');
    return rows.map(Expense.fromMap).toList();
  }

  // ---------- reports ----------
  static Future<Report> report(DateTime from, DateTime to) async {
    final d = await db;
    final a = [from.toIso8601String(), to.toIso8601String()];
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    final s = (await d.rawQuery(
        'SELECT COUNT(*) c, SUM(total) t, SUM(discount) dis, SUM(tax) tax, SUM(paid) paid '
        'FROM sales WHERE voided=0 AND date>=? AND date<?',
        a))
        .first;
    final cogs = (await d.rawQuery(
        'SELECT SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<?',
        a))
        .first;
    final exp = (await d.rawQuery('SELECT SUM(amount) t FROM expenses WHERE date>=? AND date<?', a)).first;
    final pur = (await d.rawQuery('SELECT SUM(total) t FROM purchases WHERE date>=? AND date<?', a)).first;
    final top = await d.rawQuery(
        'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.price) t FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 10',
        a);
    final byExp = await d.rawQuery(
        "SELECT COALESCE(NULLIF(category,''),'-') c, SUM(amount) t FROM expenses WHERE date>=? AND date<? "
        'GROUP BY c ORDER BY t DESC',
        a);
    final recv = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind IN ('C','I')")).first;
    final payable = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind='S'")).first;
    final stock = (await d.rawQuery(
            'SELECT SUM(stock*cost) c, SUM(stock*price) p FROM products WHERE active=1 AND track_stock=1 AND stock>0'))
        .first;
    // Sales are stored tax-inclusive; revenue excludes tax collected.
    final revenue = n(s['t']) - n(s['tax']);
    return Report(
      count: (s['c'] as int?) ?? 0,
      sales: n(s['t']),
      tax: n(s['tax']),
      discount: n(s['dis']),
      collected: n(s['paid']),
      cogs: n(cogs['c']),
      gross: revenue - n(cogs['c']),
      expenses: n(exp['t']),
      purchases: n(pur['t']),
      receivable: n(recv['t']),
      payable: n(payable['t']),
      stockCost: n(stock['c']),
      stockValue: n(stock['p']),
      top: top.map((r) => (r['name'] as String, n(r['q']), n(r['t']))).toList(),
      expenseByCategory: byExp.map((r) => (r['c'] as String, n(r['t']))).toList(),
    );
  }

  /// Sales totals across [from]..[to] (to exclusive): one bar a day for up to
  /// 62 days, otherwise one a month. Returns (bucket start, total, monthly).
  static Future<(List<(DateTime, double)>, bool)> series(DateTime from, DateTime to) async {
    final monthly = to.difference(from).inDays > 62;
    final len = monthly ? 7 : 10;
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,$len) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<? GROUP BY d',
        [from.toIso8601String(), to.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num?)?.toDouble() ?? 0};
    final out = <(DateTime, double)>[];
    var d = monthly ? DateTime(from.year, from.month) : DateTime(from.year, from.month, from.day);
    while (d.isBefore(to) && out.length < 400) {
      out.add((d, m[d.toIso8601String().substring(0, len)] ?? 0));
      d = monthly ? DateTime(d.year, d.month + 1) : DateTime(d.year, d.month, d.day + 1);
    }
    return (out, monthly);
  }

  /// Daily totals for the last [days] days (oldest first).
  static Future<List<(DateTime, double)>> daily(int days) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days - 1));
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,10) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? GROUP BY d',
        [start.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num).toDouble()};
    return List.generate(days, (i) {
      final day = start.add(Duration(days: i));
      final k = day.toIso8601String().substring(0, 10);
      return (day, m[k] ?? 0);
    });
  }
}

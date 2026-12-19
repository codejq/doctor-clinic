double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

class Product {
  int? id;
  String name;
  String? barcode;
  String? category;
  double price;
  double cost;
  double stock;
  String? unit;
  double lowStock;
  bool trackStock;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.unit,
    this.lowStock = 0,
    this.trackStock = true,
  });

  bool get isLow => trackStock && stock <= lowStock;

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        barcode: m['barcode'] as String?,
        category: m['category'] as String?,
        price: _d(m['price']),
        cost: _d(m['cost']),
        stock: _d(m['stock']),
        unit: m['unit'] as String?,
        lowStock: _d(m['low_stock']),
        trackStock: (m['track_stock'] as int? ?? 1) == 1,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'barcode': (barcode ?? '').isEmpty ? null : barcode,
        'category': (category ?? '').isEmpty ? null : category,
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'low_stock': lowStock,
        'track_stock': trackStock ? 1 : 0,
      };
}

DateTime? _dt(Object? v) => v == null || (v as String).isEmpty ? null : DateTime.tryParse(v);
double? _dn(Object? v) => (v as num?)?.toDouble();
String? _s(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();

/// A patient (kind 'C'), a supplier ('S') or an insurance company ('I').
class Party {
  int? id;
  String kind;
  String name;
  String? phone;
  String? email;
  String? address;
  String? note;
  double balance;

  // Patients.
  String? fileNo;
  String? nationalId;
  String? gender; // 'M' or 'F'
  DateTime? dob;
  String? nationality; // ISO country code, e.g. 'SA'
  String? blood;
  String? allergies;
  String? chronic;
  String? emergency;
  int? insurerId;
  String? insurerName;
  String? policyNo;
  String? memberId;
  DateTime? insuranceExpiry;

  // Insurance companies: the percent of a bill they pay, and the most a
  // patient pays on one bill (0 = no limit).
  double coverage;
  double copayCap;

  Party({
    this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.note,
    this.balance = 0,
    this.fileNo,
    this.nationalId,
    this.gender,
    this.dob,
    this.nationality,
    this.blood,
    this.allergies,
    this.chronic,
    this.emergency,
    this.insurerId,
    this.insurerName,
    this.policyNo,
    this.memberId,
    this.insuranceExpiry,
    this.coverage = 0,
    this.copayCap = 0,
  });

  bool get isPatient => kind == 'C';

  factory Party.fromMap(Map<String, Object?> m) => Party(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        note: m['note'] as String?,
        balance: _d(m['balance']),
        fileNo: m['file_no'] as String?,
        nationalId: m['national_id'] as String?,
        gender: m['gender'] as String?,
        dob: _dt(m['dob']),
        nationality: m['nationality'] as String?,
        blood: m['blood'] as String?,
        allergies: m['allergies'] as String?,
        chronic: m['chronic'] as String?,
        emergency: m['emergency'] as String?,
        insurerId: m['insurer_id'] as int?,
        insurerName: m['insurer_name'] as String?,
        policyNo: m['policy_no'] as String?,
        memberId: m['member_id'] as String?,
        insuranceExpiry: _dt(m['insurance_expiry']),
        coverage: _d(m['coverage']),
        copayCap: _d(m['copay_cap']),
      );

  Map<String, Object?> toMap() => {
        'kind': kind,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'note': note,
        'balance': balance,
        'file_no': _s(fileNo),
        'national_id': _s(nationalId),
        'gender': _s(gender),
        'dob': dob?.toIso8601String().substring(0, 10),
        'nationality': _s(nationality),
        'blood': _s(blood),
        'allergies': _s(allergies),
        'chronic': _s(chronic),
        'emergency': _s(emergency),
        'insurer_id': insurerId,
        'policy_no': _s(policyNo),
        'member_id': _s(memberId),
        'insurance_expiry': insuranceExpiry?.toIso8601String().substring(0, 10),
        'coverage': coverage,
        'copay_cap': copayCap,
      };
}

class SaleItem {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;

  /// Who did the work (optional), the staff member's commission rate at the
  /// time of the sale, and their name for display.
  int? staffId;
  double commissionPct;
  String? staffName;

  SaleItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
    this.staffId,
    this.commissionPct = 0,
    this.staffName,
  });

  double get total => qty * price;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        staffId: m['staff_id'] as int?,
        commissionPct: _d(m['commission_pct']),
        staffName: m['staff_name'] as String?,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'price': price,
        'cost': cost,
        'staff_id': staffId,
        'commission_pct': commissionPct,
      };
}

class Sale {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double subtotal;
  double discount;
  double service;
  double tax;
  double total;
  double paid;
  String method;
  String? note;
  bool voided;
  List<SaleItem> items;

  /// The treating doctor, the visit billed, and the insurance company with
  /// the part of [total] it pays (the patient owes the rest).
  int? staffId;
  String? staffName;
  int? visitId;
  int? insurerId;
  String? insurerName;
  double insurance;

  /// Saudi private healthcare for a citizen: VAT zero-rated (VATEX-SA-HEA).
  bool zeroRated;

  Sale({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.subtotal,
    this.discount = 0,
    this.service = 0,
    this.tax = 0,
    required this.total,
    required this.paid,
    this.method = 'cash',
    this.note,
    this.voided = false,
    this.items = const [],
    this.staffId,
    this.staffName,
    this.visitId,
    this.insurerId,
    this.insurerName,
    this.insurance = 0,
    this.zeroRated = false,
  });

  /// What the patient pays: the total less the insurance share.
  double get patientShare => total - insurance;

  /// What the patient still owes.
  double get due => patientShare - paid;

  factory Sale.fromMap(Map<String, Object?> m, List<SaleItem> items) => Sale(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        subtotal: _d(m['subtotal']),
        discount: _d(m['discount']),
        service: _d(m['service']),
        tax: _d(m['tax']),
        total: _d(m['total']),
        paid: _d(m['paid']),
        method: (m['method'] as String?) ?? 'cash',
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
        items: items,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        visitId: m['visit_id'] as int?,
        insurerId: m['insurer_id'] as int?,
        insurerName: m['insurer_name'] as String?,
        insurance: _d(m['insurance']),
        zeroRated: (m['zero_rated'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'subtotal': subtotal,
        'discount': discount,
        'service': service,
        'tax': tax,
        'total': total,
        'paid': paid,
        'method': method,
        'note': note,
        'staff_id': staffId,
        'visit_id': visitId,
        'insurer_id': insurerId,
        'insurance': insurance,
        'zero_rated': zeroRated ? 1 : 0,
      };
}

class PurchaseItem {
  int? productId;
  String name;
  double qty;
  double cost;

  PurchaseItem({this.productId, required this.name, required this.qty, required this.cost});

  double get total => qty * cost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
      productId: m['product_id'] as int?, name: m['name'] as String, qty: _d(m['qty']), cost: _d(m['cost']));

  Map<String, Object?> toMap() => {'product_id': productId, 'name': name, 'qty': qty, 'cost': cost};
}

class Purchase {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double total;
  double paid;
  String? note;
  List<PurchaseItem> items;

  Purchase({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.total,
    required this.paid,
    this.note,
    this.items = const [],
  });

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        total: _d(m['total']),
        paid: _d(m['paid']),
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'total': total,
        'paid': paid,
        'note': note,
      };
}

class Expense {
  int? id;
  DateTime date;
  String? category;
  double amount;
  String? note;

  Expense({this.id, required this.date, this.category, required this.amount, this.note});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        category: m['category'] as String?,
        amount: _d(m['amount']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() =>
      {'id': id, 'date': date.toIso8601String(), 'category': category, 'amount': amount, 'note': note};
}

class Report {
  final int count;
  final double sales, tax, discount, collected, cogs, gross, expenses, purchases;
  final double receivable, payable, stockCost, stockValue;
  final List<(String, double, double)> top;
  final List<(String, double)> expenseByCategory;

  const Report({
    required this.count,
    required this.sales,
    required this.tax,
    required this.discount,
    required this.collected,
    required this.cogs,
    required this.gross,
    required this.expenses,
    required this.purchases,
    required this.receivable,
    required this.payable,
    required this.stockCost,
    required this.stockValue,
    required this.top,
    required this.expenseByCategory,
  });

  double get net => gross - expenses;
}

/// A doctor or another member of the clinic's staff. Doctors may earn a
/// commission on what they bill.
class Staff {
  int? id;
  String name;
  String? phone;
  double commission;
  bool active;

  /// doctor, nurse, reception or other.
  String role;
  String? specialty;
  String? license;

  /// Consultation fee, billed when a visit is invoiced.
  double fee;

  /// Working days (DateTime.monday..sunday) and hours ('HH:mm').
  List<int> days;
  String from;
  String to;

  Staff({
    this.id,
    required this.name,
    this.phone,
    this.commission = 0,
    this.active = true,
    this.role = 'doctor',
    this.specialty,
    this.license,
    this.fee = 0,
    List<int>? days,
    this.from = '09:00',
    this.to = '17:00',
  }) : days = days ?? const [1, 2, 3, 4, 6, 7];

  bool get isDoctor => role == 'doctor';

  static const roles = ['doctor', 'nurse', 'reception', 'other'];

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commission: _d(m['commission']),
        active: (m['active'] as int? ?? 1) == 1,
        role: m['role'] as String? ?? 'doctor',
        specialty: m['specialty'] as String?,
        license: m['license'] as String?,
        fee: _d(m['fee']),
        days: [
          for (final p in ((m['days'] as String?) ?? '1,2,3,4,6,7').split(','))
            if (int.tryParse(p) != null) int.parse(p)
        ],
        from: m['hours_from'] as String? ?? '09:00',
        to: m['hours_to'] as String? ?? '17:00',
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'phone': phone,
        'commission': commission,
        'active': active ? 1 : 0,
        'role': role,
        'specialty': _s(specialty),
        'license': _s(license),
        'fee': fee,
        'days': days.join(','),
        'hours_from': from,
        'hours_to': to,
      };
}

/// A booked time with a patient, usually with a doctor. Patients who arrive
/// join the day's queue with a number.
class Appointment {
  int? id;
  DateTime start;
  int minutes;
  int? partyId;
  String name;
  String? phone;
  String? email;
  String? service;
  int? staffId;
  String? staffName;

  /// booked, waiting, in_room, done, cancelled or no_show.
  String status;
  String? note;
  bool reminded;

  /// new, followup, consult or procedure.
  String visitType;
  int? queueNo;
  DateTime? arrived;

  Appointment({
    this.id,
    required this.start,
    this.minutes = 30,
    this.partyId,
    required this.name,
    this.phone,
    this.email,
    this.service,
    this.staffId,
    this.staffName,
    this.status = 'booked',
    this.note,
    this.reminded = false,
    this.visitType = 'new',
    this.queueNo,
    this.arrived,
  });

  DateTime get end => start.add(Duration(minutes: minutes));

  /// Still to be seen: booked, or in the queue.
  bool get open => status == 'booked' || status == 'waiting' || status == 'in_room';

  static const statuses = ['booked', 'waiting', 'in_room', 'done', 'cancelled', 'no_show'];
  static const types = ['new', 'followup', 'consult', 'procedure'];

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        start: DateTime.parse(m['start'] as String),
        minutes: m['minutes'] as int? ?? 30,
        partyId: m['party_id'] as int?,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        service: m['service'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        status: m['status'] as String? ?? 'booked',
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
        visitType: m['visit_type'] as String? ?? 'new',
        queueNo: m['queue_no'] as int?,
        arrived: _dt(m['arrived']),
      );

  Map<String, Object?> toMap() => {
        'start': start.toIso8601String(),
        'minutes': minutes,
        'party_id': partyId,
        'name': name,
        'phone': phone,
        'email': email,
        'service': service,
        'staff_id': staffId,
        'status': status,
        'note': note,
        'reminded': reminded ? 1 : 0,
        'visit_type': visitType,
        'queue_no': queueNo,
        'arrived': arrived?.toIso8601String(),
      };
}

/// One staff member's work in a period: sale lines, net sales and commission.
class StaffCommission {
  final int staffId;
  final String name;
  final double services, net, commission;
  const StaffCommission(this.staffId, this.name, this.services, this.net, this.commission);
}

/// One consultation: vital signs, the doctor's notes, diagnosis and plan.
class Visit {
  int? id;
  DateTime date;
  int partyId;
  String? partyName;
  int? staffId;
  String? staffName;
  int? appointmentId;
  int? saleId;

  String? complaint;
  String? history;
  String? exam;
  String? diagnosis;
  String? icd;
  String? plan;
  DateTime? followUp;

  // Vital signs; null when not taken.
  double? temp; // °C
  double? sys; // blood pressure, mmHg
  double? dia;
  double? pulse; // beats/min
  double? resp; // breaths/min
  double? spo2; // %
  double? weight; // kg
  double? height; // cm
  double? glucose; // mg/dL

  Visit({
    this.id,
    required this.date,
    required this.partyId,
    this.partyName,
    this.staffId,
    this.staffName,
    this.appointmentId,
    this.saleId,
    this.complaint,
    this.history,
    this.exam,
    this.diagnosis,
    this.icd,
    this.plan,
    this.followUp,
    this.temp,
    this.sys,
    this.dia,
    this.pulse,
    this.resp,
    this.spo2,
    this.weight,
    this.height,
    this.glucose,
  });

  static const vitalKeys = ['temp', 'sys', 'dia', 'pulse', 'resp', 'spo2', 'weight', 'height', 'glucose'];

  double? vital(String k) => switch (k) {
        'temp' => temp,
        'sys' => sys,
        'dia' => dia,
        'pulse' => pulse,
        'resp' => resp,
        'spo2' => spo2,
        'weight' => weight,
        'height' => height,
        'glucose' => glucose,
        _ => null,
      };

  void setVital(String k, double? v) {
    switch (k) {
      case 'temp':
        temp = v;
      case 'sys':
        sys = v;
      case 'dia':
        dia = v;
      case 'pulse':
        pulse = v;
      case 'resp':
        resp = v;
      case 'spo2':
        spo2 = v;
      case 'weight':
        weight = v;
      case 'height':
        height = v;
      case 'glucose':
        glucose = v;
    }
  }

  factory Visit.fromMap(Map<String, Object?> m) => Visit(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int,
        partyName: m['party_name'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        appointmentId: m['appointment_id'] as int?,
        saleId: m['sale_id'] as int?,
        complaint: m['complaint'] as String?,
        history: m['history'] as String?,
        exam: m['exam'] as String?,
        diagnosis: m['diagnosis'] as String?,
        icd: m['icd'] as String?,
        plan: m['plan'] as String?,
        followUp: _dt(m['follow_up']),
        temp: _dn(m['temp']),
        sys: _dn(m['sys']),
        dia: _dn(m['dia']),
        pulse: _dn(m['pulse']),
        resp: _dn(m['resp']),
        spo2: _dn(m['spo2']),
        weight: _dn(m['weight']),
        height: _dn(m['height']),
        glucose: _dn(m['glucose']),
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'party_id': partyId,
        'staff_id': staffId,
        'appointment_id': appointmentId,
        'sale_id': saleId,
        'complaint': _s(complaint),
        'history': _s(history),
        'exam': _s(exam),
        'diagnosis': _s(diagnosis),
        'icd': _s(icd),
        'plan': _s(plan),
        'follow_up': followUp?.toIso8601String().substring(0, 10),
        for (final k in vitalKeys) k: vital(k),
      };
}

/// One medicine on a prescription.
class RxItem {
  String drug;
  String? dose;
  String? frequency;
  String? duration;
  String? route;
  String? instructions;

  RxItem({required this.drug, this.dose, this.frequency, this.duration, this.route, this.instructions});

  factory RxItem.fromMap(Map<String, Object?> m) => RxItem(
        drug: m['drug'] as String,
        dose: m['dose'] as String?,
        frequency: m['frequency'] as String?,
        duration: m['duration'] as String?,
        route: m['route'] as String?,
        instructions: m['instructions'] as String?,
      );

  Map<String, Object?> toMap() => {
        'drug': drug,
        'dose': _s(dose),
        'frequency': _s(frequency),
        'duration': _s(duration),
        'route': _s(route),
        'instructions': _s(instructions),
      };

  RxItem copy() => RxItem.fromMap(toMap());
}

class Prescription {
  int? id;
  DateTime date;
  int partyId;
  String? partyName;
  int? staffId;
  String? staffName;
  int? visitId;
  String? diagnosis;
  String? note;
  List<RxItem> items;

  Prescription({
    this.id,
    required this.date,
    required this.partyId,
    this.partyName,
    this.staffId,
    this.staffName,
    this.visitId,
    this.diagnosis,
    this.note,
    List<RxItem>? items,
  }) : items = items ?? [];

  factory Prescription.fromMap(Map<String, Object?> m, List<RxItem> items) => Prescription(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int,
        partyName: m['party_name'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        visitId: m['visit_id'] as int?,
        diagnosis: m['diagnosis'] as String?,
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'party_id': partyId,
        'staff_id': staffId,
        'visit_id': visitId,
        'diagnosis': _s(diagnosis),
        'note': _s(note),
      };
}

/// A medicine in the clinic's list, with the usual way it is prescribed.
class Drug {
  int? id;
  String name;
  String? form;
  String? dose;
  String? frequency;
  String? duration;
  String? route;
  String? instructions;

  Drug({this.id, required this.name, this.form, this.dose, this.frequency, this.duration, this.route, this.instructions});

  factory Drug.fromMap(Map<String, Object?> m) => Drug(
        id: m['id'] as int?,
        name: m['name'] as String,
        form: m['form'] as String?,
        dose: m['dose'] as String?,
        frequency: m['frequency'] as String?,
        duration: m['duration'] as String?,
        route: m['route'] as String?,
        instructions: m['instructions'] as String?,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'form': _s(form),
        'dose': _s(dose),
        'frequency': _s(frequency),
        'duration': _s(duration),
        'route': _s(route),
        'instructions': _s(instructions),
      };

  RxItem toItem() => RxItem(
      drug: name, dose: dose, frequency: frequency, duration: duration, route: route, instructions: instructions);
}

/// A laboratory test or imaging study ordered for a patient, and its result.
class LabOrder {
  int? id;
  DateTime date;
  int partyId;
  String? partyName;
  int? staffId;
  String? staffName;
  int? visitId;

  /// lab or imaging.
  String kind;
  String name;

  /// ordered or done.
  String status;
  String? result;
  DateTime? resultDate;

  LabOrder({
    this.id,
    required this.date,
    required this.partyId,
    this.partyName,
    this.staffId,
    this.staffName,
    this.visitId,
    this.kind = 'lab',
    required this.name,
    this.status = 'ordered',
    this.result,
    this.resultDate,
  });

  factory LabOrder.fromMap(Map<String, Object?> m) => LabOrder(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int,
        partyName: m['party_name'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        visitId: m['visit_id'] as int?,
        kind: m['kind'] as String? ?? 'lab',
        name: m['name'] as String,
        status: m['status'] as String? ?? 'ordered',
        result: m['result'] as String?,
        resultDate: _dt(m['result_date']),
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'party_id': partyId,
        'staff_id': staffId,
        'visit_id': visitId,
        'kind': kind,
        'name': name,
        'status': status,
        'result': _s(result),
        'result_date': resultDate?.toIso8601String(),
      };
}

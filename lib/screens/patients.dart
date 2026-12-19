import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../booking.dart';
import '../clinic.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'invoices.dart';
import 'labs.dart';
import 'parties.dart';
import 'pickers.dart';
import 'prescriptions.dart';
import 'sell.dart';
import 'settings.dart' show countries;
import 'visit.dart';

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// A short line about a patient: file number, age, gender and phone.
String patientLine(Party p) => [
      if ((p.fileNo ?? '').isNotEmpty) '#${p.fileNo}',
      ageText(p.dob),
      if (p.gender != null) tr(p.gender == 'M' ? 'male' : 'female'),
      if ((p.phone ?? '').isNotEmpty) p.phone!,
    ].where((e) => e.isNotEmpty).join('  ·  ');

/// A searchable list to choose a patient, with a button to register a new
/// one. Returns null when dismissed.
Future<Party?> pickPatient(BuildContext context, {bool allowNone = false}) {
  return showModalBottomSheet<Party>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.88, child: _PatientPicker(allowNone: allowNone)),
  );
}

class _PatientPicker extends StatefulWidget {
  const _PatientPicker({required this.allowNone});
  final bool allowNone;

  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  final _q = TextEditingController();
  List<Party> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.parties('C', q: _q.text.trim(), limit: 200);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: true,
              decoration:
                  InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_patient')),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('new_patient'),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () async {
              final p = await Navigator.push<Party>(
                  context, MaterialPageRoute(builder: (_) => PatientForm(patient: Party(kind: 'C', name: _q.text))));
              if (p != null && context.mounted) Navigator.pop(context, p);
            },
          ),
        ]),
      ),
      Expanded(
        child: ListView(children: [
          if (widget.allowNone)
            ListTile(
              leading: const Icon(Icons.person_off_rounded),
              title: Text(tr('walk_in')),
              onTap: () => Navigator.pop(context, Party(kind: 'C', name: '')),
            ),
          for (final p in _items)
            ListTile(
              leading: CircleAvatar(child: Text(p.name.isEmpty ? '?' : p.name.characters.first)),
              title: Text(p.name),
              subtitle: Text(patientLine(p)),
              trailing: (p.allergies ?? '').isEmpty
                  ? null
                  : Tooltip(message: p.allergies!, child: const Icon(Icons.warning_amber_rounded, color: Colors.red)),
              onTap: () => Navigator.pop(context, p),
            ),
          if (_items.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Empty(icon: Icons.person_search_rounded, message: tr('no_patients'))),
        ]),
      ),
    ]);
  }
}

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key});

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  final _q = TextEditingController();
  List<Party>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.parties('C', q: _q.text.trim());
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(title: Text(tr('patients'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final p = await Navigator.push<Party>(
              context, MaterialPageRoute(builder: (_) => PatientForm(patient: Party(kind: 'C', name: ''))));
          if (p != null && context.mounted) {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => PatientScreen(id: p.id!)));
          }
          _load();
        },
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('new_patient')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_patient')),
            onChanged: (_) => _load(),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.groups_rounded, message: tr('no_patients'))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final p = items[i];
                        return ListTile(
                          leading: CircleAvatar(child: Text(p.name.isEmpty ? '?' : p.name.characters.first)),
                          title: Text(p.name),
                          subtitle: Text(patientLine(p)),
                          trailing: p.balance.abs() < 0.005
                              ? ((p.allergies ?? '').isEmpty
                                  ? null
                                  : const Icon(Icons.warning_amber_rounded, color: Colors.red))
                              : Text(app.money(p.balance), style: TextStyle(color: cs.error)),
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => PatientScreen(id: p.id!)));
                            _load();
                          },
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

/// Register or edit a patient. Returns the saved patient.
class PatientForm extends StatefulWidget {
  const PatientForm({super.key, required this.patient});
  final Party patient;

  @override
  State<PatientForm> createState() => _PatientFormState();
}

class _PatientFormState extends State<PatientForm> {
  final _form = GlobalKey<FormState>();
  late final p = widget.patient;
  late final _name = TextEditingController(text: p.name);
  late final _phone = TextEditingController(text: p.phone ?? '');
  late final _email = TextEditingController(text: p.email ?? '');
  late final _address = TextEditingController(text: p.address ?? '');
  late final _note = TextEditingController(text: p.note ?? '');
  late final _fileNo = TextEditingController(text: p.fileNo ?? '');
  late final _nid = TextEditingController(text: p.nationalId ?? '');
  late final _allergies = TextEditingController(text: p.allergies ?? '');
  late final _chronic = TextEditingController(text: p.chronic ?? '');
  late final _emergency = TextEditingController(text: p.emergency ?? '');
  late final _policy = TextEditingController(text: p.policyNo ?? '');
  late final _member = TextEditingController(text: p.memberId ?? '');
  late final _age = TextEditingController(text: p.dob == null ? '' : '${ageOf(p.dob!).$1}');
  late String? _gender = p.gender;
  late DateTime? _dob = p.dob;
  late String _nationality = p.nationality ?? (app.country.isEmpty ? '' : app.country);
  late String? _blood = p.blood;
  late int? _insurerId = p.insurerId;
  late String? _insurerName = p.insurerName;
  late DateTime? _expiry = p.insuranceExpiry;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (p.id == null && _fileNo.text.isEmpty) {
      Db.nextFileNo().then((n) {
        if (mounted && _fileNo.text.isEmpty) setState(() => _fileNo.text = n);
      });
    }
  }

  String? _opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _saving) return;
    final nid = _nid.text.trim();
    if (nid.isNotEmpty) {
      final other = await Db.patientById(nid, except: p.id);
      if (!mounted) return;
      if (other != null &&
          !await confirm(context, tr('same_id_exists').replaceAll('{name}', '${other.name} (#${other.fileNo ?? ''})'))) {
        return;
      }
    }
    if (!mounted) return;
    setState(() => _saving = true);
    p
      ..name = _name.text.trim()
      ..phone = _opt(_phone)
      ..email = _opt(_email)
      ..address = _opt(_address)
      ..note = _opt(_note)
      ..fileNo = _opt(_fileNo)
      ..nationalId = nid.isEmpty ? null : nid
      ..gender = _gender
      ..dob = _dob
      ..nationality = _nationality.isEmpty ? null : _nationality
      ..blood = _blood
      ..allergies = _opt(_allergies)
      ..chronic = _opt(_chronic)
      ..emergency = _opt(_emergency)
      ..insurerId = _insurerId
      ..insurerName = _insurerName
      ..policyNo = _opt(_policy)
      ..memberId = _opt(_member)
      ..insuranceExpiry = _expiry;
    await Db.saveParty(p);
    if (mounted) Navigator.pop(context, p);
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(t,
            style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final nid = _nid.text.trim();
    final citizen = _nationality == 'SA' && isSaudiNationalId(nid);
    return Scaffold(
      appBar: BlueBar(
        title: Text(p.id == null ? tr('new_patient') : p.name),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            controller: _name,
            autofocus: p.id == null && p.name.isEmpty,
            decoration: InputDecoration(labelText: tr('patient_name'), prefixIcon: const Icon(Icons.person_rounded)),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: tr('phone'), prefixIcon: const Icon(Icons.phone_rounded)),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 120,
              child: TextFormField(controller: _fileNo, decoration: InputDecoration(labelText: tr('file_no'))),
            ),
          ]),
          gap,
          SegmentedButton<String?>(
            segments: [
              ButtonSegment(value: 'M', label: Text(tr('male')), icon: const Icon(Icons.male_rounded)),
              ButtonSegment(value: 'F', label: Text(tr('female')), icon: const Icon(Icons.female_rounded)),
            ],
            emptySelectionAllowed: true,
            selected: {if (_gender != null) _gender},
            onSelectionChanged: (s) => setState(() => _gender = s.isEmpty ? null : s.first),
          ),
          gap,
          Row(children: [
            Expanded(
              flex: 3,
              child: DateField(
                label: tr('dob'),
                value: _dob,
                icon: Icons.cake_rounded,
                last: DateTime.now(),
                onChanged: (d) => setState(() {
                  _dob = d;
                  _age.text = d == null ? '' : '${ageOf(d).$1}';
                }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              // Typing an age sets an approximate date of birth (1 January).
              child: TextFormField(
                controller: _age,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('age_years')),
                onChanged: (v) {
                  final y = int.tryParse(v.trim());
                  if (y == null || y < 0 || y > 130) return;
                  setState(() => _dob = DateTime(DateTime.now().year - y, 1, 1));
                },
              ),
            ),
          ]),
          gap,
          Row(children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: _nid,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('national_id'), prefixIcon: const Icon(Icons.badge_rounded)),
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (RegExp(r'^[12]\d{9}$').hasMatch(t) && !validSaudiIdChecksum(t)) return tr('id_check_failed');
                  return null;
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                initialValue: countries.containsKey(_nationality) ? _nationality : '',
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('nationality')),
                items: [
                  for (final c in countries.keys)
                    DropdownMenuItem(
                        value: c, child: Text('${countries[c]} ${c.isEmpty ? tr('other') : tr('country_$c')}')),
                ],
                onChanged: (v) => setState(() => _nationality = v ?? ''),
              ),
            ),
          ]),
          if (app.zeroCitizens && citizen)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('citizen_zero_hint'), style: TextStyle(color: Colors.green.shade800, fontSize: 12)),
            ),
          _head(tr('medical_info')),
          DropdownButtonFormField<String?>(
            initialValue: _blood,
            decoration: InputDecoration(labelText: tr('blood_group'), prefixIcon: const Icon(Icons.bloodtype_rounded)),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(tr('unknown'))),
              for (final b in bloodGroups) DropdownMenuItem<String?>(value: b, child: Text(b)),
            ],
            onChanged: (v) => setState(() => _blood = v),
          ),
          gap,
          TextFormField(
            controller: _allergies,
            decoration: InputDecoration(
                labelText: tr('allergies'), prefixIcon: const Icon(Icons.warning_amber_rounded, color: Colors.red)),
          ),
          gap,
          TextFormField(
            controller: _chronic,
            maxLines: 2,
            decoration:
                InputDecoration(labelText: tr('chronic'), prefixIcon: const Icon(Icons.monitor_heart_rounded)),
          ),
          _head(tr('insurance')),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.health_and_safety_rounded),
            title: Text(_insurerName ?? tr('no_insurance')),
            subtitle: Text(tr('insurer')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final i = await pickParty(context, 'I');
              if (i == null) return;
              setState(() {
                _insurerId = i.id;
                _insurerName = i.id == null ? null : i.name;
              });
            },
          ),
          if (_insurerId != null) ...[
            Row(children: [
              Expanded(child: TextFormField(controller: _policy, decoration: InputDecoration(labelText: tr('policy_no')))),
              const SizedBox(width: 8),
              Expanded(child: TextFormField(controller: _member, decoration: InputDecoration(labelText: tr('member_id')))),
            ]),
            gap,
            DateField(label: tr('insurance_expiry'), value: _expiry, onChanged: (d) => setState(() => _expiry = d)),
          ],
          _head(tr('contact')),
          TextFormField(
            controller: _emergency,
            decoration:
                InputDecoration(labelText: tr('emergency_contact'), prefixIcon: const Icon(Icons.contact_phone_rounded)),
          ),
          gap,
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: tr('email'), prefixIcon: const Icon(Icons.alternate_email_rounded)),
          ),
          gap,
          TextFormField(controller: _address, decoration: InputDecoration(labelText: tr('address'))),
          gap,
          TextFormField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('save')),
          ),
        ]),
      ),
    );
  }
}

/// Adds the patient to today's queue (a walk-in) and returns the number.
Future<int?> addToQueue(BuildContext context, Party p, {Staff? doctor}) async {
  var doc = doctor;
  if (doc == null && app.multiDoctor) {
    doc = await pickDoctorSheet(context);
    if (doc == null) return null;
  }
  doc ??= await defaultDoctor();
  final a = Appointment(
    start: DateTime.now(),
    minutes: app.defaultDuration,
    partyId: p.id,
    name: p.name,
    phone: p.phone,
    email: p.email,
    staffId: doc?.id,
    staffName: doc?.name,
    visitType: 'new',
  );
  final n = await Db.checkIn(a);
  if (context.mounted) toast(context, tr('queue_added').replaceAll('{n}', '$n'));
  return n;
}

/// A sheet to choose one of the doctors.
Future<Staff?> pickDoctorSheet(BuildContext context) async {
  final docs = await Db.doctors();
  if (!context.mounted) return null;
  if (docs.length == 1) return docs.first;
  return showModalBottomSheet<Staff>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        ListTile(title: Text(tr('choose_doctor'), style: const TextStyle(fontWeight: FontWeight.bold))),
        for (final d in docs)
          ListTile(
            leading: const Icon(Icons.medical_services_rounded),
            title: Text(d.name),
            subtitle: (d.specialty ?? '').isEmpty ? null : Text(d.specialty!),
            onTap: () => Navigator.pop(ctx, d),
          ),
        if (docs.isEmpty) ListTile(title: Text(tr('no_doctors'))),
      ]),
    ),
  );
}

/// A patient's file: details, alerts, balance, and their visits,
/// prescriptions, tests, invoices and appointments.
class PatientScreen extends StatefulWidget {
  const PatientScreen({super.key, required this.id});
  final int id;

  @override
  State<PatientScreen> createState() => _PatientScreenState();
}

class _PatientScreenState extends State<PatientScreen> {
  Party? _p;
  List<Visit> _visits = [];
  List<Prescription> _rx = [];
  List<LabOrder> _labs = [];
  List<Sale> _sales = [];
  List<Appointment> _appts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await Db.party(widget.id);
    if (p == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final v = await Db.visits(partyId: p.id);
    final rx = await Db.prescriptions(partyId: p.id);
    final labs = await Db.labOrders(partyId: p.id);
    final sales = await Db.patientSales(p.id!);
    final appts = await Db.patientAppointments(p.id!);
    if (!mounted) return;
    setState(() {
      _p = p;
      _visits = v;
      _rx = rx;
      _labs = labs;
      _sales = sales;
      _appts = appts;
    });
  }

  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _pay() async {
    final p = _p!;
    final amount = TextEditingController(text: p.balance > 0 ? app.number(p.balance) : '');
    final note = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('receive_payment')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          NumField(controller: amount, label: tr('amount'), autofocus: true),
          const SizedBox(height: 12),
          TextField(controller: note, decoration: InputDecoration(labelText: tr('note'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(amount.text)), child: Text(tr('save'))),
        ],
      ),
    );
    if (v == null || v == 0) return;
    await Db.addPayment(p.id!, v, note.text.trim());
    _load();
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    final ok = await Db.deleteParty(widget.id);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      toast(context, tr('cannot_delete_patient'));
    }
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) => ActionChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        onPressed: onTap,
      );

  Widget _overview(Party p) {
    final cs = Theme.of(context).colorScheme;
    final bal = p.balance;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: p.gender == 'F' ? Colors.pink.shade50 : cs.primaryContainer,
              child: Icon(p.gender == 'F' ? Icons.face_3_rounded : Icons.face_rounded, size: 32),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                Text(patientLine(p)),
                if ((p.nationalId ?? '').isNotEmpty) Text('${tr('national_id')}: ${p.nationalId}'),
                if (p.blood != null) Text('${tr('blood_group')}: ${p.blood}'),
                if (p.insurerName != null)
                  Text('${tr('insurer')}: ${p.insurerName}'
                      '${(p.memberId ?? '').isEmpty ? '' : '  ·  ${p.memberId}'}'
                      '${p.insuranceExpiry == null ? '' : '  ·  ${tr('expires')} ${app.date(p.insuranceExpiry!)}'}'),
              ]),
            ),
            if ((p.phone ?? '').isNotEmpty)
              IconButton(
                tooltip: tr('call'),
                icon: const Icon(Icons.call_rounded),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: p.phone)),
              ),
          ]),
        ),
      ),
      if ((p.allergies ?? '').isNotEmpty)
        Card(
          color: cs.errorContainer,
          child: ListTile(
            leading: Icon(Icons.warning_amber_rounded, color: cs.error),
            title: Text(tr('allergies'), style: TextStyle(color: cs.error, fontWeight: FontWeight.bold)),
            subtitle: Text(p.allergies!),
          ),
        ),
      if ((p.chronic ?? '').isNotEmpty)
        Card(
          child: ListTile(
            leading: const Icon(Icons.monitor_heart_rounded),
            title: Text(tr('chronic')),
            subtitle: Text(p.chronic!),
          ),
        ),
      if (p.insuranceExpiry != null && p.insuranceExpiry!.isBefore(DateTime.now()))
        Card(
          color: Colors.orange.shade50,
          child: ListTile(leading: const Icon(Icons.event_busy_rounded), title: Text(tr('insurance_expired'))),
        ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _action(Icons.note_add_rounded, tr('new_visit'), () => _go(VisitScreen(patient: p))),
        _action(Icons.event_available_rounded, tr('book_appointment'),
            () => _go(AppointmentForm(day: DateTime.now(), patient: p))),
        _action(Icons.format_list_numbered_rounded, tr('add_to_queue'), () async {
          await addToQueue(context, p);
          _load();
        }),
        _action(Icons.receipt_long_rounded, tr('new_invoice'), () => _go(SellScreen(customer: p))),
        _action(Icons.medication_rounded, tr('new_prescription'), () => _go(PrescriptionScreen(patient: p))),
        _action(Icons.biotech_rounded, tr('order_tests'), () => _go(LabOrderForm(patient: p))),
      ]),
      const SizedBox(height: 12),
      Card(
        color: bal.abs() < 0.005 ? null : (bal > 0 ? cs.errorContainer : Colors.green.shade100),
        child: ListTile(
          leading: const Icon(Icons.account_balance_wallet_rounded),
          title: Text(bal.abs() < 0.005 ? tr('settled') : (bal > 0 ? tr('patient_owes') : tr('credit_balance'))),
          trailing: Text(app.money(bal.abs()), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          subtitle: bal > 0.004 ? Text(tr('receive_payment')) : null,
          onTap: _pay,
        ),
      ),
      if ((p.emergency ?? '').isNotEmpty)
        ListTile(leading: const Icon(Icons.contact_phone_rounded), title: Text(tr('emergency_contact')), subtitle: Text(p.emergency!)),
      if ((p.email ?? '').isNotEmpty) ListTile(leading: const Icon(Icons.alternate_email_rounded), title: Text(p.email!)),
      if ((p.address ?? '').isNotEmpty) ListTile(leading: const Icon(Icons.place_rounded), title: Text(p.address!)),
      if ((p.note ?? '').isNotEmpty) ListTile(leading: const Icon(Icons.notes_rounded), title: Text(p.note!)),
    ]);
  }

  Widget _list<T>(List<T> items, Widget Function(T) tile, IconData icon) => items.isEmpty
      ? Empty(icon: icon)
      : ListView.separated(
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => tile(items[i]),
        );

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final cs = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: BlueBar(
          title: Text(p.name),
          actions: [
            IconButton(
              tooltip: tr('edit'),
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => _go(PatientForm(patient: p)),
            ),
            IconButton(tooltip: tr('delete'), icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
          ],
          bottom: TabBar(
            isScrollable: true,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: tr('overview')),
              Tab(text: '${tr('visits')} (${_visits.length})'),
              Tab(text: '${tr('prescriptions')} (${_rx.length})'),
              Tab(text: '${tr('lab_imaging')} (${_labs.length})'),
              Tab(text: '${tr('invoices_short')} (${_sales.length})'),
              Tab(text: '${tr('appointments')} (${_appts.length})'),
            ],
          ),
        ),
        body: TabBarView(children: [
          _overview(p),
          _list<Visit>(
            _visits,
            (v) => ListTile(
              leading: const Icon(Icons.description_rounded),
              title: Text((v.diagnosis ?? '').isEmpty ? (v.complaint ?? tr('visit')) : v.diagnosis!),
              subtitle: Text([app.dateTime(v.date), if (v.staffName != null) v.staffName!].join('  ·  ')),
              trailing: v.saleId == null ? null : Icon(Icons.receipt_long_rounded, color: cs.primary, size: 18),
              onTap: () => _go(VisitScreen(patient: p, visitId: v.id)),
            ),
            Icons.description_rounded,
          ),
          _list<Prescription>(
            _rx,
            (r) => ListTile(
              leading: const Icon(Icons.medication_rounded),
              title: Text(r.items.map((e) => e.drug).join('، ')),
              subtitle: Text([app.date(r.date), if (r.staffName != null) r.staffName!].join('  ·  ')),
              onTap: () => _go(PrescriptionScreen(patient: p, id: r.id)),
            ),
            Icons.medication_rounded,
          ),
          _list<LabOrder>(
            _labs,
            (o) => LabOrderTile(order: o, onChanged: _load, showPatient: false),
            Icons.biotech_rounded,
          ),
          _list<Sale>(
            _sales,
            (s) => ListTile(
              leading: Icon(Icons.receipt_long_rounded, color: s.voided ? cs.outline : null),
              title: Text('${tr('invoice')} #${s.id}  ·  ${app.money(s.total)}',
                  style: TextStyle(decoration: s.voided ? TextDecoration.lineThrough : null)),
              subtitle: Text([
                app.dateTime(s.date),
                if (s.insurance > 0) '${tr('insurance_share')} ${app.money(s.insurance)}',
                if (!s.voided && s.due > 0.004) '${tr('due')} ${app.money(s.due)}',
              ].join('  ·  ')),
              onTap: () => _go(InvoiceScreen(id: s.id!)),
            ),
            Icons.receipt_long_rounded,
          ),
          _list<Appointment>(
            _appts,
            (a) => ListTile(
              leading: const Icon(Icons.event_rounded),
              title: Text('${app.date(a.start)}  ${timeText(a.start)}'),
              subtitle: Text([tr('type_${a.visitType}'), if (a.staffName != null) a.staffName!, tr('st_${a.status}')]
                  .join('  ·  ')),
              onTap: () => _go(AppointmentForm(appointment: a, day: a.start)),
            ),
            Icons.event_rounded,
          ),
        ]),
      ),
    );
  }
}

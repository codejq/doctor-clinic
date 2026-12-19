import 'package:flutter/material.dart';

import '../app_state.dart';
import '../booking.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';
import 'patients.dart';
import 'visit.dart';

/// Today's waiting room: patients check in and get a number, the doctor
/// calls the next one in and starts the visit.
class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  List<Appointment> _all = [];
  List<Staff> _docs = [];
  int? _doctor;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final all = await Db.appointments(day, day.add(const Duration(days: 1)), staffId: _doctor);
    final docs = app.multiDoctor ? await Db.doctors() : <Staff>[];
    if (!mounted) return;
    setState(() {
      _all = all;
      _docs = docs;
      _loaded = true;
    });
  }

  List<Appointment> _where(String status) {
    final l = _all.where((a) => a.status == status).toList();
    if (status != 'booked') l.sort((a, b) => (a.queueNo ?? 0).compareTo(b.queueNo ?? 0));
    return l;
  }

  Future<Party?> _patientOf(Appointment a) async {
    if (a.partyId != null) return Db.party(a.partyId!);
    // A booking made with a name only: register the patient now.
    if (!mounted) return null;
    final p = await Navigator.push<Party>(
      context,
      MaterialPageRoute(builder: (_) => PatientForm(patient: Party(kind: 'C', name: a.name, phone: a.phone, email: a.email))),
    );
    if (p == null) return null;
    a.partyId = p.id;
    await Db.saveAppointment(a);
    return p;
  }

  Future<void> _checkIn(Appointment a) async {
    final n = await Db.checkIn(a);
    if (mounted) toast(context, tr('queue_added').replaceAll('{n}', '$n'));
    _load();
  }

  Future<void> _callIn(Appointment a) async {
    await Db.setAppointment(a.id!, {'status': 'in_room'});
    _load();
  }

  Future<void> _startVisit(Appointment a) async {
    final p = await _patientOf(a);
    if (p == null || !mounted) return;
    if (a.status != 'in_room') await Db.setAppointment(a.id!, {'status': 'in_room'});
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VisitScreen(patient: p, appointment: a)));
    _load();
  }

  Future<void> _walkIn() async {
    final p = await pickPatient(context);
    if (p == null || p.id == null || !mounted) return;
    Staff? doc;
    if (app.multiDoctor) {
      doc = _docs.where((d) => d.id == _doctor).firstOrNull ?? await pickDoctorSheet(context);
      if (doc == null) return;
    }
    if (!mounted) return;
    await addToQueue(context, p, doctor: doc);
    _load();
  }

  Widget _numberBadge(Appointment a, Color color) => CircleAvatar(
        backgroundColor: color,
        foregroundColor: Colors.white,
        child: Text('${a.queueNo ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold)),
      );

  Widget _section(String title, int count) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text('$title ($count)',
            style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
      );

  String _sub(Appointment a) => [
        tr('type_${a.visitType}'),
        if (app.multiDoctor && a.staffName != null) a.staffName!,
        if (a.arrived != null) '${tr('arrived')} ${timeText(a.arrived!)}',
        if (a.arrived == null) timeText(a.start),
      ].join('  ·  ');

  Future<void> _more(Appointment a) async {
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(_sub(a))),
          if (a.partyId != null)
            ListTile(
              leading: const Icon(Icons.folder_shared_rounded),
              title: Text(tr('patient_file')),
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PatientScreen(id: a.partyId!)));
                _load();
              },
            ),
          if (a.status == 'in_room')
            ListTile(
              leading: const Icon(Icons.undo_rounded),
              title: Text(tr('back_to_waiting')),
              onTap: () async {
                Navigator.pop(ctx);
                await Db.setAppointment(a.id!, {'status': 'waiting'});
                _load();
              },
            ),
          ListTile(
            leading: const Icon(Icons.check_circle_rounded),
            title: Text(tr('st_done')),
            onTap: () async {
              Navigator.pop(ctx);
              await Db.setAppointment(a.id!, {'status': 'done'});
              _load();
            },
          ),
          ListTile(
            leading: const Icon(Icons.person_off_rounded),
            title: Text(tr('left_without_visit')),
            onTap: () async {
              Navigator.pop(ctx);
              await Db.setAppointment(a.id!, {'status': 'no_show'});
              _load();
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _where('waiting');
    final inRoom = _where('in_room');
    final booked = _where('booked');
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('queue')),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _walkIn,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('walk_in_patient')),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                if (app.multiDoctor && _docs.length > 1)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Row(children: [
                      for (final d in [null, ..._docs])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(d?.name ?? tr('all_doctors')),
                            selected: _doctor == d?.id,
                            onSelected: (_) {
                              setState(() => _doctor = d?.id);
                              _load();
                            },
                          ),
                        ),
                    ]),
                  ),
                if (inRoom.isNotEmpty || waiting.isNotEmpty)
                  Card(
                    margin: const EdgeInsets.all(12),
                    color: cs.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(children: [
                        Expanded(
                          child: Column(children: [
                            Text(tr('now_serving'), style: TextStyle(color: cs.onPrimaryContainer)),
                            Text(inRoom.isEmpty ? '-' : inRoom.map((a) => a.queueNo).join(', '),
                                style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: cs.primary)),
                          ]),
                        ),
                        Expanded(
                          child: Column(children: [
                            Text(tr('waiting'), style: TextStyle(color: cs.onPrimaryContainer)),
                            Text('${waiting.length}',
                                style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: cs.primary)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                if (inRoom.isNotEmpty) _section(tr('st_in_room'), inRoom.length),
                for (final a in inRoom)
                  ListTile(
                    leading: _numberBadge(a, Colors.green.shade700),
                    title: Text(a.name),
                    subtitle: Text(_sub(a)),
                    onLongPress: () => _more(a),
                    trailing: FilledButton(onPressed: () => _startVisit(a), child: Text(tr('open_visit'))),
                  ),
                _section(tr('waiting'), waiting.length),
                if (waiting.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text(tr('queue_empty'), style: TextStyle(color: cs.outline)),
                  ),
                for (var i = 0; i < waiting.length; i++)
                  ListTile(
                    leading: _numberBadge(waiting[i], i == 0 ? cs.primary : cs.outline),
                    title: Text(waiting[i].name),
                    subtitle: Text(_sub(waiting[i])),
                    onTap: () => _more(waiting[i]),
                    trailing: FilledButton.tonal(onPressed: () => _callIn(waiting[i]), child: Text(tr('call_in'))),
                  ),
                if (booked.isNotEmpty) _section(tr('booked_today'), booked.length),
                for (final a in booked)
                  ListTile(
                    leading: CircleAvatar(child: Text(timeText(a.start), style: const TextStyle(fontSize: 11))),
                    title: Text(a.name),
                    subtitle: Text(_sub(a)),
                    onTap: () => _more(a),
                    trailing: OutlinedButton(onPressed: () => _checkIn(a), child: Text(tr('check_in'))),
                  ),
              ]),
            ),
    );
  }
}

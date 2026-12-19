import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../booking.dart';
import '../db.dart';
import '../models.dart';
import '../send.dart';
import '../widgets.dart';
import '../clinic.dart';
import 'patients.dart';
import 'sell.dart';
import 'staff.dart';
import 'visit.dart';

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Sends the booking confirmation by WhatsApp or email.
Future<void> sendConfirmation(BuildContext context, Appointment a) async {
  final phone = a.phone ?? '';
  final email = a.email ?? '';
  await showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text(tr('send_confirmation'), style: const TextStyle(fontWeight: FontWeight.bold))),
        ListTile(
          leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
          title: Text(tr('whatsapp_chat')),
          subtitle: Text(phone.isEmpty ? tr('no_phone') : phone),
          enabled: phone.isNotEmpty,
          onTap: () {
            Navigator.pop(ctx);
            whatsapp(phone, bookingMessage(a));
          },
        ),
        ListTile(
          leading: const Icon(Icons.alternate_email_rounded),
          title: Text(tr('email_smtp')),
          subtitle: Text(!smtpConfigured ? tr('smtp_not_set') : (email.isEmpty ? tr('no_email') : email)),
          enabled: smtpConfigured,
          onTap: () async {
            Navigator.pop(ctx);
            final to = await askEmail(context, email);
            if (to == null || !context.mounted) return;
            toast(context, tr('sending'));
            try {
              await smtpSend(to: to, subject: bookingSubject(a), body: bookingMessage(a));
              if (context.mounted) toast(context, tr('sent'));
            } catch (e) {
              if (context.mounted) toast(context, '${tr('send_failed')}: $e');
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.schedule_rounded),
          title: Text(tr('later')),
          onTap: () => Navigator.pop(ctx),
        ),
      ]),
    ),
  );
}

/// Opens WhatsApp with the reminder and marks the booking as reminded.
Future<void> sendReminder(BuildContext context, Appointment a) async {
  if ((a.phone ?? '').isEmpty) {
    toast(context, tr('no_phone'));
    return;
  }
  await whatsapp(a.phone!, bookingMessage(a, reminder: true));
  a.reminded = true;
  await Db.setAppointment(a.id!, {'reminded': 1});
}

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  DateTime _day = _dayOf(DateTime.now());
  List<Appointment>? _items;
  int _toRemind = 0;
  List<Staff> _docs = [];
  int? _doctor;

  @override
  void initState() {
    super.initState();
    Db.appointmentsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.appointmentsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.appointments(_day, _day.add(const Duration(days: 1)), staffId: _doctor);
    final docs = app.multiDoctor ? await Db.doctors() : <Staff>[];
    // Tomorrow's bookings not reminded yet, shown when looking at today.
    final tomorrow = _dayOf(DateTime.now()).add(const Duration(days: 1));
    final next = await Db.appointments(tomorrow, tomorrow.add(const Duration(days: 1)));
    if (!mounted) return;
    setState(() {
      _items = items;
      _docs = docs;
      _toRemind = next.where((a) => a.status == 'booked' && !a.reminded && (a.phone ?? '').isNotEmpty).length;
    });
  }

  void _go(DateTime d) {
    setState(() {
      _day = _dayOf(d);
      _items = null;
    });
    _load();
  }

  Future<void> _edit([Appointment? a]) async {
    final saved = await Navigator.push<Appointment>(
      context,
      MaterialPageRoute(builder: (_) => AppointmentForm(appointment: a, day: _day, staffId: _doctor)),
    );
    if (!mounted) return;
    if (saved == null) {
      _load(); // drop unsaved edits shown in the list
      return;
    }
    if (_dayOf(saved.start) != _day) {
      _go(saved.start);
    } else {
      _load();
    }
    if (a == null && mounted) await sendConfirmation(context, saved);
  }

  Future<void> _status(Appointment a, String status) async {
    await Db.setAppointment(a.id!, {'status': status});
    _load();
  }

  Future<void> _actions(Appointment a) async {
    final phone = a.phone ?? '';
    final open = a.open;
    final today = _dayOf(a.start) == _dayOf(DateTime.now());
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        void run(Future<void> Function() f) {
          Navigator.pop(ctx);
          f();
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${app.date(a.start)}  ${timeText(a.start)} - ${timeText(a.end)}'
                    '\n${tr('type_${a.visitType}')}${(a.service ?? '').isEmpty ? '' : '  ·  ${a.service}'}'
                    '${a.staffName == null ? '' : '\n${tr('doctor')}: ${a.staffName}'}'),
                trailing: _StatusChip(a.status),
              ),
              const Divider(height: 1),
              if (a.status == 'booked' && today)
                ListTile(
                  leading: const Icon(Icons.how_to_reg_rounded),
                  title: Text(tr('check_in')),
                  onTap: () => run(() async {
                    final n = await Db.checkIn(a);
                    if (mounted) toast(context, tr('queue_added').replaceAll('{n}', '$n'));
                    _load();
                  }),
                ),
              if (open)
                ListTile(
                  leading: const Icon(Icons.note_add_rounded),
                  title: Text(tr('start_visit')),
                  onTap: () => run(() => _startVisit(a)),
                ),
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded),
                title: Text(tr('new_invoice')),
                onTap: () => run(() => _startSale(a)),
              ),
              if (a.partyId != null)
                ListTile(
                  leading: const Icon(Icons.folder_shared_rounded),
                  title: Text(tr('patient_file')),
                  onTap: () => run(() async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => PatientScreen(id: a.partyId!)));
                    _load();
                  }),
                ),
              ListTile(
                leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                title: Text(tr('send_reminder')),
                subtitle: a.reminded ? Text(tr('reminded')) : null,
                enabled: open && phone.isNotEmpty,
                onTap: () => run(() async {
                  await sendReminder(context, a);
                  _load();
                }),
              ),
              ListTile(
                leading: const Icon(Icons.mark_email_read_rounded),
                title: Text(tr('send_confirmation')),
                enabled: open,
                onTap: () => run(() => sendConfirmation(context, a)),
              ),
              if (phone.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.call_rounded),
                  title: Text(tr('call')),
                  subtitle: Text(phone),
                  onTap: () => run(() => launchUrl(Uri(scheme: 'tel', path: phone))),
                ),
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: Text(tr('edit')),
                onTap: () => run(() => _edit(a)),
              ),
              for (final st in Appointment.statuses)
                if (st != a.status)
                  ListTile(
                    leading: Icon(_StatusChip.icons[st]),
                    title: Text(tr('st_$st')),
                    onTap: () => run(() => _status(a, st)),
                  ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(tr('delete')),
                onTap: () => run(() async {
                  if (!await confirm(context, '${tr('delete')}?')) return;
                  await Db.deleteAppointment(a.id!);
                  _load();
                }),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// The booking's patient; one booked by name only is registered first.
  Future<Party?> _patient(Appointment a) async {
    if (a.partyId != null) return Db.party(a.partyId!);
    final p = await Navigator.push<Party>(
      context,
      MaterialPageRoute(
          builder: (_) => PatientForm(patient: Party(kind: 'C', name: a.name, phone: a.phone, email: a.email))),
    );
    if (p == null) return null;
    a.partyId = p.id;
    await Db.saveAppointment(a);
    return p;
  }

  Future<void> _startVisit(Appointment a) async {
    final p = await _patient(a);
    if (p == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VisitScreen(patient: p, appointment: a)));
    _load();
  }

  /// Opens a new invoice for the appointment's patient and doctor.
  Future<void> _startSale(Appointment a) async {
    final customer = await _patient(a);
    final staff = await Db.staffMember(a.staffId);
    if (!mounted) return;
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => SellScreen(customer: customer, staff: staff, consultation: true)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    final today = _dayOf(DateTime.now());
    final loc = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('appointments')),
        actions: [
          IconButton(
            tooltip: tr('staff'),
            icon: const Icon(Icons.medical_services_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.event_available_rounded),
        label: Text(tr('new_appointment')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(children: [
            IconButton(
              icon: Icon(app.rtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded),
              onPressed: () => _go(_day.subtract(const Duration(days: 1))),
            ),
            Expanded(
              child: TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                  );
                  if (d != null) _go(d);
                },
                child: Text(loc.formatFullDate(_day),
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            IconButton(
              icon: Icon(app.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
              onPressed: () => _go(_day.add(const Duration(days: 1))),
            ),
            if (_day != today) TextButton(onPressed: () => _go(today), child: Text(tr('today'))),
          ]),
        ),
        if (app.multiDoctor && _docs.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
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
        if (_toRemind > 0 && _day == today)
          Card(
            color: cs.tertiaryContainer,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              leading: const Icon(Icons.notifications_active_rounded),
              title: Text(tr('remind_due').replaceAll('{n}', '$_toRemind')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _go(today.add(const Duration(days: 1))),
            ),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.event_busy_rounded, message: tr('no_appointments'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final a = items[i];
                          final off = a.status == 'cancelled' || a.status == 'no_show';
                          return ListTile(
                            onTap: () => _actions(a),
                            leading: SizedBox(
                              width: 56,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(timeText(a.start),
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: cs.primary)),
                                Text('${a.minutes} ${tr('minutes')}', style: TextStyle(fontSize: 11, color: cs.outline)),
                                ]),
                              ),
                            ),
                            title: Text(a.name,
                                style: TextStyle(decoration: off ? TextDecoration.lineThrough : null)),
                            subtitle: Text([
                              tr('type_${a.visitType}'),
                              if ((a.service ?? '').isNotEmpty) a.service!,
                              if (app.multiDoctor && a.staffName != null) a.staffName!,
                              if (a.status != 'booked') tr('st_${a.status}'),
                              if (a.queueNo != null) '#${a.queueNo}',
                            ].join('  ·  ')),
                            trailing: a.status == 'booked' && (a.phone ?? '').isNotEmpty
                                ? IconButton(
                                    tooltip: tr('send_reminder'),
                                    icon: Icon(a.reminded ? Icons.mark_chat_read_rounded : Icons.chat_rounded,
                                        color: const Color(0xFF25D366)),
                                    onPressed: () async {
                                      await sendReminder(context, a);
                                      _load();
                                    },
                                  )
                                : _StatusChip(a.status),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);
  final String status;

  static const icons = {
    'booked': Icons.event_rounded,
    'waiting': Icons.hourglass_top_rounded,
    'in_room': Icons.meeting_room_rounded,
    'done': Icons.check_circle_rounded,
    'cancelled': Icons.cancel_rounded,
    'no_show': Icons.person_off_rounded,
  };
  static const colors = {
    'booked': Color(0xFF1565C0),
    'waiting': Color(0xFF7B1FA2),
    'in_room': Color(0xFF00897B),
    'done': Color(0xFF2E7D32),
    'cancelled': Color(0xFF757575),
    'no_show': Color(0xFFEF6C00),
  };

  @override
  Widget build(BuildContext context) =>
      Tooltip(message: tr('st_$status'), child: Icon(icons[status], color: colors[status]));
}

/// New or edited appointment. Returns the saved appointment.
class AppointmentForm extends StatefulWidget {
  const AppointmentForm({super.key, this.appointment, required this.day, this.patient, this.staffId, this.visitType});
  final Appointment? appointment;
  final DateTime day;

  /// For a new booking: the patient, doctor and kind of visit to start with.
  final Party? patient;
  final int? staffId;
  final String? visitType;

  @override
  State<AppointmentForm> createState() => _AppointmentFormState();
}

class _AppointmentFormState extends State<AppointmentForm> {
  late final Appointment a;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _service = TextEditingController();
  final _note = TextEditingController();
  List<Staff> _staff = [];
  List<String> _services = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // A new booking starts at the next half hour of the chosen day.
    final base = widget.day == _dayOf(now)
        ? DateTime(now.year, now.month, now.day, now.hour, now.minute < 30 ? 30 : 60)
        : DateTime(widget.day.year, widget.day.month, widget.day.day, 10);
    a = widget.appointment ??
        Appointment(
          start: base,
          minutes: app.defaultDuration,
          name: widget.patient?.name ?? '',
          partyId: widget.patient?.id,
          phone: widget.patient?.phone,
          email: widget.patient?.email,
          staffId: widget.staffId,
          visitType: widget.visitType ?? 'new',
        );
    _name.text = a.name;
    _phone.text = a.phone ?? '';
    _email.text = a.email ?? '';
    _service.text = a.service ?? '';
    _note.text = a.note ?? '';
    _loadLists();
  }

  Future<void> _loadLists() async {
    final staff = await Db.doctors();
    final products = await Db.products();
    if (!mounted) return;
    setState(() {
      _staff = staff;
      // One doctor, or none chosen yet: the clinic's doctor.
      if (a.staffId == null && staff.isNotEmpty) {
        a.staffId = (staff.where((s) => s.id == app.doctorId).firstOrNull ?? staff.first).id;
      }
      _services = [for (final p in products) p.name];
      // A booking's staff member may have left: keep them in the list.
      if (a.staffId != null && !staff.any((s) => s.id == a.staffId)) {
        _staff.add(Staff(id: a.staffId, name: a.staffName ?? '#${a.staffId}'));
      }
    });
  }

  Future<void> _pickCustomer() async {
    final p = await pickPatient(context);
    if (p == null) return;
    setState(() {
      a.partyId = p.id;
      if (p.id != null) {
        _name.text = p.name;
        _phone.text = p.phone ?? '';
        _email.text = p.email ?? '';
      }
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: a.start,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (d != null) setState(() => a.start = DateTime(d.year, d.month, d.day, a.start.hour, a.start.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(a.start));
    if (t != null) setState(() => a.start = DateTime(a.start.year, a.start.month, a.start.day, t.hour, t.minute));
  }

  String? _opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, tr('patient_name'));
      return;
    }
    a
      ..name = _name.text.trim()
      ..phone = _opt(_phone)
      ..email = _opt(_email)
      ..service = _opt(_service)
      ..note = _opt(_note)
      ..staffName = _staff.where((s) => s.id == a.staffId).firstOrNull?.name;
    final clash = await Db.clash(a);
    if (!mounted) return;
    if (clash != null && !await confirm(context, tr('staff_busy').replaceAll('{staff}', a.staffName ?? ''))) return;
    final doc = _staff.where((s) => s.id == a.staffId).firstOrNull;
    if (doc != null && !withinHours(doc, a.start, a.minutes)) {
      final hours = '${doc.from} - ${doc.to}';
      if (!mounted || !await confirm(context, tr('outside_hours').replaceAll('{staff}', doc.name).replaceAll('{hours}', hours))) {
        return;
      }
    }
    if (!mounted) return;
    setState(() => _saving = true);
    await Db.saveAppointment(a);
    if (mounted) Navigator.pop(context, a);
  }

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final durations = {15, 20, 30, 45, 60, 90, 120, 180, 240, a.minutes}.toList()..sort();
    return Scaffold(
      appBar: BlueBar(title: Text(widget.appointment == null ? tr('new_appointment') : tr('appointment'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        OutlinedButton.icon(
          onPressed: _pickCustomer,
          icon: const Icon(Icons.person_search_rounded),
          label: Text(tr('choose_patient')),
        ),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: InputDecoration(labelText: tr('patient_name'))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('phone'), prefixIcon: const Icon(Icons.phone_rounded)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: tr('email'), prefixIcon: const Icon(Icons.alternate_email_rounded)),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_rounded),
              label: Text(loc.formatMediumDate(a.start)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule_rounded),
              label: Text(timeText(a.start)),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: a.minutes,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('duration'), prefixIcon: const Icon(Icons.timelapse_rounded)),
          items: [for (final m in durations) DropdownMenuItem(value: m, child: Text('$m ${tr('minutes')}'))],
          onChanged: (v) => setState(() => a.minutes = v ?? a.minutes),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: a.visitType,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('visit_type'), prefixIcon: const Icon(Icons.category_rounded)),
          items: [for (final t in Appointment.types) DropdownMenuItem(value: t, child: Text(tr('type_$t')))],
          onChanged: (v) => setState(() => a.visitType = v ?? a.visitType),
        ),
        const SizedBox(height: 12),
        DropdownMenu<String>(
          controller: _service,
          expandedInsets: EdgeInsets.zero,
          enableFilter: true,
          requestFocusOnTap: true,
          label: Text(tr('service_name')),
          leadingIcon: const Icon(Icons.medical_information_rounded),
          dropdownMenuEntries: [for (final s in _services) DropdownMenuEntry(value: s, label: s)],
        ),
        const SizedBox(height: 12),
        if (app.multiDoctor)
          DropdownButtonFormField<int?>(
            key: ValueKey('${_staff.length}-${a.staffId}'),
            isExpanded: true,
            initialValue: _staff.any((s) => s.id == a.staffId) ? a.staffId : null,
            decoration: InputDecoration(labelText: tr('doctor'), prefixIcon: const Icon(Icons.medical_services_rounded)),
            items: [
              DropdownMenuItem<int?>(value: null, child: Text(tr('no_doctor'))),
              for (final s in _staff)
                DropdownMenuItem<int?>(
                    value: s.id,
                    child: Text('${s.name}${(s.specialty ?? '').isEmpty ? '' : '  ·  ${s.specialty}'}  (${s.from}-${s.to})')),
            ],
            onChanged: (v) => setState(() => a.staffId = v),
          ),
        if (_staff.isEmpty)
          TextButton.icon(
            onPressed: () async {
              if (await editStaff(context, Staff(name: '')) != null) _loadLists();
            },
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: Text(tr('add_doctor')),
          ),
        const SizedBox(height: 12),
        TextField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.event_available_rounded),
          label: Text(tr('save')),
        ),
      ]),
    );
  }
}

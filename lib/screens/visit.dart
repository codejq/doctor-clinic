import 'package:flutter/material.dart';

import '../app_state.dart';
import '../clinic.dart';
import '../db.dart';
import '../models.dart';
import '../print_clinic.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'invoices.dart';
import 'labs.dart';
import 'patients.dart';
import 'pickers.dart';
import 'prescriptions.dart';
import 'sell.dart';

/// A consultation: vital signs, notes, diagnosis, prescription and tests,
/// then printing and billing. New when [visitId] is null.
class VisitScreen extends StatefulWidget {
  const VisitScreen({super.key, required this.patient, this.visitId, this.appointment});
  final Party patient;
  final int? visitId;

  /// The booking (or queue entry) this visit comes from.
  final Appointment? appointment;

  @override
  State<VisitScreen> createState() => _VisitScreenState();
}

class _VisitScreenState extends State<VisitScreen> {
  Visit? _v;
  Prescription? _rx;
  List<LabOrder> _labs = [];
  Party get p => widget.patient;
  final _text = <String, TextEditingController>{
    for (final k in ['complaint', 'history', 'exam', 'diagnosis', 'icd', 'plan']) k: TextEditingController(),
  };
  final _vitals = {for (final k in Visit.vitalKeys) k: TextEditingController()};
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Visit v;
    Prescription? rx;
    var labs = <LabOrder>[];
    if (widget.visitId != null) {
      v = (await Db.visit(widget.visitId!))!;
      rx = await Db.visitPrescription(v.id!);
      labs = await Db.labOrders(visitId: v.id);
    } else {
      final a = widget.appointment;
      final doc = a?.staffId != null ? await Db.staffMember(a!.staffId) : await defaultDoctor();
      v = Visit(
        date: DateTime.now(),
        partyId: p.id!,
        partyName: p.name,
        staffId: doc?.id,
        staffName: doc?.name,
        appointmentId: a?.id,
      );
      // Height rarely changes: start from the last one taken.
      final last = await Db.lastVisit(p.id!);
      if (last?.height != null) v.height = last!.height;
    }
    rx ??= Prescription(date: v.date, partyId: p.id!, partyName: p.name, staffId: v.staffId, staffName: v.staffName);
    if (!mounted) return;
    setState(() {
      _v = v;
      _rx = rx;
      _labs = labs;
      _text['complaint']!.text = v.complaint ?? '';
      _text['history']!.text = v.history ?? '';
      _text['exam']!.text = v.exam ?? '';
      _text['diagnosis']!.text = v.diagnosis ?? '';
      _text['icd']!.text = v.icd ?? '';
      _text['plan']!.text = v.plan ?? '';
      for (final k in Visit.vitalKeys) {
        final x = v.vital(k);
        _vitals[k]!.text = x == null ? '' : app.number(x);
      }
    });
  }

  void _collect() {
    final v = _v!;
    v
      ..complaint = _text['complaint']!.text
      ..history = _text['history']!.text
      ..exam = _text['exam']!.text
      ..diagnosis = _text['diagnosis']!.text
      ..icd = _text['icd']!.text
      ..plan = _text['plan']!.text;
    for (final k in Visit.vitalKeys) {
      v.setVital(k, parseNum(_vitals[k]!.text));
    }
  }

  /// Saves the visit, its prescription and new tests. Returns false if not saved.
  Future<bool> _save({bool quiet = false}) async {
    if (_saving) return false;
    setState(() => _saving = true);
    _collect();
    final v = _v!;
    await Db.saveVisit(v);
    final rx = _rx!;
    rx
      ..visitId = v.id
      ..staffId = v.staffId
      ..staffName = v.staffName
      ..diagnosis = v.diagnosis
      ..date = rx.id == null ? v.date : rx.date;
    if (rx.items.isNotEmpty) {
      await Db.savePrescription(rx);
    } else if (rx.id != null) {
      await Db.deletePrescription(rx.id!);
      rx.id = null;
    }
    _dirty = false;
    if (mounted) {
      setState(() => _saving = false);
      if (!quiet) toast(context, tr('saved'));
    }
    return true;
  }

  Future<void> _orderTests() async {
    if (!await _save(quiet: true) || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LabOrderForm(patient: p, visitId: _v!.id, staffId: _v!.staffId, diagnosis: _v!.diagnosis),
      ),
    );
    final labs = await Db.labOrders(visitId: _v!.id);
    if (mounted) setState(() => _labs = labs);
  }

  Future<void> _print(String what) async {
    if (!await _save(quiet: true) || !mounted) return;
    final v = _v!;
    switch (what) {
      case 'rx':
        if (_rx!.items.isEmpty) {
          toast(context, tr('no_medicines'));
          return;
        }
        final saved = await Db.prescription(_rx!.id!);
        if (saved != null && mounted) await prescriptionActions(context, saved);
      case 'report':
        await printPdf(await medicalReportPdf(v), 'medical-report-${v.id}', title: tr('medical_report'));
      case 'labs':
        if (_labs.isEmpty) {
          toast(context, tr('no_tests'));
          return;
        }
        await printPdf(await labRequestPdf(_labs, diagnosis: v.diagnosis), 'lab-request-${v.id}', title: tr('lab_request'));
    }
  }

  Future<void> _bill() async {
    if (!await _save(quiet: true) || !mounted) return;
    final v = _v!;
    if (v.saleId != null) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: v.saleId!)));
      return;
    }
    final doc = await Db.staffMember(v.staffId);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SellScreen(customer: p, staff: doc, visitId: v.id, consultation: true)),
    );
    final again = await Db.visit(v.id!);
    if (mounted && again != null) setState(() => v.saleId = again.saleId);
  }

  Future<void> _followUp() async {
    if (!await _save(quiet: true) || !mounted) return;
    final v = _v!;
    final day = v.followUp ?? DateTime.now().add(const Duration(days: 7));
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AppointmentForm(day: day, patient: p, staffId: v.staffId, visitType: 'followup'),
      ),
    );
  }

  Widget _card(String title, IconData icon, List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );

  Widget _field(String key, {int lines = 2, String? label}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _text[key],
          minLines: 1,
          maxLines: lines,
          onChanged: (_) => _dirty = true,
          decoration: InputDecoration(labelText: label ?? tr(key), alignLabelWithHint: true),
        ),
      );

  Widget _vital(String k) => SizedBox(
        width: 120,
        child: TextField(
          controller: _vitals[k],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() => _dirty = true),
          decoration: InputDecoration(labelText: tr('v_$k'), suffixText: tr('u_$k')),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = _v;
    if (v == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final cs = Theme.of(context).colorScheme;
    final b = bmi(parseNum(_vitals['weight']!.text), parseNum(_vitals['height']!.text));
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirm(context, tr('save_changes'))) await _save(quiet: true);
        _dirty = false;
        if (context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: BlueBar(
          title: Text(p.name),
          actions: [
            PopupMenuButton<String>(
              tooltip: tr('print'),
              icon: const Icon(Icons.print_rounded),
              onSelected: _print,
              itemBuilder: (_) => [
                PopupMenuItem(value: 'rx', child: Text(tr('prescription'))),
                PopupMenuItem(value: 'report', child: Text(tr('medical_report'))),
                PopupMenuItem(value: 'labs', child: Text(tr('lab_request'))),
              ],
            ),
            IconButton(
              tooltip: tr('save'),
              icon: const Icon(Icons.save_rounded),
              onPressed: _saving ? null : () => _save(),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(patientLine(p)),
              subtitle: Text([
                app.dateTime(v.date),
                if ((p.chronic ?? '').isNotEmpty) '${tr('chronic')}: ${p.chronic}',
                if (p.insurerName != null) '${tr('insurer')}: ${p.insurerName}',
              ].join('\n')),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PatientScreen(id: p.id!))),
            ),
          ),
          if ((p.allergies ?? '').isNotEmpty)
            Card(
              color: cs.errorContainer,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: Icon(Icons.warning_amber_rounded, color: cs.error),
                title: Text('${tr('allergies')}: ${p.allergies}',
                    style: TextStyle(color: cs.error, fontWeight: FontWeight.bold)),
              ),
            ),
          DoctorField(
            value: v.staffId,
            onChanged: (d) => setState(() {
              v.staffId = d?.id;
              v.staffName = d?.name;
              _dirty = true;
            }),
          ),
          _card(tr('vitals'), Icons.monitor_heart_rounded, [
            Wrap(spacing: 8, runSpacing: 10, children: [
              for (final k in Visit.vitalKeys) _vital(k),
              if (b != null)
                Chip(avatar: const Icon(Icons.scale_rounded, size: 18), label: Text('BMI $b')),
            ]),
          ]),
          _card(tr('consultation'), Icons.edit_note_rounded, [
            _field('complaint'),
            _field('history', lines: 4),
            _field('exam', lines: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: _field('diagnosis')),
              const SizedBox(width: 8),
              Expanded(flex: 1, child: _field('icd', lines: 1)),
            ]),
            _field('plan', lines: 4),
            DateField(
              label: tr('follow_up'),
              value: v.followUp,
              first: DateTime.now().subtract(const Duration(days: 1)),
              onChanged: (d) => setState(() {
                v.followUp = d;
                _dirty = true;
              }),
            ),
          ]),
          _card(tr('prescription'), Icons.medication_rounded, [
            RxItemsEditor(
              items: _rx!.items,
              partyId: p.id,
              onChanged: () => setState(() => _dirty = true),
            ),
          ]),
          _card(tr('lab_imaging'), Icons.biotech_rounded, [
            for (final o in _labs)
              LabOrderTile(
                order: o,
                showPatient: false,
                onChanged: () async {
                  final labs = await Db.labOrders(visitId: v.id);
                  if (mounted) setState(() => _labs = labs);
                },
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _orderTests,
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('order_tests')),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    if (await _save() && context.mounted) Navigator.pop(context, true);
                  },
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('save_visit')),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _bill,
                icon: const Icon(Icons.receipt_long_rounded),
                label: Text(tr(v.saleId == null ? 'bill_visit' : 'open_invoice')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _followUp,
                icon: const Icon(Icons.event_repeat_rounded),
                label: Text(tr('book_follow_up')),
              ),
            ),
          ]),
          if (v.id != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                if (!await confirm(context, tr('delete_visit_confirm'))) return;
                await Db.deleteVisit(v.id!);
                _dirty = false;
                if (context.mounted) Navigator.pop(context, true);
              },
              icon: Icon(Icons.delete_outline_rounded, color: cs.error),
              label: Text(tr('delete_visit'), style: TextStyle(color: cs.error)),
            ),
          ],
        ]),
      ),
    );
  }
}

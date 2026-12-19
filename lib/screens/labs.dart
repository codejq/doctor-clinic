import 'package:flutter/material.dart';

import '../app_state.dart';
import '../clinic.dart';
import '../db.dart';
import '../models.dart';
import '../print_clinic.dart';
import '../widgets.dart';
import 'patients.dart';
import 'pickers.dart';

/// Tests most clinics order; the clinic's own most used come first.
const commonLabs = [
  'CBC', 'FBS', 'RBS', 'HbA1c', 'Lipid profile', 'LFT', 'Urea & Creatinine', 'Electrolytes', 'TSH', 'Free T4',
  'Urine analysis', 'Stool analysis', 'CRP', 'ESR', 'Vitamin D', 'Vitamin B12', 'Ferritin', 'Iron profile',
  'PT / INR', 'Beta hCG', 'Uric acid', 'H. pylori', 'Urine culture', 'Throat swab',
];
const commonImaging = [
  'Chest X-ray', 'Abdominal ultrasound', 'Pelvic ultrasound', 'Thyroid ultrasound', 'Obstetric ultrasound',
  'X-ray knee', 'X-ray lumbar spine', 'CT brain', 'MRI lumbar spine', 'MRI knee', 'Echocardiogram', 'Mammogram',
];

/// Order lab tests or imaging for a patient, optionally from a visit.
/// Returns the saved orders.
class LabOrderForm extends StatefulWidget {
  const LabOrderForm({super.key, required this.patient, this.visitId, this.staffId, this.diagnosis});
  final Party patient;
  final int? visitId;
  final int? staffId;
  final String? diagnosis;

  @override
  State<LabOrderForm> createState() => _LabOrderFormState();
}

class _LabOrderFormState extends State<LabOrderForm> {
  String _kind = 'lab';
  final _name = TextEditingController();
  final _chosen = <(String, String)>[];
  List<String> _used = [];
  Staff? _doctor;

  @override
  void initState() {
    super.initState();
    _loadNames();
    (widget.staffId != null ? Db.staffMember(widget.staffId) : defaultDoctor()).then((d) {
      if (mounted) setState(() => _doctor = d);
    });
  }

  Future<void> _loadNames() async {
    final used = await Db.labNames(_kind);
    if (mounted) setState(() => _used = used);
  }

  List<String> get _suggestions {
    final common = _kind == 'lab' ? commonLabs : commonImaging;
    return [..._used, ...common.where((c) => !_used.contains(c))];
  }

  void _add(String name) {
    final n = name.trim();
    if (n.isEmpty || _chosen.any((c) => c.$1 == _kind && c.$2 == n)) return;
    setState(() {
      _chosen.add((_kind, n));
      _name.clear();
    });
  }

  Future<List<LabOrder>> _save() async {
    if (_name.text.trim().isNotEmpty) _add(_name.text);
    final now = DateTime.now();
    final out = <LabOrder>[];
    for (final c in _chosen) {
      final o = LabOrder(
        date: now,
        partyId: widget.patient.id!,
        partyName: widget.patient.name,
        staffId: _doctor?.id,
        staffName: _doctor?.name,
        visitId: widget.visitId,
        kind: c.$1,
        name: c.$2,
      );
      await Db.saveLabOrder(o);
      out.add(o);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(title: Text(tr('order_tests'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_rounded),
          title: Text(widget.patient.name),
          subtitle: Text(patientLine(widget.patient)),
        ),
        if (widget.staffId == null)
          DoctorField(value: _doctor?.id, onChanged: (d) => setState(() => _doctor = d)),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'lab', label: Text(tr('lab_tests')), icon: const Icon(Icons.biotech_rounded)),
            ButtonSegment(value: 'imaging', label: Text(tr('imaging')), icon: const Icon(Icons.monitor_rounded)),
          ],
          selected: {_kind},
          onSelectionChanged: (s) {
            setState(() => _kind = s.first);
            _loadNames();
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: tr(_kind == 'lab' ? 'test_name' : 'study_name'),
            suffixIcon: IconButton(icon: const Icon(Icons.add_circle_rounded), onPressed: () => _add(_name.text)),
          ),
          onSubmitted: _add,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in _suggestions)
            FilterChip(
              label: Text(s),
              visualDensity: VisualDensity.compact,
              selected: _chosen.any((c) => c.$1 == _kind && c.$2 == s),
              onSelected: (on) => setState(() {
                if (on) {
                  _chosen.add((_kind, s));
                } else {
                  _chosen.removeWhere((c) => c.$1 == _kind && c.$2 == s);
                }
              }),
            ),
        ]),
        const SizedBox(height: 16),
        if (_chosen.isNotEmpty) Text(tr('ordered_list'), style: Theme.of(context).textTheme.titleMedium),
        for (final c in _chosen)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(c.$1 == 'lab' ? Icons.biotech_rounded : Icons.monitor_rounded),
            title: Text(c.$2),
            trailing: IconButton(
              icon: const Icon(Icons.remove_circle_outline_rounded),
              onPressed: () => setState(() => _chosen.remove(c)),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () async {
            final saved = await _save();
            if (!context.mounted) return;
            Navigator.pop(context, saved);
          },
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final saved = await _save();
            if (saved.isEmpty || !context.mounted) return;
            await printPdf(await labRequestPdf(saved, diagnosis: widget.diagnosis), 'lab-request', title: tr('lab_request'));
            if (context.mounted) Navigator.pop(context, saved);
          },
          icon: const Icon(Icons.print_rounded),
          label: Text(tr('save_print_request')),
        ),
      ]),
    );
  }
}

/// Enter or change the result of a test, and mark it done.
Future<bool> editLabResult(BuildContext context, LabOrder o) async {
  final c = TextEditingController(text: o.result ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(o.name),
      content: TextField(
        controller: c,
        autofocus: true,
        minLines: 4,
        maxLines: 10,
        decoration: InputDecoration(labelText: tr('result'), alignLabelWithHint: true),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
      ],
    ),
  );
  if (ok != true) return false;
  o
    ..result = c.text.trim()
    ..status = c.text.trim().isEmpty ? 'ordered' : 'done'
    ..resultDate = c.text.trim().isEmpty ? null : DateTime.now();
  await Db.saveLabOrder(o);
  return true;
}

class LabOrderTile extends StatelessWidget {
  const LabOrderTile({super.key, required this.order, required this.onChanged, this.showPatient = true});
  final LabOrder order;
  final VoidCallback onChanged;
  final bool showPatient;

  Future<void> _actions(BuildContext context) async {
    final o = order;
    await showModalBottomSheet(
      context: context,
      builder: (ctx) {
        void run(Future<void> Function() f) {
          Navigator.pop(ctx);
          f();
        }

        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              title: Text(o.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text([if (showPatient) o.partyName ?? '', app.date(o.date), tr('lab_${o.status}')].join('  ·  ')),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: Text(tr(o.status == 'done' ? 'edit_result' : 'enter_result')),
              onTap: () => run(() async {
                if (await editLabResult(context, o)) onChanged();
              }),
            ),
            ListTile(
              leading: const Icon(Icons.print_rounded),
              title: Text(tr('print_request')),
              onTap: () => run(() async => printPdf(await labRequestPdf([o]), 'lab-request', title: tr('lab_request'))),
            ),
            if (o.status == 'done')
              ListTile(
                leading: const Icon(Icons.description_rounded),
                title: Text(tr('print_result')),
                onTap: () => run(() async => printPdf(await labResultPdf(o), 'lab-result', title: tr(o.kind == 'lab' ? 'lab_result' : 'imaging_result'))),
              ),
            if (showPatient)
              ListTile(
                leading: const Icon(Icons.folder_shared_rounded),
                title: Text(tr('patient_file')),
                onTap: () => run(() async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => PatientScreen(id: o.partyId)));
                  onChanged();
                }),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: Text(tr('delete')),
              onTap: () => run(() async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deleteLabOrder(o.id!);
                onChanged();
              }),
            ),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    final done = o.status == 'done';
    return ListTile(
      leading: Icon(o.kind == 'lab' ? Icons.biotech_rounded : Icons.monitor_rounded,
          color: done ? Colors.green.shade700 : Colors.orange.shade800),
      title: Text(showPatient ? '${o.name}  ·  ${o.partyName ?? ''}' : o.name),
      subtitle: Text(
        [
          app.date(o.date),
          tr('lab_${o.status}'),
          if (o.staffName != null) o.staffName!,
          if (done && (o.result ?? '').isNotEmpty) o.result!.split('\n').first,
        ].join('  ·  '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _actions(context),
    );
  }
}

/// Every lab test and imaging study: waiting for a result, or done.
class LabOrdersScreen extends StatefulWidget {
  const LabOrdersScreen({super.key});

  @override
  State<LabOrdersScreen> createState() => _LabOrdersScreenState();
}

class _LabOrdersScreenState extends State<LabOrdersScreen> {
  List<LabOrder> _open = [], _done = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final open = await Db.labOrders(status: 'ordered');
    final done = await Db.labOrders(status: 'done', limit: 300);
    if (mounted) {
      setState(() {
        _open = open;
        _done = done;
      });
    }
  }

  Widget _list(List<LabOrder> items) => items.isEmpty
      ? const Empty(icon: Icons.biotech_rounded)
      : ListView.separated(
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => LabOrderTile(order: items[i], onChanged: _load),
        );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: BlueBar(
          title: Text(tr('lab_imaging')),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: '${tr('awaiting_result')} (${_open.length})'),
              Tab(text: tr('lab_done')),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final p = await pickPatient(context);
            if (p == null || p.id == null || !context.mounted) return;
            await Navigator.push(context, MaterialPageRoute(builder: (_) => LabOrderForm(patient: p)));
            _load();
          },
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('order_tests')),
        ),
        body: TabBarView(children: [_list(_open), _list(_done)]),
      ),
    );
  }
}

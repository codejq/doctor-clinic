import 'package:flutter/material.dart';

import '../app_state.dart';
import '../clinic.dart';
import '../db.dart';
import '../models.dart';
import '../print_clinic.dart';
import '../send.dart';
import '../widgets.dart';
import 'drugs.dart';
import 'patients.dart';
import 'pickers.dart';

/// A word in the language prescriptions are printed in.
String pt(String key) => app.tIn(app.printLang, key);

const _durations = [3, 5, 7, 10, 14, 30];
const _instructions = ['instr_after_meals', 'instr_before_meals', 'instr_with_food', 'instr_empty_stomach', 'instr_bedtime', 'instr_shake'];

/// Add or change one medicine. Returns null when cancelled.
Future<RxItem?> editRxItem(BuildContext context, [RxItem? item]) {
  return Navigator.push<RxItem>(context, MaterialPageRoute(builder: (_) => _RxItemForm(item: item)));
}

class _RxItemForm extends StatefulWidget {
  const _RxItemForm({this.item});
  final RxItem? item;

  @override
  State<_RxItemForm> createState() => _RxItemFormState();
}

class _RxItemFormState extends State<_RxItemForm> {
  late final _drug = TextEditingController(text: widget.item?.drug ?? '');
  late final _dose = TextEditingController(text: widget.item?.dose ?? '');
  late final _freq = TextEditingController(text: widget.item?.frequency ?? '');
  late final _dur = TextEditingController(text: widget.item?.duration ?? '');
  late final _route = TextEditingController(text: widget.item?.route ?? '');
  late final _instr = TextEditingController(text: widget.item?.instructions ?? '');
  final _drugFocus = FocusNode();
  List<Drug> _drugs = [];

  @override
  void initState() {
    super.initState();
    Db.drugs().then((d) {
      if (mounted) setState(() => _drugs = d);
    });
  }

  void _useDrug(Drug d) {
    setState(() {
      _drug.text = [d.name, if ((d.form ?? '').isNotEmpty) d.form!].join(' ');
      if ((d.dose ?? '').isNotEmpty) _dose.text = d.dose!;
      if ((d.frequency ?? '').isNotEmpty) _freq.text = d.frequency!;
      if ((d.duration ?? '').isNotEmpty) _dur.text = d.duration!;
      if ((d.route ?? '').isNotEmpty) _route.text = d.route!;
      if ((d.instructions ?? '').isNotEmpty) _instr.text = d.instructions!;
    });
  }

  Widget _chips(List<String> values, TextEditingController c, {bool append = false}) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final v in values)
            ActionChip(
              label: Text(v),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                c.text = append && c.text.trim().isNotEmpty && !c.text.contains(v) ? '${c.text.trim()}، $v' : v;
              }),
            ),
        ]),
      );

  void _save() {
    if (_drug.text.trim().isEmpty) {
      toast(context, tr('medicine_required'));
      return;
    }
    String? o(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.pop(
      context,
      RxItem(drug: _drug.text.trim(), dose: o(_dose), frequency: o(_freq), duration: o(_dur), route: o(_route), instructions: o(_instr)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(
        title: Text(widget.item == null ? tr('add_medicine') : widget.item!.drug),
        actions: [IconButton(onPressed: _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Autocomplete<Drug>(
          textEditingController: _drug,
          focusNode: _drugFocus,
          displayStringForOption: (d) => d.name,
          optionsBuilder: (v) {
            final q = v.text.trim().toLowerCase();
            if (q.isEmpty) return _drugs.take(30);
            return _drugs.where((d) => d.name.toLowerCase().contains(q)).take(30);
          },
          onSelected: _useDrug,
          fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
            controller: controller,
            focusNode: focus,
            autofocus: widget.item == null,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: tr('medicine'),
              prefixIcon: const Icon(Icons.medication_rounded),
              suffixIcon: IconButton(
                tooltip: tr('drug_list'),
                icon: const Icon(Icons.list_alt_rounded),
                onPressed: () async {
                  final d =
                      await Navigator.push<Drug>(context, MaterialPageRoute(builder: (_) => const DrugsScreen(pick: true)));
                  if (d != null) _useDrug(d);
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _dose, decoration: InputDecoration(labelText: tr('dose'), hintText: pt('dose_hint'))),
        const SizedBox(height: 12),
        TextField(controller: _freq, decoration: InputDecoration(labelText: tr('frequency'))),
        _chips([for (final f in frequencies) pt(f)], _freq),
        TextField(controller: _dur, decoration: InputDecoration(labelText: tr('rx_duration'))),
        _chips([for (final d in _durations) d == 30 ? pt('one_month') : '$d ${pt('days')}'], _dur),
        TextField(controller: _route, decoration: InputDecoration(labelText: tr('route'))),
        _chips([for (final r in routes) pt(r)], _route),
        TextField(controller: _instr, maxLines: 2, decoration: InputDecoration(labelText: tr('instructions'))),
        _chips([for (final i in _instructions) pt(i)], _instr, append: true),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save')),
        ),
      ]),
    );
  }
}

/// The medicines of a prescription with add, edit, reorder and remove.
class RxItemsEditor extends StatefulWidget {
  const RxItemsEditor({super.key, required this.items, required this.onChanged, this.partyId});
  final List<RxItem> items;
  final VoidCallback onChanged;

  /// To repeat the patient's last prescription.
  final int? partyId;

  @override
  State<RxItemsEditor> createState() => _RxItemsEditorState();
}

class _RxItemsEditorState extends State<RxItemsEditor> {
  List<RxItem> get items => widget.items;

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  Future<void> _repeatLast() async {
    final last = await Db.prescriptions(partyId: widget.partyId, limit: 1);
    if (!mounted) return;
    if (last.isEmpty) {
      toast(context, tr('no_last_rx'));
      return;
    }
    items.addAll(last.first.items.map((e) => e.copy()));
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(tr('no_medicines'), style: TextStyle(color: cs.outline)),
        ),
      for (var i = 0; i < items.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
          title: Text(items[i].drug, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text([items[i].dose, items[i].frequency, items[i].duration, items[i].route, items[i].instructions]
              .where((e) => (e ?? '').isNotEmpty)
              .join('  ·  ')),
          onTap: () async {
            final it = await editRxItem(context, items[i]);
            if (it != null) {
              items[i] = it;
              _changed();
            }
          },
          trailing: IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: () {
              items.removeAt(i);
              _changed();
            },
          ),
        ),
      Wrap(spacing: 8, children: [
        FilledButton.tonalIcon(
          onPressed: () async {
            final it = await editRxItem(context);
            if (it != null) {
              items.add(it);
              _changed();
            }
          },
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('add_medicine')),
        ),
        if (widget.partyId != null)
          TextButton.icon(
            onPressed: _repeatLast,
            icon: const Icon(Icons.replay_rounded),
            label: Text(tr('repeat_last_rx')),
          ),
      ]),
    ]);
  }
}

/// Print, share or send a prescription.
Future<void> prescriptionActions(BuildContext context, Prescription rx) async {
  final bytes = await prescriptionPdf(rx);
  if (!context.mounted) return;
  final name = 'prescription-${rx.id ?? ''}';
  final patient = await Db.party(rx.partyId);
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.print_rounded),
          title: Text(tr('print_a4')),
          onTap: () {
            Navigator.pop(ctx);
            printPdf(bytes, name, title: tr('prescription'));
          },
        ),
        ListTile(
          leading: const Icon(Icons.share_rounded),
          title: Text(tr('send_pdf')),
          subtitle: Text(tr('send_pdf_hint')),
          onTap: () {
            Navigator.pop(ctx);
            sharePdf(bytes, name);
          },
        ),
        if ((patient?.phone ?? '').isNotEmpty)
          ListTile(
            leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
            title: Text(tr('whatsapp_rx')),
            subtitle: Text(patient!.phone!),
            onTap: () {
              Navigator.pop(ctx);
              whatsapp(patient.phone!, rxText(rx));
            },
          ),
      ]),
    ),
  );
}

/// The prescription as plain text, for a WhatsApp message.
String rxText(Prescription rx) {
  final b = StringBuffer()
    ..writeln(app.storeName.isEmpty ? tr('app') : app.storeName)
    ..writeln('${pt('prescription')} - ${app.date(rx.date)}')
    ..writeln(rx.partyName ?? '');
  if (rx.staffName != null) b.writeln('${pt('dr')} ${rx.staffName}');
  b.writeln();
  for (var i = 0; i < rx.items.length; i++) {
    final it = rx.items[i];
    b.writeln('${i + 1}. ${it.drug}');
    final how = [it.dose, it.frequency, it.duration, it.route, it.instructions].where((e) => (e ?? '').isNotEmpty);
    if (how.isNotEmpty) b.writeln('   ${how.join(' - ')}');
  }
  if ((rx.note ?? '').isNotEmpty) {
    b
      ..writeln()
      ..writeln(rx.note);
  }
  return b.toString().trim();
}

/// A prescription on its own (a repeat or a refill without a visit), or one
/// opened from the list.
class PrescriptionScreen extends StatefulWidget {
  const PrescriptionScreen({super.key, this.patient, this.id});
  final Party? patient;
  final int? id;

  @override
  State<PrescriptionScreen> createState() => _PrescriptionScreenState();
}

class _PrescriptionScreenState extends State<PrescriptionScreen> {
  Prescription? _rx;
  Party? _patient;
  final _diag = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Prescription rx;
    if (widget.id != null) {
      rx = (await Db.prescription(widget.id!))!;
    } else {
      final doc = await defaultDoctor();
      var p = widget.patient;
      p ??= mounted ? await pickPatient(context) : null;
      if (p == null || p.id == null) {
        if (mounted) Navigator.pop(context);
        return;
      }
      rx = Prescription(date: DateTime.now(), partyId: p.id!, partyName: p.name, staffId: doc?.id, staffName: doc?.name);
    }
    final patient = await Db.party(rx.partyId);
    if (!mounted) return;
    setState(() {
      _rx = rx;
      _patient = patient;
      _diag.text = rx.diagnosis ?? '';
      _note.text = rx.note ?? '';
    });
  }

  Future<bool> _save() async {
    final rx = _rx!;
    if (rx.items.isEmpty) {
      toast(context, tr('no_medicines'));
      return false;
    }
    setState(() => _saving = true);
    rx
      ..diagnosis = _diag.text
      ..note = _note.text;
    await Db.savePrescription(rx);
    if (mounted) setState(() => _saving = false);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final rx = _rx;
    if (rx == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final p = _patient;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('prescription')),
        actions: [
          IconButton(
            tooltip: tr('print'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () async {
              if (!await _save()) return;
              final saved = await Db.prescription(rx.id!);
              if (saved != null && context.mounted) await prescriptionActions(context, saved);
            },
          ),
          if (rx.id != null)
            IconButton(
              tooltip: tr('delete'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deletePrescription(rx.id!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_rounded),
          title: Text(p?.name ?? rx.partyName ?? ''),
          subtitle: p == null ? null : Text(patientLine(p)),
          trailing: Text(app.date(rx.date)),
        ),
        if ((p?.allergies ?? '').isNotEmpty)
          Card(
            color: cs.errorContainer,
            child: ListTile(
              leading: Icon(Icons.warning_amber_rounded, color: cs.error),
              title: Text('${tr('allergies')}: ${p!.allergies}'),
            ),
          ),
        DoctorField(
          value: rx.staffId,
          onChanged: (d) => setState(() {
            rx.staffId = d?.id;
            rx.staffName = d?.name;
          }),
        ),
        TextField(controller: _diag, decoration: InputDecoration(labelText: tr('diagnosis'))),
        const SizedBox(height: 12),
        Text(tr('medicines'), style: Theme.of(context).textTheme.titleMedium),
        RxItemsEditor(items: rx.items, partyId: rx.partyId, onChanged: () => setState(() {})),
        const SizedBox(height: 12),
        TextField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _saving
              ? null
              : () async {
                  if (await _save() && context.mounted) Navigator.pop(context, true);
                },
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save')),
        ),
      ]),
    );
  }
}

/// Every prescription, searchable by patient, file number or medicine.
class PrescriptionsScreen extends StatefulWidget {
  const PrescriptionsScreen({super.key});

  @override
  State<PrescriptionsScreen> createState() => _PrescriptionsScreenState();
}

class _PrescriptionsScreenState extends State<PrescriptionsScreen> {
  Period _period = Period.month();
  final _q = TextEditingController();
  List<Prescription>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.prescriptions(from: _period.from, to: _period.to, q: _q.text.trim());
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('prescriptions')),
        actions: [
          IconButton(
            tooltip: tr('drug_list'),
            icon: const Icon(Icons.medication_liquid_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DrugsScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const PrescriptionScreen()));
          _load();
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_prescription')),
      ),
      body: Column(children: [
        PeriodBar(
          value: _period,
          onChanged: (p) {
            setState(() => _period = p);
            _load();
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_rx')),
            onChanged: (_) => _load(),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const Empty(icon: Icons.medication_rounded)
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final r = items[i];
                        return ListTile(
                          leading: const Icon(Icons.medication_rounded),
                          title: Text(r.partyName ?? ''),
                          subtitle: Text(
                              '${app.dateTime(r.date)}${r.staffName == null ? '' : '  ·  ${r.staffName}'}\n'
                              '${r.items.map((e) => e.drug).join(', ')}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: tr('print'),
                            icon: const Icon(Icons.print_rounded),
                            onPressed: () => prescriptionActions(context, r),
                          ),
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => PrescriptionScreen(id: r.id)));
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

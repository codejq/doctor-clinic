import 'package:flutter/material.dart';

import '../app_state.dart';
import '../clinic.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';

/// The clinic's own list of medicines, each with how it is usually
/// prescribed, so a prescription line takes one tap. With [pick] the list
/// returns the chosen medicine.
class DrugsScreen extends StatefulWidget {
  const DrugsScreen({super.key, this.pick = false});
  final bool pick;

  @override
  State<DrugsScreen> createState() => _DrugsScreenState();
}

class _DrugsScreenState extends State<DrugsScreen> {
  final _q = TextEditingController();
  List<Drug>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.drugs(q: _q.text.trim());
    if (mounted) setState(() => _items = items);
  }

  Future<void> _edit([Drug? d]) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => DrugForm(drug: d ?? Drug(name: _q.text.trim()))));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: BlueBar(title: Text(tr('drug_list'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('add_drug')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _q,
            autofocus: widget.pick,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search')),
            onChanged: (_) => _load(),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.medication_liquid_rounded, message: tr('no_drugs'))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final d = items[i];
                        return ListTile(
                          leading: const Icon(Icons.medication_rounded),
                          title: Text([d.name, if ((d.form ?? '').isNotEmpty) d.form!].join('  ·  ')),
                          subtitle: Text([d.dose, d.frequency, d.duration, d.route]
                              .where((e) => (e ?? '').isNotEmpty)
                              .join('  ·  ')),
                          onTap: widget.pick ? () => Navigator.pop(context, d) : () => _edit(d),
                          trailing: widget.pick
                              ? IconButton(icon: const Icon(Icons.edit_rounded), onPressed: () => _edit(d))
                              : null,
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

class DrugForm extends StatefulWidget {
  const DrugForm({super.key, required this.drug});
  final Drug drug;

  @override
  State<DrugForm> createState() => _DrugFormState();
}

class _DrugFormState extends State<DrugForm> {
  late final d = widget.drug;
  late final _name = TextEditingController(text: d.name);
  late final _form = TextEditingController(text: d.form ?? '');
  late final _dose = TextEditingController(text: d.dose ?? '');
  late final _freq = TextEditingController(text: d.frequency ?? '');
  late final _dur = TextEditingController(text: d.duration ?? '');
  late final _route = TextEditingController(text: d.route ?? '');
  late final _instr = TextEditingController(text: d.instructions ?? '');

  String _p(String k) => app.tIn(app.printLang, k);

  Widget _chips(List<String> keys, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in keys)
            ActionChip(
              label: Text(_p(k)),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => c.text = _p(k)),
            ),
        ]),
      );

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, tr('required'));
      return;
    }
    d
      ..name = _name.text.trim()
      ..form = _form.text
      ..dose = _dose.text
      ..frequency = _freq.text
      ..duration = _dur.text
      ..route = _route.text
      ..instructions = _instr.text;
    await Db.saveDrug(d);
    if (mounted) Navigator.pop(context, d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(
        title: Text(d.id == null ? tr('add_drug') : d.name),
        actions: [
          if (d.id != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deleteDrug(d.id!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _name,
          autofocus: d.id == null,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: tr('drug_name'), hintText: 'Paracetamol 500 mg'),
        ),
        const SizedBox(height: 12),
        TextField(controller: _form, decoration: InputDecoration(labelText: tr('drug_form'))),
        _chips(forms, _form),
        TextField(controller: _dose, decoration: InputDecoration(labelText: tr('dose'), hintText: _p('dose_hint'))),
        const SizedBox(height: 12),
        TextField(controller: _freq, decoration: InputDecoration(labelText: tr('frequency'))),
        _chips(frequencies, _freq),
        TextField(controller: _dur, decoration: InputDecoration(labelText: tr('rx_duration'))),
        const SizedBox(height: 12),
        TextField(controller: _route, decoration: InputDecoration(labelText: tr('route'))),
        _chips(routes, _route),
        TextField(controller: _instr, decoration: InputDecoration(labelText: tr('instructions'))),
        const SizedBox(height: 20),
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

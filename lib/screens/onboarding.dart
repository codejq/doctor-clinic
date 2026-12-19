import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../strings.dart';
import '../widgets.dart';
import 'home.dart';
import 'settings.dart' show countries;

/// First run: the clinic, its doctor (or that there are several) and sample data.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  final _doctor = TextEditingController();
  final _specialty = TextEditingController();
  final _fee = TextEditingController();
  final _currency = TextEditingController(text: app.currency);
  String _country = app.lang == 'ar' ? 'SA' : '';
  bool _multi = false;
  bool _sample = true;
  bool _busy = false;

  Future<void> _start() async {
    if (_busy) return;
    if (_doctor.text.trim().isEmpty) {
      toast(context, tr('doctor_name_needed'));
      return;
    }
    setState(() => _busy = true);
    await app.set('store_name', _name.text.trim());
    await app.set('currency', _currency.text.trim().isEmpty ? app.currency : _currency.text.trim());
    await app.set('country', _country);
    await app.set('multi_doctor', _multi ? '1' : '0');
    final doc = Staff(
      name: _doctor.text.trim(),
      specialty: _specialty.text.trim(),
      fee: parseNum(_fee.text) ?? 0,
    );
    await Db.saveStaff(doc);
    await app.set('doctor_id', '${doc.id}');
    if (_sample) await _addSamples();
    await app.set('onboarded', '1');
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
  }

  /// A few services, supplies and medicines to try the app with.
  Future<void> _addSamples() async {
    final ar = app.rtl;
    final services = ar ? 'خدمات طبية' : 'Medical services';
    final lab = ar ? 'تحاليل' : 'Laboratory';
    final supplies = ar ? 'مستلزمات' : 'Supplies';
    final items = [
      (ar ? 'كشف' : 'Consultation', services, 200.0, false),
      (ar ? 'مراجعة' : 'Follow-up visit', services, 100.0, false),
      (ar ? 'تخطيط قلب' : 'ECG', services, 120.0, false),
      (ar ? 'غيار جرح' : 'Wound dressing', services, 80.0, false),
      (ar ? 'إعطاء حقنة' : 'Injection', services, 40.0, false),
      (ar ? 'صورة دم كاملة' : 'CBC', lab, 90.0, false),
      (ar ? 'سكر تراكمي' : 'HbA1c', lab, 110.0, false),
      (ar ? 'جهاز قياس سكر' : 'Glucometer', supplies, 150.0, true),
    ];
    for (final i in items) {
      await Db.saveProduct(Product(
        name: i.$1,
        category: i.$2,
        price: i.$3,
        trackStock: i.$4,
        stock: i.$4 ? 10 : 0,
        lowStock: i.$4 ? 2 : 0,
      ));
    }
    String p(String k) => app.tIn(app.printLang, k);
    final drugs = [
      Drug(name: 'Paracetamol 500 mg', form: p('form_tab'), dose: '1-2', frequency: p('freq_q8h'), duration: '5 ${p('days')}', route: p('route_oral')),
      Drug(name: 'Ibuprofen 400 mg', form: p('form_tab'), dose: '1', frequency: p('freq_tid'), duration: '5 ${p('days')}', route: p('route_oral'), instructions: p('instr_after_meals')),
      Drug(name: 'Amoxicillin 500 mg', form: p('form_cap'), dose: '1', frequency: p('freq_tid'), duration: '7 ${p('days')}', route: p('route_oral')),
      Drug(name: 'Azithromycin 500 mg', form: p('form_tab'), dose: '1', frequency: p('freq_od'), duration: '3 ${p('days')}', route: p('route_oral')),
      Drug(name: 'Omeprazole 20 mg', form: p('form_cap'), dose: '1', frequency: p('freq_od'), duration: '14 ${p('days')}', route: p('route_oral'), instructions: p('instr_before_meals')),
      Drug(name: 'Cetirizine 10 mg', form: p('form_tab'), dose: '1', frequency: p('freq_hs'), duration: '7 ${p('days')}', route: p('route_oral')),
      Drug(name: 'Salbutamol 100 mcg', form: p('form_inhaler'), dose: '2 puffs', frequency: p('freq_prn'), route: p('route_inhaled')),
      Drug(name: 'Metformin 500 mg', form: p('form_tab'), dose: '1', frequency: p('freq_bid'), duration: p('one_month'), route: p('route_oral'), instructions: p('instr_with_food')),
    ];
    for (final d in drugs) {
      await Db.saveDrug(d);
    }
    await Db.saveParty(Party(kind: 'I', name: ar ? 'شركة التأمين (مثال)' : 'Sample Insurance Co.', coverage: 80, copayCap: 100));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.all(24), children: [
              const SizedBox(height: 16),
              const Center(child: IconBadge(Icons.local_hospital_rounded, Color(0xFF00897B), size: 96)),
              const SizedBox(height: 12),
              Text(tr('welcome'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
              Text(tr('tagline'), textAlign: TextAlign.center, style: TextStyle(color: cs.primary)),
              const SizedBox(height: 8),
              Text(tr('welcome_text'), textAlign: TextAlign.center),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                initialValue: app.lang,
                decoration: InputDecoration(labelText: tr('language'), prefixIcon: const Icon(Icons.language_rounded)),
                items: [for (final e in S.names.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) async {
                  if (v == null) return;
                  await app.set('lang', v);
                  _currency.text = app.currency;
                  setState(() {});
                },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: tr('store_name'), prefixIcon: const Icon(Icons.local_hospital_rounded)),
              ),
              gap,
              TextField(
                controller: _doctor,
                decoration:
                    InputDecoration(labelText: tr('doctor_name'), prefixIcon: const Icon(Icons.medical_services_rounded)),
              ),
              gap,
              Row(children: [
                Expanded(child: TextField(controller: _specialty, decoration: InputDecoration(labelText: tr('specialty')))),
                const SizedBox(width: 8),
                Expanded(child: NumField(controller: _fee, label: tr('consult_fee'))),
              ]),
              gap,
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(tr('one_doctor')), icon: const Icon(Icons.person_rounded)),
                  ButtonSegment(value: true, label: Text(tr('several_doctors')), icon: const Icon(Icons.groups_rounded)),
                ],
                selected: {_multi},
                onSelectionChanged: (s) => setState(() => _multi = s.first),
              ),
              if (_multi)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(tr('several_doctors_hint'), style: TextStyle(fontSize: 12, color: cs.outline)),
                ),
              gap,
              Row(children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: _country,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('country'), prefixIcon: const Icon(Icons.flag_rounded)),
                    items: [
                      for (final c in countries.keys)
                        DropdownMenuItem(value: c, child: Text('${countries[c]}  ${tr('country_$c')}')),
                    ],
                    onChanged: (v) => setState(() => _country = v ?? ''),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: TextField(controller: _currency, decoration: InputDecoration(labelText: tr('currency')))),
              ]),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _sample,
                title: Text(tr('sample_data')),
                onChanged: (v) => setState(() => _sample = v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _start,
                child: Padding(padding: const EdgeInsets.all(12), child: Text(tr('start'))),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

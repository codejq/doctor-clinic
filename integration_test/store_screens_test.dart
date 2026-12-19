// Store and website screenshots: fills a demo clinic and opens the main
// screens. Run by .github/workflows/screenshots.yml with
// --dart-define=SHOT_LANG=en or ar.
import 'dart:io';

import 'package:doctor_clinic/app_state.dart';
import 'package:doctor_clinic/db.dart';
import 'package:doctor_clinic/main.dart';
import 'package:doctor_clinic/models.dart';
import 'package:doctor_clinic/strings.dart';
import 'package:doctor_clinic/update_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');

Future<void> seed() async {
  final ar = lang == 'ar';
  String s(String en, String a) => ar ? a : en;
  await app.set('lang', lang);
  await app.set('store_name', s('Al Noor Family Clinic', 'عيادة النور للأسرة'));
  await app.set('country', 'SA');
  await app.set('currency', s('SAR', 'ر.س'));
  await app.set('multi_doctor', '0');
  final doc = Staff(name: s('Dr. Sara Al-Harbi', 'د. سارة الحربي'), specialty: s('Family medicine', 'طب الأسرة'), fee: 200);
  await Db.saveStaff(doc);
  await app.set('doctor_id', '${doc.id}');

  final ins = Party(kind: 'I', name: s('Gulf Health Insurance', 'الخليج للتأمين الصحي'), coverage: 80, copayCap: 100);
  await Db.saveParty(ins);
  for (final d in [
    Drug(name: 'Paracetamol 500 mg', dose: '1-2', frequency: s('Every 8 hours', 'كل 8 ساعات'), duration: s('5 days', '5 أيام')),
    Drug(name: 'Amoxicillin 500 mg', dose: '1', frequency: s('3 times a day', '3 مرات يومياً'), duration: s('7 days', '7 أيام')),
  ]) {
    await Db.saveDrug(d);
  }

  final people = [
    (s('Ahmed Al-Qahtani', 'أحمد القحطاني'), 'M', 1985, '0551234567', s('Penicillin', 'البنسلين'), s('Hypertension', 'ضغط الدم')),
    (s('Fatimah Al-Zahrani', 'فاطمة الزهراني'), 'F', 1992, '0559876543', null, null),
    (s('Omar Al-Shehri', 'عمر الشهري'), 'M', 2015, '0503344556', null, s('Asthma', 'ربو')),
    (s('Noura Al-Otaibi', 'نورة العتيبي'), 'F', 1978, '0567788990', null, s('Type 2 diabetes', 'سكري النوع الثاني')),
    (s('Khalid Al-Dosari', 'خالد الدوسري'), 'M', 1969, '0541122334', s('Sulfa drugs', 'أدوية السلفا'), null),
    (s('Layla Hassan', 'ليلى حسن'), 'F', 2001, '0532211445', null, null),
  ];
  final patients = <Party>[];
  for (final (i, x) in people.indexed) {
    final p = Party(
      kind: 'C',
      name: x.$1,
      gender: x.$2,
      dob: DateTime(x.$3, 3 + i, 10 + i),
      phone: x.$4,
      nationality: 'SA',
      blood: ['O+', 'A+', 'B+', 'AB+', 'O-', 'A-'][i],
      allergies: x.$5,
      chronic: x.$6,
      insurerId: i.isEven ? ins.id : null,
      insurerName: i.isEven ? ins.name : null,
      policyNo: i.isEven ? 'GH-2026-${4410 + i}' : null,
    );
    await Db.saveParty(p);
    patients.add(p);
  }

  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final types = ['new', 'followup', 'consult', 'followup', 'new', 'procedure'];
  for (final (i, p) in patients.indexed) {
    final a = Appointment(
      start: day.add(Duration(hours: 9, minutes: 30 * i)),
      partyId: p.id,
      name: p.name,
      phone: p.phone,
      staffId: doc.id,
      staffName: doc.name,
      visitType: types[i],
    );
    await Db.saveAppointment(a);
    if (i < 4) await Db.checkIn(a);
    if (i == 0) {
      a.status = 'in_room';
      await Db.saveAppointment(a);
    }
  }
  // Tomorrow's bookings.
  for (final (i, p) in patients.take(3).indexed) {
    await Db.saveAppointment(Appointment(
      start: day.add(Duration(days: 1, hours: 10, minutes: 30 * i)),
      partyId: p.id,
      name: p.name,
      staffId: doc.id,
      staffName: doc.name,
      visitType: 'followup',
    ));
  }

  final p0 = patients.first;
  final v = Visit(
    date: day.subtract(const Duration(days: 7)).add(const Duration(hours: 11)),
    partyId: p0.id!,
    partyName: p0.name,
    staffId: doc.id,
    staffName: doc.name,
    complaint: s('Sore throat and fever for 3 days', 'التهاب في الحلق وحرارة منذ 3 أيام'),
    exam: s('Red tonsils, no exudate', 'احمرار اللوزتين بدون صديد'),
    diagnosis: s('Acute pharyngitis', 'التهاب البلعوم الحاد'),
    icd: 'J02.9',
    plan: s('Antibiotic, fluids, rest', 'مضاد حيوي وسوائل وراحة'),
    temp: 38.2,
    sys: 128,
    dia: 82,
    pulse: 88,
    spo2: 98,
    weight: 82,
    height: 176,
  );
  await Db.saveVisit(v);
  await Db.savePrescription(Prescription(
    date: v.date,
    partyId: p0.id!,
    partyName: p0.name,
    staffId: doc.id,
    staffName: doc.name,
    visitId: v.id,
    diagnosis: v.diagnosis,
    items: [
      RxItem(drug: 'Amoxicillin 500 mg', dose: '1', frequency: s('3 times a day', '3 مرات يومياً'), duration: s('7 days', '7 أيام')),
      RxItem(drug: 'Paracetamol 500 mg', dose: '1-2', frequency: s('Every 8 hours', 'كل 8 ساعات'), duration: s('5 days', '5 أيام')),
    ],
  ));
  await Db.savePrescription(Prescription(
    date: day.subtract(const Duration(days: 2)),
    partyId: patients[3].id!,
    partyName: patients[3].name,
    staffId: doc.id,
    staffName: doc.name,
    diagnosis: s('Type 2 diabetes, follow-up', 'متابعة سكري النوع الثاني'),
    items: [RxItem(drug: 'Metformin 500 mg', dose: '1', frequency: s('Twice a day', 'مرتين يومياً'), duration: s('1 month', 'شهر'))],
  ));
  await Db.saveLabOrder(LabOrder(date: day, partyId: patients[3].id!, partyName: patients[3].name, name: 'HbA1c'));
  await Db.saveLabOrder(LabOrder(date: day, partyId: p0.id!, partyName: p0.name, name: 'CBC', status: 'done', result: s('Normal', 'طبيعي'), resultDate: day));
  await Db.saveLabOrder(LabOrder(date: day, partyId: patients[2].id!, partyName: patients[2].name, kind: 'imaging', name: s('Chest X-ray', 'أشعة صدر')));
  await app.set('onboarded', '1');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screens $lang', (t) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/store_shots_$lang.db');
    if (f.existsSync()) f.deleteSync();
    Db.overridePath = f.path;
    await app.load();
    await seed();

    await t.pumpWidget(const ClinicApp());
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await settle();
      n++;
      await binding.takeScreenshot('${lang}_${n.toString().padLeft(2, '0')}_$name');
    }

    Future<void> home() async {
      navKey.currentState?.popUntil((r) => r.isFirst);
      await settle();
    }

    Future<bool> open(String label) async {
      final f = find.text(label);
      if (f.evaluate().isEmpty) return false;
      await t.tap(f.last);
      return true;
    }

    await shot('home');
    for (final k in ['queue', 'appointments']) {
      if (await open(tr(k))) await shot(k);
      await home();
    }
    if (await open(tr('patients'))) {
      await shot('patients');
      final name = lang == 'ar' ? 'أحمد القحطاني' : 'Ahmed Al-Qahtani';
      if (await open(name)) await shot('patient_file');
    }
    await home();
    if (await open(tr('prescriptions'))) {
      await shot('prescriptions');
      final name = lang == 'ar' ? 'أحمد القحطاني' : 'Ahmed Al-Qahtani';
      if (await open(name)) await shot('prescription');
    }
    await home();
    for (final k in ['lab_imaging', 'reports']) {
      if (await open(tr(k))) await shot(k);
      await home();
    }
  });
}

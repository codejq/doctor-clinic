import 'dart:convert';
import 'dart:io';

import 'package:doctor_clinic/app_state.dart';
import 'package:doctor_clinic/clinic.dart';
import 'package:doctor_clinic/db.dart';
import 'package:doctor_clinic/models.dart';
import 'package:doctor_clinic/print_clinic.dart';
import 'package:doctor_clinic/receipt.dart';
import 'package:doctor_clinic/reports_data.dart';
import 'package:doctor_clinic/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Its own database file, so other test files can run at the same time.
  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('clinic');
    Db.overridePath = '${dir.path}/clinic.db';
    await app.load();
    await app.set('lang', 'en');
  });

  group('clinic rules', () {
    test('age in years and months', () {
      expect(ageOf(DateTime(1990, 6, 15), DateTime(2026, 6, 14)), (35, 11));
      expect(ageOf(DateTime(1990, 6, 15), DateTime(2026, 6, 15)), (36, 0));
      expect(ageOf(DateTime(2026, 1, 20), DateTime(2026, 8, 19)), (0, 6));
      expect(ageText(DateTime(1990, 6, 15), DateTime(2026, 6, 15), 'en'), '36 years');
      expect(ageText(DateTime(2026, 1, 1), DateTime(2026, 8, 1), 'en'), '7 months');
      expect(ageText(DateTime(2025, 1, 1), DateTime(2026, 4, 1), 'en'), '1 years 3 months');
      expect(ageText(null), '');
    });

    test('body mass index', () {
      expect(bmi(70, 175), 22.9);
      expect(bmi(null, 175), isNull);
      expect(bmi(70, 0), isNull);
    });

    test('insurance pays its coverage, the patient at most the cap', () {
      expect(insuranceSplit(500, 80, 0), (400.0, 100.0));
      expect(insuranceSplit(500, 80, 50), (450.0, 50.0));
      expect(insuranceSplit(500, 100, 0), (500.0, 0.0));
      expect(insuranceSplit(500, 0, 0), (0.0, 500.0));
      expect(insuranceSplit(0, 80, 50), (0.0, 0.0));
      expect(insuranceSplit(333.33, 90, 0), (300.0, 33.33));
    });

    test('Saudi national ID and its check digit', () {
      expect(isSaudiNationalId('1000000008'), isTrue);
      expect(isSaudiNationalId('2000000004'), isFalse, reason: 'an iqama, not a citizen');
      expect(isSaudiNationalId('100000000'), isFalse);
      expect(validSaudiIdChecksum('1000000008'), isTrue);
      expect(validSaudiIdChecksum('1000000009'), isFalse);
    });

    test('zero-rated only for a Saudi citizen with a national ID, when the rule is on', () {
      final citizen = Party(kind: 'C', name: 'A', nationality: 'SA', nationalId: '1000000008');
      final resident = Party(kind: 'C', name: 'B', nationality: 'EG', nationalId: '2000000004');
      final noId = Party(kind: 'C', name: 'C', nationality: 'SA');
      expect(zeroRatedFor(citizen, rule: true), isTrue);
      expect(zeroRatedFor(citizen, rule: false), isFalse);
      expect(zeroRatedFor(resident, rule: true), isFalse);
      expect(zeroRatedFor(noId, rule: true), isFalse);
      expect(zeroRatedFor(null, rule: true), isFalse);
    });

    test('working days and hours', () {
      final doc = Staff(name: 'Dr', days: [DateTime.sunday, DateTime.monday], from: '09:00', to: '17:00');
      final monday = DateTime(2026, 12, 21); // a Monday
      expect(withinHours(doc, monday.add(const Duration(hours: 9)), 30), isTrue);
      expect(withinHours(doc, monday.add(const Duration(hours: 16, minutes: 45)), 30), isFalse);
      expect(withinHours(doc, monday.add(const Duration(hours: 8)), 30), isFalse);
      expect(withinHours(doc, DateTime(2026, 12, 22, 10), 30), isFalse, reason: 'Tuesday is off');
      final night = Staff(name: 'Night', days: [1, 2, 3, 4, 5, 6, 7], from: '20:00', to: '02:00');
      expect(withinHours(night, DateTime(2026, 12, 21, 23, 30), 30), isTrue);
    });

    test('a zero-rated bill drops VAT from prices that include it', () async {
      await app.set('tax_mode', 'inclusive');
      await app.set('tax_rate', '15');
      expect(app.applyTax(115), (15.0, 115.0));
      expect(app.applyTax(115, zeroRated: true), (0.0, 100.0));
      await app.set('tax_mode', 'exclusive');
      expect(app.applyTax(100), (15.0, 115.0));
      expect(app.applyTax(100, zeroRated: true), (0.0, 100.0));
      await app.set('tax_mode', 'none');
    });

    test('every text has English and Arabic', () {
      expect(S.langs, ['en', 'ar']);
      for (final k in S.keys) {
        final all = [for (final l in S.langs) S.t(l, k)];
        expect(all.every((v) => v.isNotEmpty), isTrue, reason: k);
      }
      expect(S.t('ar', 'prescription'), isNot(S.t('en', 'prescription')));
    });
  });

  group('clinic database', () {
    late int doctor, patient, citizen, insurer;

    setUpAll(() async {
      await app.set('store_name', 'Shifa Clinic');
      await app.set('store_name_alt', 'عيادة الشفاء');
      doctor = await Db.saveStaff(Staff(name: 'Huda', specialty: 'Family medicine', license: '12-345', fee: 200, commission: 10));
      await Db.saveStaff(Staff(name: 'Mona', role: 'nurse'));
      insurer = await Db.saveParty(Party(kind: 'I', name: 'Tawuniya', coverage: 80, copayCap: 50));
      patient = await Db.saveParty(Party(
        kind: 'C',
        name: 'Omar Ali',
        phone: '0500000001',
        gender: 'M',
        dob: DateTime(1985, 3, 2),
        allergies: 'Penicillin',
        insurerId: insurer,
        memberId: 'M-778',
      ));
      citizen = await Db.saveParty(
          Party(kind: 'C', name: 'سارة محمد', gender: 'F', nationality: 'SA', nationalId: '1000000008'));
    });

    test('patients get file numbers in order and are found by them', () async {
      final a = await Db.party(patient);
      final b = await Db.party(citizen);
      expect(a!.fileNo, '1');
      expect(b!.fileNo, '2');
      expect(a.insurerName, 'Tawuniya');
      expect((await Db.parties('C', q: '2')).map((p) => p.id), contains(citizen));
      expect((await Db.parties('C', q: '1000')).map((p) => p.id), [citizen]);
      expect((await Db.patientById('1000000008'))?.id, citizen);
      expect(await Db.patientById('1000000008', except: citizen), isNull);
    });

    test('only doctors are offered as doctors', () async {
      final docs = await Db.doctors();
      expect(docs.map((d) => d.name), ['Huda']);
      expect((await Db.staff()).length, 2);
      expect(docs.first.days, [1, 2, 3, 4, 6, 7]);
    });

    test('queue numbers, a visit and its appointment', () async {
      final now = DateTime.now();
      final a1 = Appointment(start: now, name: 'Omar Ali', partyId: patient, staffId: doctor);
      final a2 = Appointment(start: now, name: 'Walk-in', staffId: doctor);
      await Db.saveAppointment(a1);
      expect(await Db.checkIn(a1), 1);
      expect(await Db.checkIn(a2), 2);
      expect(await Db.checkIn(a1), 1, reason: 'checking in twice keeps the number');
      final q = await Db.queue(now);
      expect(q.map((a) => a.queueNo), [1, 2]);
      expect(q.first.status, 'waiting');

      final v = Visit(
        date: now,
        partyId: patient,
        staffId: doctor,
        appointmentId: a1.id,
        complaint: 'Sore throat for 3 days',
        diagnosis: 'Acute pharyngitis',
        icd: 'J02.9',
        temp: 38.2,
        sys: 120,
        dia: 80,
        weight: 80,
        height: 180,
      );
      await Db.saveVisit(v);
      expect((await Db.appointment(a1.id!))!.status, 'done');
      expect((await Db.queue(now)).map((a) => a.queueNo), [2]);
      final back = await Db.visit(v.id!);
      expect(back!.staffName, 'Huda');
      expect(back.partyName, 'Omar Ali');
      expect(back.temp, 38.2);
      expect(bmi(back.weight, back.height), 24.7);

      final (appts, waiting, visits, _) = await Db.today();
      expect(appts, 2);
      expect(waiting, 1);
      expect(visits, 1);
    });

    test('a prescription keeps its medicines in order', () async {
      final v = (await Db.visits(partyId: patient)).first;
      final rx = Prescription(date: v.date, partyId: patient, staffId: doctor, visitId: v.id, diagnosis: v.diagnosis, items: [
        RxItem(drug: 'Azithromycin 500 mg', dose: '1', frequency: 'Once daily', duration: '3 days'),
        RxItem(drug: 'Paracetamol 500 mg', dose: '1-2', frequency: 'Every 8 hours', instructions: 'When needed'),
      ]);
      await Db.savePrescription(rx);
      rx.items.removeLast();
      rx.items.add(RxItem(drug: 'Ibuprofen 400 mg', dose: '1', frequency: '3 times daily'));
      await Db.savePrescription(rx);
      final back = await Db.visitPrescription(v.id!);
      expect(back!.items.map((e) => e.drug), ['Azithromycin 500 mg', 'Ibuprofen 400 mg']);
      expect(back.staffName, 'Huda');
      expect((await Db.prescriptions(q: 'ibupro')).map((r) => r.id), [rx.id]);
      expect((await Db.prescriptions(q: 'Omar')).length, 1);

      await Db.saveDrug(Drug(name: 'Amoxicillin 500 mg', frequency: '3 times daily'));
      expect((await Db.drugs(q: 'amox')).single.toItem().frequency, '3 times daily');
    });

    test('lab orders and results', () async {
      final v = (await Db.visits(partyId: patient)).first;
      final cbc = LabOrder(date: DateTime.now(), partyId: patient, staffId: doctor, visitId: v.id, name: 'CBC');
      final cxr = LabOrder(date: DateTime.now(), partyId: patient, visitId: v.id, kind: 'imaging', name: 'Chest X-ray');
      await Db.saveLabOrder(cbc);
      await Db.saveLabOrder(cxr);
      expect((await Db.labOrders(status: 'ordered')).length, 2);
      cbc
        ..result = 'WBC 11.2'
        ..status = 'done'
        ..resultDate = DateTime.now();
      await Db.saveLabOrder(cbc);
      expect((await Db.labOrders(status: 'done')).single.result, 'WBC 11.2');
      expect(await Db.labNames('lab'), ['CBC']);
    });

    test('clinical printouts build in English and Arabic', () async {
      final v = (await Db.visits(partyId: patient)).first;
      final rx = (await Db.visitPrescription(v.id!))!;
      final labs = await Db.labOrders(visitId: v.id);
      for (final lang in ['en', 'ar']) {
        await app.set('print_lang', lang);
        expect(isPdf(await prescriptionPdf(rx)), isTrue, reason: lang);
        expect(isPdf(await medicalReportPdf(v)), isTrue, reason: lang);
        expect(isPdf(await labRequestPdf(labs, diagnosis: v.diagnosis)), isTrue, reason: lang);
        expect(isPdf(await labResultPdf(labs.firstWhere((o) => o.status == 'done'))), isTrue, reason: lang);
      }
      // A long prescription runs over several pages.
      final long = Prescription(date: DateTime.now(), partyId: citizen, staffId: doctor, items: [
        for (var i = 0; i < 60; i++) RxItem(drug: 'Medicine $i', dose: '1', frequency: 'مرتين يومياً', duration: '5 days'),
      ]);
      expect(isPdf(await prescriptionPdf(long)), isTrue);
      await app.set('print_lang', '');
    });

    test('an insured bill: the insurer and the patient owe their parts; voiding undoes both', () async {
      final v = (await Db.visits(partyId: patient)).first;
      final (ins, pat) = insuranceSplit(300, 80, 50);
      final id = await Db.saveSale(Sale(
        date: DateTime.now(),
        partyId: patient,
        subtotal: 300,
        total: 300,
        paid: 20,
        staffId: doctor,
        visitId: v.id,
        insurerId: insurer,
        insurance: ins,
        items: [SaleItem(name: 'Consultation', qty: 1, price: 200, cost: 0, staffId: doctor, commissionPct: 10),
          SaleItem(name: 'CBC', qty: 1, price: 100, cost: 0)],
      ));
      expect(pat, 50);
      final s = (await Db.sale(id))!;
      expect(s.staffName, 'Huda');
      expect(s.insurerName, 'Tawuniya');
      expect(s.patientShare, 50);
      expect(s.due, 30);
      expect((await Db.party(patient))!.balance, 30);
      expect((await Db.party(insurer))!.balance, 250);
      expect((await Db.visit(v.id!))!.saleId, id);
      final ledger = await Db.partyLedger((await Db.party(insurer))!);
      expect(ledger.single['amount'], 250);
      expect(isPdf(await invoiceA4Pdf(s)), isTrue);
      expect(isPdf(await receiptPdf(s)), isTrue);

      final ins2 = rowsOf(await reportSections('insurance_report', DateTime(2000), DateTime.now().add(const Duration(days: 1))));
      expect(ins2.keys.any((k) => k.startsWith('Tawuniya/#$id')), isTrue);
      final docs = rowsOf(await reportSections('doctor_report', DateTime(2000), DateTime.now().add(const Duration(days: 1))));
      expect(docs.keys, contains('${tr('visits')}/Huda'));

      await Db.voidSale(id);
      expect((await Db.party(patient))!.balance, 0);
      expect((await Db.party(insurer))!.balance, 0);
      expect((await Db.visit(v.id!))!.saleId, isNull);
    });

    test('a patient with a medical record is not deleted', () async {
      expect(await Db.deleteParty(patient), isFalse);
      final temp = await Db.saveParty(Party(kind: 'C', name: 'Temp'));
      expect(await Db.deleteParty(temp), isTrue);
    });

    test('every report builds', () async {
      final from = DateTime(2000);
      final to = DateTime.now().add(const Duration(days: 1));
      for (final kind in ['financial_summary', ...reportKinds]) {
        final s = await reportSections(kind, from, to);
        expect(s, isNotEmpty, reason: kind);
        expect(isPdf(await reportPdf(reportTitle(kind, from, to), s)), isTrue, reason: kind);
      }
      final dx = rowsOf(await reportSections('diagnosis_report', from, to));
      expect(dx['${tr('diagnosis')}/Acute pharyngitis  (J02.9)'], '1');
    });

    test('deleting a visit takes its prescription and pending tests', () async {
      final v = (await Db.visits(partyId: patient)).first;
      await Db.deleteVisit(v.id!);
      expect(await Db.visit(v.id!), isNull);
      expect(await Db.visitPrescription(v.id!), isNull);
      final left = await Db.labOrders(partyId: patient);
      expect(left.map((o) => o.name), ['CBC'], reason: 'a test with a result stays in the record');
    });
  });
}

Map<String, String> rowsOf(List<Section> sections) => {
      for (final s in sections)
        for (final r in s.$2) '${s.$1}/${r.$1}': r.$2,
    };

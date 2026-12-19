import 'dart:io';

import 'package:doctor_clinic/app_state.dart';
import 'package:doctor_clinic/db.dart';
import 'package:doctor_clinic/models.dart';
import 'package:doctor_clinic/screens/appointments.dart';
import 'package:doctor_clinic/screens/drugs.dart';
import 'package:doctor_clinic/screens/home.dart';
import 'package:doctor_clinic/screens/invoices.dart';
import 'package:doctor_clinic/screens/labs.dart';
import 'package:doctor_clinic/screens/onboarding.dart';
import 'package:doctor_clinic/screens/parties.dart';
import 'package:doctor_clinic/screens/patients.dart';
import 'package:doctor_clinic/screens/prescriptions.dart';
import 'package:doctor_clinic/screens/queue.dart';
import 'package:doctor_clinic/screens/reports.dart';
import 'package:doctor_clinic/screens/sell.dart';
import 'package:doctor_clinic/screens/settings.dart';
import 'package:doctor_clinic/screens/staff.dart';
import 'package:doctor_clinic/screens/visit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every main screen, in English and Arabic, on a phone and a wide
/// screen, with data in the database: a layout overflow or an exception
/// while building fails the test.
void main() {
  late Party patient;
  late Staff doctor;
  late int saleId, visitId;
  late Cart cart;

  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Clinic', packageName: 'doctor_clinic', version: '1.0.0', buildNumber: '1', buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('screens');
    Db.overridePath = '${dir.path}/screens.db';
    await app.load();
    await app.set('store_name', 'Shifa Clinic');
    await app.set('onboarded', '1');
    await app.set('sound', '0');
    await app.set('country', 'SA');
    await app.set('multi_doctor', '1');
    doctor = Staff(name: 'Huda Alharbi', specialty: 'Family medicine', fee: 200);
    await Db.saveStaff(doctor);
    await Db.saveStaff(Staff(name: 'Khalid', specialty: 'Pediatrics', fee: 250));
    await app.set('doctor_id', '${doctor.id}');
    final ins = await Db.saveParty(Party(kind: 'I', name: 'Bupa Arabia', coverage: 80, copayCap: 50));
    patient = Party(
      kind: 'C',
      name: 'Omar Abdullah Alqahtani',
      phone: '0500000001',
      gender: 'M',
      dob: DateTime(1985, 3, 2),
      nationality: 'SA',
      nationalId: '1000000008',
      allergies: 'Penicillin',
      chronic: 'Type 2 diabetes',
      insurerId: ins,
      memberId: 'M-778',
    );
    await Db.saveParty(patient);
    await Db.saveProduct(Product(name: 'ECG', price: 120, trackStock: false));
    await Db.saveDrug(Drug(name: 'Paracetamol 500 mg', frequency: 'Every 8 hours'));
    final now = DateTime.now();
    final a = Appointment(start: now, name: patient.name, partyId: patient.id, staffId: doctor.id);
    await Db.saveAppointment(a);
    await Db.checkIn(a);
    await Db.saveAppointment(Appointment(start: now.add(const Duration(hours: 1)), name: 'Mona', staffId: doctor.id));
    final v = Visit(date: now, partyId: patient.id!, staffId: doctor.id, complaint: 'Cough', diagnosis: 'Bronchitis', temp: 37.9);
    visitId = await Db.saveVisit(v);
    await Db.savePrescription(Prescription(date: now, partyId: patient.id!, staffId: doctor.id, visitId: visitId, items: [
      RxItem(drug: 'Paracetamol 500 mg', dose: '1', frequency: 'Every 8 hours', duration: '5 days'),
    ]));
    await Db.saveLabOrder(LabOrder(date: now, partyId: patient.id!, visitId: visitId, name: 'CBC'));
    saleId = await Db.saveSale(Sale(
      date: now,
      partyId: patient.id,
      subtotal: 200,
      total: 200,
      paid: 40,
      staffId: doctor.id,
      insurerId: ins,
      insurance: 160,
      zeroRated: true,
      items: [SaleItem(name: 'Consultation', qty: 1, price: 200, cost: 0)],
    ));
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    cart = Cart();
    await cart.setCustomer(patient);
    cart.setStaff(doctor);
    cart.add(Product(name: 'Consultation - Dr Huda', price: 200, trackStock: false));
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'onboarding': () => const OnboardingScreen(),
    'patients': () => const PatientsScreen(),
    'patient file': () => PatientScreen(id: patient.id!),
    'patient form': () => PatientForm(patient: patient),
    'visit': () => VisitScreen(patient: patient, visitId: visitId),
    'new visit': () => VisitScreen(patient: patient),
    'queue': () => const QueueScreen(),
    'appointments': () => const AppointmentsScreen(),
    'appointment form': () => AppointmentForm(day: DateTime.now(), patient: patient),
    'prescriptions': () => const PrescriptionsScreen(),
    'prescription': () => PrescriptionScreen(patient: patient),
    'drugs': () => const DrugsScreen(),
    'labs': () => const LabOrdersScreen(),
    'lab order': () => LabOrderForm(patient: patient),
    'bill': () => SellScreen(customer: patient, staff: doctor, consultation: true),
    'checkout': () => CheckoutScreen(cart: cart),
    'invoice': () => InvoiceScreen(id: saleId),
    'invoices': () => const InvoicesScreen(),
    'staff': () => const StaffScreen(),
    'staff form': () => StaffForm(staff: doctor),
    'insurers': () => const PartiesScreen(kind: 'I'),
    'reports': () => const ReportsScreen(),
    'settings': () => const SettingsScreen(),
  };

  for (final lang in ['en', 'ar']) {
    for (final size in [const Size(400, 860), const Size(1280, 860)]) {
      for (final e in screens.entries) {
        testWidgets('${e.key} • $lang • ${size.width.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async {
            await app.set('lang', lang);
            await tester.pumpWidget(MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: e.value(),
            ));
            // Let the screen's database reads finish.
            for (var i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await tester.pump();
            }
          });
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        });
      }
    }
  }

  test('the bill: a Saudi citizen pays no VAT and the insurance pays its share', () {
    // 200 with no VAT (zero-rated); the insurer pays 80%, the patient 40 (under the 50 cap).
    expect(cart.zeroRated, isTrue);
    expect(cart.tax, 0);
    expect(cart.total, 200);
    expect(cart.insurance, 160);
    expect(cart.patientShare, 40);
    cart.useInsurance = false;
    expect(cart.insurance, 0);
    cart.useInsurance = true;
    cart.insuranceEdited = 120;
    expect(cart.patientShare, 80);
    cart.insuranceEdited = null;
  });

  testWidgets('the patient file opens each tab', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await app.set('lang', 'en');
      await tester.pumpWidget(MaterialApp(home: PatientScreen(id: patient.id!)));
      for (var i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      }
    });
    for (var tab = 1; tab < 6; tab++) {
      await tester.tap(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
    expect(find.text('Paracetamol 500 mg'), findsNothing, reason: 'the last tab shows appointments');
  });
}

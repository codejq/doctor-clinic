# Quantum Clinic: free offline clinic management

A clinic management app for Android and Windows, for one doctor or a clinic with several. It runs fully offline: patients, visits, prescriptions and invoices stay in a database on the phone, tablet or PC.

**Website:** https://codejq.github.io/doctor-clinic/ · [Privacy policy](https://codejq.github.io/doctor-clinic/privacy.html)

**Languages:** English and العربية (right-to-left), for the screens and for every printout.

## Features

- **Patients**
  - Patient file with an automatic file number, ID or iqama number (with the check digit verified), nationality, gender, date of birth or age, blood group, allergies (shown in red everywhere), chronic conditions and an emergency contact.
  - Insurance company, policy and member number, and expiry date.
  - One screen per patient: visits, prescriptions, lab and imaging, invoices, appointments and balance.
  - Search by name, phone, file number or ID.
- **Appointments and the waiting room**
  - Book by patient, doctor, date, time, length and visit type (new, follow-up, consultation, procedure), with warnings when the doctor is already booked or outside working hours.
  - Booking confirmations and reminders by WhatsApp or email; the wording is editable.
  - Waiting room: check patients in with a queue number, add walk-ins, call the next one in and open the visit.
- **Visits**
  - Vital signs (temperature, blood pressure, pulse, breathing, SpO2, weight, height with BMI, glucose), chief complaint, history, examination, diagnosis with ICD code, plan and follow-up date.
  - Prescribe, order tests, bill the visit and book the follow-up from the same screen.
- **Prescriptions**
  - Medicines with dose, how often, how long, route and instructions, picked from the clinic's own medicine list or typed. One tap repeats the last prescription.
  - Printed on A4 with the clinic's header, the doctor's name, specialty and licence, the patient's details and allergies, and a signature and stamp area. Send the PDF, or the prescription as a WhatsApp message.
- **Lab and imaging:** order tests, print the request, enter results and print them.
- **Medical report:** an A4 report of a visit for the patient, an employer or another doctor.
- **Print language:** prescriptions, reports and lab requests can print in English from an Arabic app, or the other way round. The clinic's name can be printed in both languages.
- **One doctor or several**
  - With one doctor, nothing asks for a doctor: everything goes to the clinic's doctor.
  - With several, each appointment, visit, prescription and invoice has its doctor, and the waiting room and appointments filter by doctor.
  - Each doctor has a specialty, licence number, consultation fee, working days and hours, and a commission.
- **Billing**
  - Medical services and supplies, with stock for supplies. A visit's bill starts with the doctor's consultation fee.
  - Insurance: each company has a coverage percent and the most a patient pays on one bill. The bill splits into the insurance share and the patient's share; the company's balance is what to claim.
  - Discount, payment by cash, card, transfer or later, A4 invoice and 80 mm or 58 mm receipts with the logo, the same as Quantum POS.
- **Saudi Arabia (ZATCA)**
  - Simplified tax invoices with the QR code.
  - Phase 2 (Fatoora): connect the device with an OTP, each invoice is signed on the device and reported, and voiding a signed invoice issues a credit note, as in Quantum POS.
  - Private healthcare for a Saudi citizen with a national ID is zero-rated (reason code VATEX-SA-HEA, with the patient's ID on the invoice). This can be switched off in Settings.
- **Reports** with PDF export: doctors (visits, revenue, commissions), patients (new and returning), appointments (no-shows by doctor), diagnoses with the most prescribed medicines and ordered tests, insurance claims by company, and the financial, sales, tax, expense, purchase, balance and stock reports.
- **Expenses, purchases and suppliers** for the clinic's running costs and supplies.
- **Backup and restore** of the whole database to a single file.

## Windows

- **Install:** `quantum-clinic-setup.exe` installs for the current user, with no admin prompt.
- **Data:** the database is in `%APPDATA%\QuantumClinic`, never in the program folder. Upgrades keep it, and uninstalling asks before it deletes it.
- **Updates:** the app checks the latest GitHub release and offers the new version.
- `QUANTUM_CLINIC_DB` set to a file path makes the app use that database file instead, for example one on a shared drive.

## License

[PolyForm Shield 1.0.0](LICENSE), Copyright (c) 2026 Quantum Billing, LLC.

Bundled fonts are under the SIL Open Font License: [Cairo](assets/fonts/Cairo-OFL.txt) for body text and [Lalezar](assets/fonts/Lalezar-OFL.txt) for Arabic headings.

You can use the app for free, including to run a clinic or business. You may not sell it, or use its code to provide a product that competes with it.

Need branches, accounting or more users? See [Quantum Billing](https://www.quantum-billing.com/en), from the same team.

## Building

No local Flutter install is needed. The GitHub Actions workflows handle it:

- [`.github/workflows/android.yml`](.github/workflows/android.yml) runs `flutter create`, builds the APK and AAB and uploads them as artifacts. A `v*` tag publishes to Google Play when the Play key is set.
- [`.github/workflows/windows.yml`](.github/workflows/windows.yml) builds the Windows app, the zip and the Inno Setup installer ([`installer/quantum-clinic.iss`](installer/quantum-clinic.iss)), then checks that an upgrade and an uninstall keep the data.
- [`.github/workflows/zatca.yml`](.github/workflows/zatca.yml) runs the tests, including a live onboarding and reporting with ZATCA's developer portal.

To build locally instead (use `--platforms windows` for Windows):

```sh
flutter create --org com.quantumbilling --project-name doctor_clinic --platforms android .
flutter pub get
flutter run
```

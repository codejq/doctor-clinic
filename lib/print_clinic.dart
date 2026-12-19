import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'clinic.dart';
import 'db.dart';
import 'models.dart';
import 'receipt.dart';
import 'screens/pdf_preview.dart';

/// A4 printouts for the patient: prescription, medical report and lab or
/// imaging request. They use the print language from Settings, which can
/// differ from the app's (an English prescription from an Arabic app).

pw.Font? _lalezar;
Future<pw.Font> _titleFont(String lang) async => lang == 'ar'
    ? _lalezar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf'))
    : cairoFont();

const _accent = PdfColor.fromInt(0xFF00695C);
const _line = PdfColor.fromInt(0xFFD5DCE4);
const _shade = PdfColor.fromInt(0xFFF1F7F6);
const _small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
const _normal = pw.TextStyle(fontSize: 10.5);
const _bold = pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold);
const _head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

/// Everything a clinical printout needs about who and when.
class PrintContext {
  final Party patient;
  final Staff? doctor;
  final DateTime date;
  final String lang;
  PrintContext(this.patient, this.doctor, this.date, {String? lang}) : lang = lang ?? app.printLang;

  String t(String key) => app.tIn(lang, key);
  bool get rtl => lang == 'ar';
}

Future<PrintContext> printContext(int partyId, int? staffId, DateTime date) async {
  final p = await Db.party(partyId) ?? Party(kind: 'C', name: '');
  final d = await Db.staffMember(staffId);
  return PrintContext(p, d, date);
}

pw.Widget _letterhead(PrintContext c, pw.Font title) {
  final logo = logoImage();
  final store = app.storeName.isEmpty ? c.t('app') : app.storeName;
  final doc = c.doctor;
  return pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(store, style: pw.TextStyle(font: title, fontSize: 18, color: _accent)),
          if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: _bold.copyWith(color: _accent)),
          if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: _small),
          if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: _small),
        ]),
      ),
      if (logo != null)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12),
          child: pw.Image(logo, height: 70, width: 120, fit: pw.BoxFit.contain),
        )
      else
        pw.SizedBox(width: 20),
      pw.Expanded(
        child: doc == null
            ? pw.SizedBox()
            : pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('${c.t('dr')} ${doc.name}', style: pw.TextStyle(font: title, fontSize: 16, color: _accent)),
                if ((doc.specialty ?? '').isNotEmpty) pw.Text(doc.specialty!, style: _bold),
                if ((doc.license ?? '').isNotEmpty) pw.Text('${c.t('license_no')}: ${doc.license}', style: _small),
              ]),
      ),
    ]),
    pw.SizedBox(height: 10),
    pw.Container(height: 2, color: _accent),
  ]);
}

pw.Widget _titleBand(String text, pw.Font title) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 10),
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: _shade, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(text, style: pw.TextStyle(font: title, fontSize: 17, color: _accent)),
    );

pw.Widget _patientBox(PrintContext c, {String? extra}) {
  final p = c.patient;
  pw.Widget kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
          pw.Text('$k: ', style: _small),
          pw.Flexible(child: pw.Text(v, style: _bold)),
        ]),
      );
  final age = ageText(p.dob, c.date, c.lang);
  final gender = p.gender == null ? '' : c.t(p.gender == 'M' ? 'male' : 'female');
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          flex: 3,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            kv(c.t('patient'), p.name),
            if (age.isNotEmpty || gender.isNotEmpty)
              kv('${c.t('age')} / ${c.t('gender')}', [age, gender].where((e) => e.isNotEmpty).join('  •  ')),
            if ((p.nationalId ?? '').isNotEmpty) kv(c.t('national_id'), p.nationalId!),
          ]),
        ),
        pw.Expanded(
          flex: 2,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            kv(c.t('date'), app.date(c.date)),
            if ((p.fileNo ?? '').isNotEmpty) kv(c.t('file_no'), p.fileNo!),
            if (p.insurerName != null) kv(c.t('insurer'), p.insurerName!),
          ]),
        ),
      ]),
      if (extra != null && extra.isNotEmpty) kv(c.t('diagnosis'), extra),
      if ((p.allergies ?? '').isNotEmpty)
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 4),
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.red, width: 1)),
          child: pw.Text('${c.t('allergies')}: ${p.allergies}',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.red)),
        ),
    ]),
  );
}

pw.Widget _signature(PrintContext c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 36),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Container(width: 180, height: 0.8, color: PdfColors.grey600),
            pw.SizedBox(height: 3),
            pw.Text(c.t('doctor_signature'), style: _small),
            if (c.doctor != null) pw.Text('${c.t('dr')} ${c.doctor!.name}', style: _bold),
          ]),
        ),
        pw.Container(
          width: 110,
          height: 70,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(c.t('stamp'), style: _small),
        ),
      ]),
    );

Future<Uint8List> _page(PrintContext c, String heading, List<pw.Widget> Function(pw.Font title) body,
    {String? diagnosis}) async {
  final font = await cairoFont();
  final title = await _titleFont(c.lang);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: heading);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
    textDirection: c.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (ctx) => ctx.pageNumber == 1 ? pw.SizedBox() : pw.Text('${c.patient.name}  •  $heading', style: _small),
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: _small)),
        pw.Text(c.t('page'), style: _small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: _small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      _letterhead(c, title),
      _titleBand(heading, title),
      _patientBox(c, extra: diagnosis),
      pw.SizedBox(height: 12),
      ...body(title),
      _signature(c),
    ],
  ));
  return doc.save();
}

pw.Widget _section(String label, String? text) => (text ?? '').trim().isEmpty
    ? pw.SizedBox()
    : pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 10),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(label, style: _bold.copyWith(color: _accent)),
          pw.SizedBox(height: 2),
          pw.Text(text!.trim(), style: _normal),
        ]),
      );

/// The prescription: one row a medicine with its dose, how often and how long.
Future<Uint8List> prescriptionPdf(Prescription rx, {PrintContext? context}) async {
  final c = context ?? await printContext(rx.partyId, rx.staffId, rx.date);
  pw.Widget cell(String text, {int flex = 2, pw.TextStyle? style}) => pw.Expanded(
        flex: flex,
        child: pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: pw.Text(text, style: style ?? _normal),
        ),
      );
  return _page(c, c.t('prescription'), diagnosis: rx.diagnosis, (title) => [
        pw.Text('Rx', style: pw.TextStyle(fontSize: 22, color: _accent, fontWeight: pw.FontWeight.bold)),
        pw.Container(
          color: _accent,
          child: pw.Row(children: [
            cell('#', flex: 1, style: _head),
            cell(c.t('medicine'), flex: 7, style: _head),
            cell(c.t('dose'), flex: 3, style: _head),
            cell(c.t('frequency'), flex: 4, style: _head),
            cell(c.t('rx_duration'), flex: 3, style: _head),
          ]),
        ),
        for (var i = 0; i < rx.items.length; i++)
          pw.Container(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _shade : null,
              border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
            ),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              cell('${i + 1}', flex: 1),
              pw.Expanded(
                flex: 7,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text(rx.items[i].drug, style: _bold, textDirection: _dirOf(rx.items[i].drug)),
                    if ([rx.items[i].route, rx.items[i].instructions].any((e) => (e ?? '').isNotEmpty))
                      pw.Text(
                          [rx.items[i].route, rx.items[i].instructions].where((e) => (e ?? '').isNotEmpty).join('  •  '),
                          style: _small),
                  ]),
                ),
              ),
              cell(rx.items[i].dose ?? '', flex: 3),
              cell(rx.items[i].frequency ?? '', flex: 4),
              cell(rx.items[i].duration ?? '', flex: 3),
            ]),
          ),
        pw.SizedBox(height: 12),
        _section(c.t('note'), rx.note),
      ]);
}

/// Drug names are usually Latin: keep them left to right in an Arabic page.
pw.TextDirection? _dirOf(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? null : pw.TextDirection.ltr;

String vitalsLine(Visit v, String Function(String) t) {
  String n(double x) => app.number(x);
  final b = bmi(v.weight, v.height);
  return [
    if (v.temp != null) '${t('v_temp')} ${n(v.temp!)} °C',
    if (v.sys != null && v.dia != null) '${t('v_bp')} ${n(v.sys!)}/${n(v.dia!)}',
    if (v.pulse != null) '${t('v_pulse')} ${n(v.pulse!)}',
    if (v.resp != null) '${t('v_resp')} ${n(v.resp!)}',
    if (v.spo2 != null) '${t('v_spo2')} ${n(v.spo2!)}%',
    if (v.weight != null) '${t('v_weight')} ${n(v.weight!)} kg',
    if (v.height != null) '${t('v_height')} ${n(v.height!)} cm',
    if (b != null) 'BMI $b',
    if (v.glucose != null) '${t('v_glucose')} ${n(v.glucose!)}',
  ].join('   •   ');
}

/// A medical report of a visit, for the patient, their employer or another doctor.
Future<Uint8List> medicalReportPdf(Visit v) async {
  final c = await printContext(v.partyId, v.staffId, v.date);
  final diagnosis = [v.diagnosis, if ((v.icd ?? '').isNotEmpty) '(${v.icd})'].whereType<String>().join(' ');
  return _page(c, c.t('medical_report'), (title) => [
        _section(c.t('complaint'), v.complaint),
        _section(c.t('history'), v.history),
        _section(c.t('exam'), v.exam),
        _section(c.t('vitals'), vitalsLine(v, c.t)),
        _section(c.t('diagnosis'), diagnosis),
        _section(c.t('plan'), v.plan),
        if (v.followUp != null) _section(c.t('follow_up'), app.date(v.followUp!)),
      ]);
}

/// A request for laboratory tests or imaging, one box to tick a line.
Future<Uint8List> labRequestPdf(List<LabOrder> orders, {String? diagnosis}) async {
  final first = orders.first;
  final c = await printContext(first.partyId, first.staffId, first.date);
  pw.Widget group(String kind) {
    final list = orders.where((o) => o.kind == kind).toList();
    if (list.isEmpty) return pw.SizedBox();
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(c.t(kind == 'lab' ? 'lab_tests' : 'imaging'), style: _bold.copyWith(color: _accent, fontSize: 12)),
        pw.SizedBox(height: 4),
        for (final o in list)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Row(children: [
              pw.Container(width: 10, height: 10, decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: pw.Text(o.name, style: _normal)),
            ]),
          ),
      ]),
    );
  }

  final heading = orders.every((o) => o.kind == 'imaging') ? c.t('imaging_request') : c.t('lab_request');
  return _page(c, heading, diagnosis: diagnosis, (title) => [group('lab'), group('imaging')]);
}

/// A lab or imaging result, typed in by the clinic, for the patient.
Future<Uint8List> labResultPdf(LabOrder o) async {
  final c = await printContext(o.partyId, o.staffId, o.resultDate ?? o.date);
  return _page(c, c.t(o.kind == 'lab' ? 'lab_result' : 'imaging_result'), (title) => [
        _section(o.name, o.result),
      ]);
}

/// Every clinic paper opens in the preview first; print or share from there.
Future<void> printPdf(Uint8List bytes, String name, {String? title}) => previewPdf(bytes, name, title: title);

Future<void> sharePdf(Uint8List bytes, String name) => Printing.sharePdf(bytes: bytes, filename: '$name.pdf');

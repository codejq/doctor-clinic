import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// Age in whole years and the months after them, on [now] (today by default).
(int, int) ageOf(DateTime dob, [DateTime? now]) {
  final n = now ?? DateTime.now();
  var months = (n.year - dob.year) * 12 + n.month - dob.month;
  if (n.day < dob.day) months--;
  if (months < 0) months = 0;
  return (months ~/ 12, months % 12);
}

/// "34 years", or "1 year 3 months" and "7 months" for small children.
String ageText(DateTime? dob, [DateTime? now, String? lang]) {
  if (dob == null) return '';
  String t(String k) => lang == null ? tr(k) : app.tIn(lang, k);
  final (y, m) = ageOf(dob, now);
  if (y >= 3) return '$y ${t('years')}';
  if (y == 0) return '$m ${t('months')}';
  return m == 0 ? '$y ${t('years')}' : '$y ${t('years')} $m ${t('months')}';
}

/// Body mass index from kg and cm, to one decimal; null without both.
double? bmi(double? weightKg, double? heightCm) {
  if (weightKg == null || heightCm == null || weightKg <= 0 || heightCm <= 0) return null;
  final m = heightCm / 100;
  return (weightKg / (m * m) * 10).roundToDouble() / 10;
}

/// Splits a bill [total] between the insurance company, which pays
/// [coverage] percent, and the patient, whose part is at most [cap]
/// (0 = no limit). Returns (insurance, patient).
(double, double) insuranceSplit(double total, double coverage, double cap) {
  if (total <= 0) return (0, 0);
  final pct = coverage.clamp(0, 100).toDouble();
  var patient = r2(total * (100 - pct) / 100);
  if (cap > 0 && patient > cap) patient = r2(cap);
  return (r2(total - patient), patient);
}

/// A Saudi national ID: 10 digits starting with 1 (an iqama starts with 2).
bool isSaudiNationalId(String? id) => RegExp(r'^1\d{9}$').hasMatch((id ?? '').trim());

/// A Saudi or resident ID passes the Luhn-style check of the National
/// Information Center.
bool validSaudiIdChecksum(String id) {
  if (!RegExp(r'^[12]\d{9}$').hasMatch(id)) return false;
  var sum = 0;
  for (var i = 0; i < 10; i++) {
    var d = int.parse(id[i]);
    if (i.isEven) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}

/// Whether a bill for [p] is zero-rated: Saudi private healthcare for a
/// citizen with a national ID, when the clinic uses that rule.
bool zeroRatedFor(Party? p, {required bool rule}) =>
    rule && p != null && p.isPatient && p.nationality == 'SA' && isSaudiNationalId(p.nationalId);

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(day.year, day.month, day.day, h, m);
}

/// Whether [start]..[start]+[minutes] falls on the doctor's working day and hours.
bool withinHours(Staff s, DateTime start, int minutes) {
  if (!s.days.contains(start.weekday)) return false;
  final from = _at(start, s.from);
  var to = _at(start, s.to);
  if (!to.isAfter(from)) to = to.add(const Duration(days: 1)); // hours past midnight
  final end = start.add(Duration(minutes: minutes));
  return !start.isBefore(from) && !end.isAfter(to);
}

/// The doctor of a new record: the clinic's doctor in single-doctor mode.
Future<Staff?> defaultDoctor() async {
  final docs = await Db.doctors();
  if (docs.isEmpty) return null;
  return docs.where((d) => d.id == app.doctorId).firstOrNull ?? docs.first;
}

/// Common ways to take a medicine, in the print language's words.
const frequencies = ['freq_od', 'freq_bid', 'freq_tid', 'freq_qid', 'freq_q8h', 'freq_hs', 'freq_prn', 'freq_stat'];
const routes = ['route_oral', 'route_topical', 'route_inhaled', 'route_im', 'route_iv', 'route_sc', 'route_eye', 'route_ear', 'route_nasal', 'route_rectal'];
const forms = ['form_tab', 'form_cap', 'form_syrup', 'form_inj', 'form_cream', 'form_drops', 'form_inhaler', 'form_supp', 'form_sachet'];

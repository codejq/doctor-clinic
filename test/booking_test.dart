import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:doctor_clinic/booking.dart';
import 'package:doctor_clinic/models.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  // No settings loaded: Arabic is the default language and the built-in
  // message wording is used.
  test('confirmation and reminder fill every field', () {
    final a = Appointment(
      start: DateTime(2026, 12, 9, 16, 5),
      name: 'Ali',
      phone: '0500000000',
      service: 'Haircut',
      staffName: 'Sara',
    );
    final confirm = bookingMessage(a);
    final remind = bookingMessage(a, reminder: true);
    for (final m in [confirm, remind]) {
      expect(m, contains('Ali'));
      expect(m, contains('2026/12/09'));
      expect(m, contains('16:05'));
      expect(m, contains('Haircut'));
      expect(m, contains('Sara'));
      expect(m, isNot(contains('{')));
    }
    expect(confirm, isNot(remind));
  });

  test('a booking without service or staff leaves no gaps', () {
    final m = bookingMessage(Appointment(start: DateTime(2026, 1, 2, 9), name: 'Mona'));
    expect(m, isNot(contains('{')));
    expect(m, isNot(endsWith(' ')));
  });

  test('appointment end time and map round trip', () {
    final a = Appointment(
        start: DateTime(2026, 12, 9, 23, 30),
        minutes: 45,
        name: 'X',
        staffId: 2,
        reminded: true,
        visitType: 'followup',
        queueNo: 7,
        arrived: DateTime(2026, 12, 9, 23, 20));
    expect(a.end, DateTime(2026, 12, 10, 0, 15));
    final b = Appointment.fromMap({...a.toMap(), 'id': 5});
    expect(b.id, 5);
    expect(b.minutes, 45);
    expect(b.staffId, 2);
    expect(b.reminded, isTrue);
    expect(b.status, 'booked');
    expect(b.visitType, 'followup');
    expect(b.queueNo, 7);
    expect(b.arrived, DateTime(2026, 12, 9, 23, 20));
    expect(b.open, isTrue);
  });

  test('a sale line keeps its staff member and commission rate', () {
    final it = SaleItem(name: 'Cut', qty: 1, price: 50, cost: 0, staffId: 3, commissionPct: 12.5);
    final back = SaleItem.fromMap({...it.toMap(), 'staff_name': 'Sara'});
    expect(back.staffId, 3);
    expect(back.commissionPct, 12.5);
    expect(back.staffName, 'Sara');
  });
}

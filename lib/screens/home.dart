import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'expenses.dart';
import 'invoices.dart';
import 'labs.dart';
import 'parties.dart';
import 'patients.dart';
import 'prescriptions.dart';
import 'products.dart';
import 'purchases.dart';
import 'queue.dart';
import 'reports.dart';
import 'sell.dart';
import 'settings.dart';
import 'staff.dart';
import 'visit.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  (int, int, int, double)? _today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await Db.today();
    if (mounted) setState(() => _today = t);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    // Settings may have changed the tiles; today's figures may have changed.
    if (mounted) setState(() {});
    _load();
  }

  Future<void> _newVisit() async {
    final p = await pickPatient(context);
    if (p == null || p.id == null || !mounted) return;
    await _open(VisitScreen(patient: p));
  }

  Widget _stat(IconData icon, Color color, String label, String value, Widget screen) => Expanded(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(screen),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Column(children: [
                Icon(icon, color: color),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
                ),
                Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Each module gets its own colour so the grid is easy to scan.
    final tiles = <(IconData, Color, String, Widget)>[
      (Icons.format_list_numbered_rounded, const Color(0xFF00897B), 'queue', const QueueScreen()),
      (Icons.event_available_rounded, const Color(0xFF7B1FA2), 'appointments', const AppointmentsScreen()),
      (Icons.groups_rounded, const Color(0xFF0288D1), 'patients', const PatientsScreen()),
      (Icons.receipt_long_rounded, const Color(0xFF1565C0), 'sell', const SellScreen()),
      (Icons.medication_rounded, const Color(0xFFD81B60), 'prescriptions', const PrescriptionsScreen()),
      (Icons.biotech_rounded, const Color(0xFF6A1B9A), 'lab_imaging', const LabOrdersScreen()),
      (Icons.request_quote_rounded, const Color(0xFF5E35B1), 'invoices', const InvoicesScreen()),
      (Icons.medical_information_rounded, const Color(0xFF00796B), 'products', const ProductsScreen()),
      (Icons.medical_services_rounded, const Color(0xFF455A64), 'staff', const StaffScreen()),
      (Icons.health_and_safety_rounded, const Color(0xFF2E7D32), 'insurers', const PartiesScreen(kind: 'I')),
      (Icons.account_balance_wallet_rounded, const Color(0xFFC62828), 'expenses', const ExpensesScreen()),
      (Icons.shopping_cart_checkout_rounded, const Color(0xFFEF6C00), 'purchases', const PurchasesScreen()),
      (Icons.local_shipping_rounded, const Color(0xFF6D4C41), 'suppliers', const PartiesScreen(kind: 'S')),
      (Icons.insights_rounded, const Color(0xFF1B5E20), 'reports', const ReportsScreen()),
      (Icons.tune_rounded, const Color(0xFF546E7A), 'settings', const SettingsScreen()),
    ];
    final t = _today;
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newVisit,
        icon: const Icon(Icons.note_add_rounded),
        label: Text(tr('new_visit')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            // Gradient header with the clinic's name and the date.
            Container(
              decoration: const BoxDecoration(
                gradient: blueGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 16, 16, 20),
              child: Row(children: [
                const IconBadge(Icons.local_hospital_rounded, Color(0xFF4DB6AC), size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.storeName.isEmpty ? tr('app') : app.storeName,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: app.lang == 'ar' ? 24 : 20,
                            fontFamily: app.lang == 'ar' ? 'Lalezar' : null,
                            fontWeight: app.lang == 'ar' ? FontWeight.normal : FontWeight.bold)),
                    Text(app.date(DateTime.now()), style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
              ]),
            ),
            if (t != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                child: Row(children: [
                  _stat(Icons.event_rounded, const Color(0xFF7B1FA2), tr('today_appointments'), '${t.$1}',
                      const AppointmentsScreen()),
                  _stat(Icons.hourglass_top_rounded, const Color(0xFF00897B), tr('waiting'), '${t.$2}',
                      const QueueScreen()),
                  _stat(Icons.description_rounded, const Color(0xFF0288D1), tr('today_visits'), '${t.$3}',
                      const PatientsScreen()),
                  _stat(Icons.payments_rounded, const Color(0xFF2E7D32), tr('today_revenue'), app.money(t.$4),
                      const InvoicesScreen()),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: GridView.count(
                crossAxisCount: width > 900 ? 6 : (width > 600 ? 5 : 3),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [
                  for (final t in tiles)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _open(t.$4),
                        // The icon grows with the tile, so wide Windows screens
                        // don't show a small icon in a big empty card.
                        child: LayoutBuilder(builder: (context, c) {
                          final side = c.biggest.shortestSide;
                          final icon = (side * 0.42).clamp(52.0, 96.0);
                          final font = (side * 0.085).clamp(14.0, 18.0);
                          return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            IconBadge(t.$1, t.$2, size: icon),
                            SizedBox(height: icon * 0.16),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(tr(t.$3),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: font)),
                            ),
                          ]);
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

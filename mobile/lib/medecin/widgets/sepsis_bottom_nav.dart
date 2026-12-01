import 'package:flutter/material.dart';
import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/medecin/pages/home_page.dart' show AlertHistoryPage;

class SepsisCareBottomNav extends StatelessWidget {
  const SepsisCareBottomNav({super.key, required this.currentIndex});
  final int currentIndex;

  // 0 Accueil · 1 Historique · 2 Alertes · 3 Patients · 4 Profil
  void _go(BuildContext context, int index) {
    if (index == currentIndex) return;

    if (index == 1) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const AlertHistoryPage()),
        (route) => false,
      );
      return;
    }

    const routes = {0: '/home', 2: '/alerts', 3: '/patients', 4: '/profile'};
    Navigator.pushNamedAndRemoveUntil(context, routes[index]!, (route) => false);
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: SepsisColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: NavigationBar(
        height: 66,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE5F3F1),
        selectedIndex: currentIndex,
        onDestinationSelected: (i) => _go(context, i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.history_rounded), selectedIcon: Icon(Icons.history_rounded), label: 'Historique'),
          NavigationDestination(icon: Icon(Icons.notifications_none_rounded), selectedIcon: Icon(Icons.notifications_rounded), label: 'Alertes'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Patients'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    ),
  );
}
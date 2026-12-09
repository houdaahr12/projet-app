import 'package:flutter/material.dart';
import 'package:mobile/core/theme/colors.dart';

class SepsisCareBottomNav extends StatelessWidget {
  const SepsisCareBottomNav({super.key, required this.currentIndex});
  final int currentIndex;

  // 0 Accueil · 1 Historique · 2 Alertes · 3 Patients · 4 Profil
  void _go(BuildContext context, int index) {
    if (index == currentIndex) return;

    const routes = {
      0: '/home',
      1: '/history',
      2: '/alerts',
      3: '/patients',
      4: '/profile',
    };
    Navigator.pushNamedAndRemoveUntil(context, routes[index]!, (route) => false);
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: SepsisColors.surface,
      border: Border(top: BorderSide(color: SepsisColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (i) => _go(context, i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: 'Accueil',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'Historique',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded),
            selectedIcon: Icon(Icons.notifications_rounded),
            label: 'Alertes',
          ),
          NavigationDestination(
            icon: Icon(Icons.bed_outlined),
            selectedIcon: Icon(Icons.bed_rounded),
            label: 'Patients',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    ),
  );
}
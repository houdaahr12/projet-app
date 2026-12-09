import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_theme.dart';

import 'package:mobile/medecin/pages/home_page.dart';
import 'package:mobile/medecin/pages/alert_history_page.dart';
import 'package:mobile/admin/pages/gestion_medecins.dart';
import 'package:mobile/auth/login_admin.dart';
import 'package:mobile/medecin/pages/alert_details_page.dart';
import 'package:mobile/medecin/pages/alerts_page.dart';
import 'package:mobile/medecin/pages/doctor_profile_page.dart';
import 'package:mobile/medecin/pages/patient_details_page.dart';
import 'package:mobile/medecin/pages/patients_page.dart';
import 'package:mobile/core/splash_page.dart';
import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/core/services/auth_service.dart';
import 'models/patient.dart';
import 'models/patient_alert.dart';
export 'package:mobile/core/theme/colors.dart' show AppColors;
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SepsisCareApp());
}

class SepsisCareApp extends StatelessWidget {
  const SepsisCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SepsisCare',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const StartupGate(),
      routes: {
        '/splash': (_) => const SplashPage(),
        '/home': (_) => const HomePage(),
        '/history': (_) => const AlertHistoryPage(),
        '/alerts': (_) => const AlertsPage(),
        '/patients': (_) => const PatientsPage(),
        '/profile': (_) => const DoctorProfilePage(),
      },
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/alert-details':
            final alert = settings.arguments as PatientAlert;
            return MaterialPageRoute(
              builder: (_) => AlertDetailsPage(alert: alert),
              settings: settings,
            );
          case '/patient-details':
            final patient = settings.arguments as PatientRecord;
            return MaterialPageRoute(
              builder: (_) => PatientDetailsPage(patient: patient),
              settings: settings,
            );
        }
        return null;
      },
    );
  }
}

/// Routes an existing session to the correct workspace.
class AppEntry extends StatefulWidget {
  const AppEntry({super.key});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  bool loading = true;
  String? role;
  String nom = '';

  @override
  void initState() {
    super.initState();
    checkSession();
  }

  Future<void> checkSession() async {
    try {
      final values = await Future.wait([
        AuthService.getToken(),
        AuthService.getRole(),
        AuthService.getUserName(),
      ]);
      final token = values[0];
      final savedRole = values[1];
      final savedName = values[2];
      final hasToken = token != null && token.isNotEmpty;
      final validRole = savedRole == 'admin' || savedRole == 'medecin';

      if (hasToken && !validRole) await AuthService.logout();
      if (!mounted) return;
      setState(() {
        role = hasToken && validRole ? savedRole : null;
        nom = savedName ?? '';
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        role = null;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator(color: AppColors.blue)),
      );
    }
    if (role == 'admin') return const GestionMedecins();
    if (role == 'medecin') return HomePage(userName: nom);
    return const LoginAdmin();
  }
}

class StartupGate extends StatelessWidget {
  const StartupGate({super.key});

  @override
  Widget build(BuildContext context) {
    return SplashPage.alreadyShown ? const AppEntry() : const SplashPage();
  }
}

import 'package:flutter/material.dart';

import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/shared/widgets/motion.dart';
import 'package:mobile/shared/widgets/sepsis_logo.dart';

class LoginForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController identifiantController;
  final TextEditingController passwordController;
  final bool obscurePassword;
  final bool loading;
  final String? erreur;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;

  final VoidCallback? onBiometricLogin;

  const LoginForm({
    super.key,
    required this.formKey,
    required this.identifiantController,
    required this.passwordController,
    required this.obscurePassword,
    required this.loading,
    required this.erreur,
    required this.onToggleObscure,
    required this.onSubmit,
    this.onBiometricLogin,
  });

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: SepsisColors.muted, size: 21),
      suffixIcon: suffix,
      fillColor: SepsisColors.canvas,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: FadeSlideIn(
        dy: 24,
        duration: const Duration(milliseconds: 550),
        child: Container(
          padding: const EdgeInsets.fromLTRB(26, 28, 26, 22),
          decoration: BoxDecoration(
            color: SepsisColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 40,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: SepsisCareLogo()),
                const SizedBox(height: 26),
                const Text(
                  'Connexion',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: SepsisColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Accédez à votre espace sécurisé',
                  style: TextStyle(fontSize: 13, color: SepsisColors.muted),
                ),
                const SizedBox(height: 22),
                TextFormField(
                  controller: identifiantController,
                  textInputAction: TextInputAction.next,
                  decoration: _decoration(
                    'Identifiant',
                    Icons.person_outline_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Saisissez votre identifiant';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  decoration: _decoration(
                    'Mot de passe',
                    Icons.lock_outline_rounded,
                    suffix: IconButton(
                      tooltip: obscurePassword
                          ? 'Afficher le mot de passe'
                          : 'Masquer le mot de passe',
                      onPressed: onToggleObscure,
                      icon: Icon(
                        obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: SepsisColors.muted,
                      ),
                    ),
                  ),
                  onFieldSubmitted: (_) => onSubmit(),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Saisissez votre mot de passe';
                    }
                    return null;
                  },
                ),
                // La bannière d'erreur apparaît en s'agrandissant en douceur
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: erreur == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: SepsisColors.highSoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: SepsisColors.highText,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    erreur!,
                                    style: const TextStyle(
                                      color: SepsisColors.highText,
                                      fontSize: 12.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: loading ? null : onSubmit,
                  style: FilledButton.styleFrom(
                    disabledBackgroundColor:
                        SepsisColors.teal.withValues(alpha: .75),
                    disabledForegroundColor: Colors.white,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: loading
                        ? const SizedBox(
                            key: ValueKey('loading'),
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.2,
                            ),
                          )
                        : const Row(
                            key: ValueKey('label'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Se connecter'),
                              SizedBox(width: 8),
                              Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ),
                  ),
                ),
                if (onBiometricLogin != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: loading ? null : onBiometricLogin,
                    icon: const Icon(Icons.fingerprint_rounded, size: 24),
                    label: const Text("Utiliser l'empreinte"),
                  ),
                ],
                const SizedBox(height: 18),
                const Text(
                  "Compte créé par l'administrateur de votre service",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: SepsisColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

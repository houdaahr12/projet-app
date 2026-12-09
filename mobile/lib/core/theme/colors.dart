import 'package:flutter/material.dart';

/// Palette « Sage & Mist » : source unique des couleurs.
class SepsisColors {
  // Marque
  static const navy = Color(0xFF24403F); // encre : titres, fonds sombres
  static const navySoft = Color(0xFF2F5857);
  static const teal = Color(0xFF2F7774); // couleur primaire
  static const tealDark = Color(0xFF235F5C); // état pressé
  static const accent = Color(0xFF6DB6C9); // graphiques, détails
  static const mint = Color(0xFFBDDBD1); // traits sur fond sombre

  // Neutres (fond chaud, pas de blanc bleuté)
  static const canvas = Color(0xFFF6F5EF);
  static const surface = Color(0xFFFFFFFF);
  static const blueLight = Color(0xFFDCEBE6); // teinte : sélection
  static const muted = Color(0xFF5B6C68);
  static const border = Color(0xFFDFE3DC);

  // Classification : alerte (rouge), surveillance (ambre), normal (vert).
  // Les couleurs *Text servent aux petits textes sur fond *Soft.
  static const high = Color(0xFFC4473F);
  static const highSoft = Color(0xFFF8E3E1);
  static const highText = Color(0xFFA63832);
  static const mid = Color(0xFFB87315);
  static const midSoft = Color(0xFFFBEFD6);
  static const midText = Color(0xFF8F5A0E);
   static const low = Color(0xFF4A8A3A);
  static const lowSoft = Color(0xFFE3EFD9);
  static const lowText = Color(0xFF2F6B2F);
  
  static Color forLevel(String level) {
    switch (level.toLowerCase()) {
      case 'alerte':
      case 'élevé':
      case 'eleve':
      case 'high':
        return high;
      case 'surveillance':
      case 'modéré':
      case 'modere':
      case 'medium':
        return mid;
      case 'normal':
      case 'stable':
      case 'low':
        return low;
      default:
        return muted;
    }
  }

  static Color softForLevel(String level) {
    switch (level.toLowerCase()) {
      case 'alerte':
      case 'élevé':
      case 'eleve':
      case 'high':
        return highSoft;
      case 'surveillance':
      case 'modéré':
      case 'modere':
      case 'medium':
        return midSoft;
      case 'normal':
      case 'stable':
      case 'low':
        return lowSoft;
      default:
        return blueLight;
    }
  }

  /// Couleur lisible pour du petit texte (contraste ≥ 4,5).
  static Color textForLevel(String level) {
    switch (level.toLowerCase()) {
      case 'alerte':
      case 'élevé':
      case 'eleve':
      case 'high':
        return highText;
      case 'surveillance':
      case 'modéré':
      case 'modere':
      case 'medium':
        return midText;
      case 'normal':
      case 'stable':
      case 'low':
        return lowText;
      default:
        return muted;
    }
  }

  /// Le niveau ne repose jamais sur la couleur seule.
  static IconData iconForLevel(String level) {
    switch (level.toLowerCase()) {
      case 'alerte':
      case 'élevé':
      case 'eleve':
      case 'high':
        return Icons.warning_amber_rounded;
      case 'surveillance':
      case 'modéré':
      case 'modere':
      case 'medium':
        return Icons.visibility_rounded;
      case 'normal':
      case 'stable':
      case 'low':
        return Icons.check_circle_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }
}

/// Ancien jeu de couleurs de l'admin : même palette, une seule source.
class AppColors {
  static const navy = SepsisColors.navy;
  static const blue = SepsisColors.teal;
  static const lightBlue = SepsisColors.blueLight;
  static const skyBlue = SepsisColors.accent;
  static const background = SepsisColors.canvas;
  static const backgroundColor = SepsisColors.canvas;
  static const white = Colors.white;
  static const text = SepsisColors.navy;
  static const grey = SepsisColors.muted;
  static const border = SepsisColors.border;
  static const green = SepsisColors.low;
  static const red = SepsisColors.high;
}

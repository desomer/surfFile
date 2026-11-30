/// Illustrations vectorielles SVG minimalistes et monochromes affichées à côté
/// des citations des 4 onglets principaux du `NavigationRail` (`Spec`, `Design`,
/// `Build`, `Run`).
///
/// Chaque SVG est défini sur une teinte neutre (`#000000`) avec différents
/// niveaux d'opacité afin d'être recoloré dynamiquement par
/// `ColorFilter.mode(colorScheme.primary, BlendMode.srcIn)` selon la couleur
/// seed et le thème (clair/sombre) actifs.
library;

/// Catalogue des 4 illustrations SVG inline pour les bannières de citation.
abstract final class QuoteIllustrations {
  /// Illustration de l'onglet **Spec** (découverte métier, Event Storming &
  /// clarté — citation d'Alberto Brandolini).
  static const String spec = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" fill="none">
  <circle cx="60" cy="60" r="44" fill="#000000" fill-opacity="0.07"/>
  <line x1="16" y1="54" x2="104" y2="54" stroke="#000000" stroke-opacity="0.24" stroke-width="1.5" stroke-dasharray="3 4" stroke-linecap="round"/>
  <rect x="20" y="34" width="24" height="24" rx="5" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-opacity="0.55" stroke-width="1.8"/>
  <line x1="26" y1="43" x2="38" y2="43" stroke="#000000" stroke-opacity="0.45" stroke-width="1.8" stroke-linecap="round"/>
  <line x1="26" y1="49" x2="34" y2="49" stroke="#000000" stroke-opacity="0.32" stroke-width="1.8" stroke-linecap="round"/>
  <rect x="46" y="26" width="28" height="28" rx="6" fill="#000000" fill-opacity="0.18" stroke="#000000" stroke-width="2"/>
  <line x1="53" y1="36" x2="67" y2="36" stroke="#000000" stroke-width="2" stroke-linecap="round"/>
  <line x1="53" y1="43" x2="63" y2="43" stroke="#000000" stroke-opacity="0.6" stroke-width="1.8" stroke-linecap="round"/>
  <rect x="78" y="36" width="22" height="22" rx="5" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-opacity="0.55" stroke-width="1.8"/>
  <circle cx="89" cy="47" r="3" fill="#000000" fill-opacity="0.45"/>
  <circle cx="44" cy="54" r="2.2" fill="#000000" fill-opacity="0.55"/>
  <circle cx="76" cy="54" r="2.2" fill="#000000" fill-opacity="0.55"/>
  <circle cx="56" cy="76" r="14" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-width="2.2"/>
  <circle cx="56" cy="76" r="5" fill="#000000" fill-opacity="0.28"/>
  <line x1="66.5" y1="86.5" x2="77" y2="97" stroke="#000000" stroke-width="2.6" stroke-linecap="round"/>
  <path d="M90 73 L91.8 77.2 L96 79 L91.8 80.8 L90 85 L88.2 80.8 L84 79 L88.2 77.2 Z" fill="#000000" fill-opacity="0.65"/>
</svg>
''';

  /// Illustration de l'onglet **Design** (loi de Gall & architecture hexagonale
  /// modulaire — citation de John Gall).
  static const String design = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" fill="none">
  <circle cx="60" cy="60" r="43" fill="#000000" fill-opacity="0.06" stroke="#000000" stroke-opacity="0.22" stroke-width="1.5" stroke-dasharray="3 4"/>
  <line x1="60" y1="42" x2="60" y2="28" stroke="#000000" stroke-opacity="0.45" stroke-width="1.8" stroke-linecap="round"/>
  <line x1="75.5" y1="69" x2="87" y2="75.5" stroke="#000000" stroke-opacity="0.45" stroke-width="1.8" stroke-linecap="round"/>
  <line x1="44.5" y1="69" x2="33" y2="75.5" stroke="#000000" stroke-opacity="0.45" stroke-width="1.8" stroke-linecap="round"/>
  <polygon points="60,40 77,50 77,70 60,80 43,70 43,50" fill="#000000" fill-opacity="0.18" stroke="#000000" stroke-width="2.2" stroke-linejoin="round"/>
  <polygon points="60,49 69,54.5 69,65.5 60,71 51,65.5 51,54.5" fill="#000000" fill-opacity="0.14" stroke="#000000" stroke-opacity="0.45" stroke-width="1.4" stroke-linejoin="round"/>
  <circle cx="60" cy="60" r="3.2" fill="#000000"/>
  <polygon points="60,14 70,20 70,31 60,37 50,31 50,20" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-opacity="0.72" stroke-width="1.8" stroke-linejoin="round"/>
  <polygon points="94,72 104,78 104,89 94,95 84,89 84,78" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-opacity="0.72" stroke-width="1.8" stroke-linejoin="round"/>
  <polygon points="26,72 36,78 36,89 26,95 16,89 16,78" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-opacity="0.72" stroke-width="1.8" stroke-linejoin="round"/>
  <circle cx="94" cy="40" r="2.6" fill="#000000" fill-opacity="0.35"/>
  <circle cx="26" cy="40" r="2.6" fill="#000000" fill-opacity="0.35"/>
  <circle cx="60" cy="100" r="2.6" fill="#000000" fill-opacity="0.35"/>
</svg>
''';

  /// Illustration de l'onglet **Build** (blocs modulaires et changement facile —
  /// citation de Kent Beck).
  static const String build = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" fill="none">
  <circle cx="60" cy="60" r="44" fill="#000000" fill-opacity="0.07"/>
  <rect x="26" y="34" width="26" height="26" rx="6" fill="#000000" fill-opacity="0.12" stroke="#000000" stroke-opacity="0.7" stroke-width="1.9"/>
  <rect x="26" y="66" width="26" height="26" rx="6" fill="#000000" fill-opacity="0.16" stroke="#000000" stroke-width="2"/>
  <rect x="58" y="66" width="26" height="26" rx="6" fill="#000000" fill-opacity="0.12" stroke="#000000" stroke-opacity="0.7" stroke-width="1.9"/>
  <path d="M36 75 L32 79 L36 83" stroke="#000000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M42 75 L46 79 L42 83" stroke="#000000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="58" y="34" width="26" height="26" rx="6" stroke="#000000" stroke-opacity="0.32" stroke-width="1.6" stroke-dasharray="3 3"/>
  <rect x="70" y="20" width="26" height="26" rx="6" fill="#000000" fill-opacity="0.22" stroke="#000000" stroke-width="2.2"/>
  <circle cx="83" cy="33" r="3.2" fill="#000000"/>
  <path d="M74 49 L67 56" stroke="#000000" stroke-opacity="0.65" stroke-width="1.8" stroke-linecap="round"/>
  <path d="M67 51 L67 56 L72 56" stroke="#000000" stroke-opacity="0.65" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M99 56 L100.6 59.8 L104.4 61.4 L100.6 63 L99 66.8 L97.4 63 L93.6 61.4 L97.4 59.8 Z" fill="#000000" fill-opacity="0.6"/>
</svg>
''';

  /// Illustration de l'onglet **Run** (exploitation, exécution & observabilité —
  /// citation de Werner Vogels).
  static const String run = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" fill="none">
  <circle cx="60" cy="60" r="44" fill="#000000" fill-opacity="0.07"/>
  <circle cx="60" cy="54" r="24" fill="#000000" fill-opacity="0.10" stroke="#000000" stroke-opacity="0.7" stroke-width="2"/>
  <circle cx="60" cy="54" r="32" stroke="#000000" stroke-opacity="0.24" stroke-width="1.5" stroke-dasharray="4 4"/>
  <polygon points="53,42 53,66 73,54" fill="#000000" fill-opacity="0.22" stroke="#000000" stroke-width="2" stroke-linejoin="round"/>
  <path d="M22 92 H36 L43 82 L51 100 L60 85 L68 95 L75 92 H98" stroke="#000000" stroke-opacity="0.75" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="94" cy="28" r="3.2" fill="#000000" fill-opacity="0.55"/>
  <circle cx="26" cy="30" r="2.4" fill="#000000" fill-opacity="0.35"/>
</svg>
''';
}

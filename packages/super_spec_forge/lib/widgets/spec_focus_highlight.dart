/// Enveloppe de mise en évidence temporaire ([SpecFocusHighlight]) : fait défiler
/// automatiquement la vue jusqu'à l'élément ciblé (`Scrollable.ensureVisible`) puis
/// le fait clignoter par un halo pulsé pendant 3 secondes.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Enveloppe tout widget cible d'un saut contextuel (règle RG, étape Event Storming,
/// objet métier, route ou écran) pour assurer :
/// 1. le défilement automatique jusqu'à l'élément ;
/// 2. un clignotement visuel net pendant [duration] (3 secondes par défaut).
class SpecFocusHighlight extends StatefulWidget {
  /// Crée une enveloppe de mise en évidence temporaire.
  const SpecFocusHighlight({
    required this.active,
    required this.revision,
    required this.child,
    this.duration = const Duration(seconds: 3),
    this.scrollDuration = const Duration(milliseconds: 320),
    this.alignment = 0.25,
    this.borderRadius = 12,
    this.pulseCount = 5,
    this.autoScroll = true,
    super.key,
  });

  /// Vrai si cet élément est la cible active du dernier saut contextuel.
  final bool active;

  /// Numéro de révision monotone du déclencheur (évite de relancer l'animation
  /// lors de reconstructions ordinaires sans nouveau saut).
  final int revision;

  /// Contenu enveloppé.
  final Widget child;

  /// Durée totale du clignotement (3 secondes par défaut).
  final Duration duration;

  /// Durée de l'animation de défilement vers l'élément.
  final Duration scrollDuration;

  /// Position cible dans le viewport (`0.0` = haut/gauche, `0.5` = centre).
  final double alignment;

  /// Rayon d'arrondi de la bordure de mise en évidence.
  final double borderRadius;

  /// Nombre de pulsations complètes sur [duration].
  final int pulseCount;

  /// Défile automatiquement jusqu'au widget via `Scrollable.ensureVisible`.
  final bool autoScroll;

  @override
  State<SpecFocusHighlight> createState() => SpecFocusHighlightState();
}

/// État public de [SpecFocusHighlight] (expose [isHighlighting] pour les tests).
class SpecFocusHighlightState extends State<SpecFocusHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  int _handledRevision = 0;

  /// Vrai tant que l'animation de clignotement de 3 secondes est en cours.
  bool get isHighlighting => _controller.isAnimating;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {});
        }
      });
    _triggerIfNeeded();
  }

  @override
  void didUpdateWidget(covariant SpecFocusHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    _triggerIfNeeded();
  }

  void _triggerIfNeeded() {
    if (!widget.active ||
        widget.revision <= 0 ||
        widget.revision == _handledRevision) {
      return;
    }
    _handledRevision = widget.revision;
    _controller.forward(from: 0.0);
    if (!widget.autoScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scrollable = Scrollable.maybeOf(context);
      if (scrollable == null) return;
      Scrollable.ensureVisible(
        context,
        duration: widget.scrollDuration,
        curve: Curves.easeOutCubic,
        alignment: widget.alignment,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        if (!_controller.isAnimating) {
          return child!;
        }
        final t = _controller.value;
        final wave =
            0.5 - 0.5 * math.cos(t * 2.0 * math.pi * widget.pulseCount);
        final fadeOut = t > 0.85 ? ((1.0 - t) / 0.15).clamp(0.0, 1.0) : 1.0;
        final intensity = (wave * fadeOut).clamp(0.0, 1.0);
        return DecoratedBox(
          key: const ValueKey('spec-focus-highlight-active'),
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            color: colors.primary.withValues(alpha: 0.16 * intensity),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.95 * intensity),
              width: 2.2,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.primary.withValues(alpha: 0.32 * intensity),
                blurRadius: 12.0 * intensity,
                spreadRadius: 1.0 * intensity,
              ),
            ],
          ),
          child: child,
        );
      },
    );
  }
}

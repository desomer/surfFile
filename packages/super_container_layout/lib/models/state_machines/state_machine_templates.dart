/// Modèles prêts à l'emploi ([StateMachineTemplates]) illustrant les 4 grands
/// patterns d'états transitoires front-end et gardes de navigation.
///
/// Fournit :
/// 1. Connexion bloquante multi-étapes (`authFlow`) + garde `canActivate` ;
/// 2. Garde de sortie sur formulaire modifié (`formExitGuard`) + `canDeactivate` ;
/// 3. Hydratation post-navigation (`dataHydration`) ;
/// 4. Transition optimiste avec rollback (`optimisticAction`).
library;

import 'package:flutter/foundation.dart' show immutable;

import 'state_machine_models.dart';

/// Descripteur d'un template de machine à états prêt à l'emploi.
@immutable
class StateMachineTemplateDescriptor {
  /// Crée un descripteur de template.
  const StateMachineTemplateDescriptor({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.buildMachine,
    this.buildDefaultGuard,
  });

  /// Identifiant unique du template.
  final String id;

  /// Titre affiché dans le sélecteur de modèles.
  final String title;

  /// Explication courte du pattern UX/architecture couvert.
  final String subtitle;

  /// Catégorie affichée en badge.
  final String category;

  /// Fabrique la [StateMachineConfig] pré-positionnée pour le canvas.
  final StateMachineConfig Function({String? customId}) buildMachine;

  /// Fabrique optionnellement une [RouteGuardBinding] associée au modèle.
  final RouteGuardBinding Function(String machineId)? buildDefaultGuard;
}

/// Catalogue des templates d'architecture front-end prêts à l'emploi.
abstract final class StateMachineTemplates {
  /// Liste ordonnée de tous les templates disponibles dans l'éditeur.
  static final List<StateMachineTemplateDescriptor> all =
      List<StateMachineTemplateDescriptor>.unmodifiable(<
        StateMachineTemplateDescriptor
      >[
        StateMachineTemplateDescriptor(
          id: 'blocking_auth',
          title: 'Connexion bloquante multi-étapes',
          subtitle:
              'POST /login → chargement profil/droits → redirection (timeout, annulation, verrouillage UI, garde canActivate).',
          category: 'Authentification',
          buildMachine: blockingAuthFlow,
          buildDefaultGuard: (machineId) => RouteGuardBinding(
            id: 'guard_auth_$machineId',
            name: 'Authentification requise',
            description:
                'Redirige vers /login?returnUrl=... si la session n’est pas authentifiée.',
            routePattern: '/dashboard*',
            phase: RouteGuardPhase.canActivate,
            machineId: machineId,
            allowStates: const <String>['authenticated'],
            redirectStates: const <String>[
              'idle',
              'auth_error',
              'context_error',
              'timed_out',
            ],
            redirectPath: '/login',
            appendReturnUrl: true,
            fallbackDecision: RouteGuardDecision.redirect,
          ),
        ),
        StateMachineTemplateDescriptor(
          id: 'unsaved_form_guard',
          title: 'Formulaire non sauvegardé (canDeactivate)',
          subtitle:
              'Intercepte la navigation sortante, mémorise pendingTarget et ouvre une confirmation (Rester / Quitter / Sauvegarder).',
          category: 'Garde de sortie',
          buildMachine: unsavedFormExitGuard,
          buildDefaultGuard: (machineId) => RouteGuardBinding(
            id: 'guard_dirty_$machineId',
            name: 'Confirmation avant sortie',
            description:
                'Demande confirmation si le formulaire contient des modifications non enregistrées.',
            routePattern: '/edition*',
            phase: RouteGuardPhase.canDeactivate,
            machineId: machineId,
            triggerEvent: 'ATTEMPT_LEAVE',
            allowStates: const <String>['clean', 'leaving'],
            denyStates: const <String>['dirty'],
            timeoutMs: 30000,
            fallbackDecision: RouteGuardDecision.deny,
          ),
        ),
        StateMachineTemplateDescriptor(
          id: 'post_nav_hydration',
          title: 'Hydratation post-navigation',
          subtitle:
              'Sépare la route de la maturité des données (loading / ready / stale / error) avec rafraîchissement et retry.',
          category: 'Données',
          buildMachine: postNavigationHydration,
        ),
        StateMachineTemplateDescriptor(
          id: 'optimistic_rollback',
          title: 'Transition optimiste avec rollback',
          subtitle:
              'Bascule immédiate puis réconciliation en arrière-plan (correlationId) avec rollback et notification en cas d’échec.',
          category: 'Optimiste',
          buildMachine: optimisticRollbackFlow,
        ),
      ]);

  /// Machine 1 : Connexion bloquante multi-étapes (idle → submitting_credentials → loading_context → redirecting → authenticated).
  static StateMachineConfig blockingAuthFlow({String? customId}) =>
      StateMachineConfig(
        id: customId ?? 'authFlow',
        name: 'Connexion bloquante multi-étapes',
        description:
            'Modélise la chaîne POST /login → profil & permissions → redirection avec verrouillage UI, timeout et annulation.',
        initial: 'idle',
        context: const <String, Object?>{
          'attempts': 0,
          'returnUrl': '/dashboard',
          'errorMessage': '',
          'hasPermissions': false,
        },
        guards: <String, StateGuardDefinition>{
          'canRetry': StateGuardDefinition(
            id: 'canRetry',
            name: 'Moins de 3 tentatives',
            expression: 'context.attempts < 3',
          ),
          'hasPermissions': StateGuardDefinition(
            id: 'hasPermissions',
            name: 'Permissions chargées',
            expression: 'context.hasPermissions == true',
          ),
        },
        actors: <String, StateActorDefinition>{
          'authenticateUser': StateActorDefinition(
            id: 'authenticateUser',
            name: 'POST /login',
            description: 'Vérifie les identifiants auprès du serveur.',
            kind: StateActorKind.delayMock,
            delayMs: 1200,
            mockOutput: const <String, Object?>{'token': 'jwt_demo_token'},
          ),
          'fetchUserContext': StateActorDefinition(
            id: 'fetchUserContext',
            name: 'GET /me & permissions',
            description: 'Charge le profil, les rôles et les préférences critiques.',
            kind: StateActorKind.delayMock,
            delayMs: 900,
            mockOutput: const <String, Object?>{
              'hasPermissions': true,
              'role': 'architect',
            },
          ),
        },
        states: <String, StateNodeConfig>{
          'idle': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Formulaire de connexion prêt à recevoir les identifiants.',
            routePath: '/login',
            tags: const <String>['unauthenticated', 'formEditable'],
            on: <String, List<StateTransitionConfig>>{
              'SUBMIT_LOGIN': <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'submitting_credentials',
                  guard: 'canRetry',
                  actions: <StateActionConfig>[
                    StateActionConfig.assign(
                      const <String, Object?>{'errorMessage': ''},
                      description: 'Effacer l’erreur précédente',
                    ),
                  ],
                ),
              ],
            },
          ),
          'submitting_credentials': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description:
                'Authentification en cours : formulaire verrouillé, double clic ignoré.',
            blockingMessage: 'Vérification des identifiants…',
            cancellable: true,
            tags: const <String>['loading', 'blocking', 'canCancel'],
            invoke: <StateInvokeConfig>[
              StateInvokeConfig(
                id: 'loginCall',
                src: 'authenticateUser',
                onDone: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'loading_context'),
                ],
                onError: <StateTransitionConfig>[
                  StateTransitionConfig(
                    target: 'auth_error',
                    actions: <StateActionConfig>[
                      StateActionConfig.assign(
                        const <String, Object?>{
                          'errorMessage': 'Identifiants invalides ou serveur indisponible.',
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
            after: <int, List<StateTransitionConfig>>{
              10000: <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'timed_out',
                  description: 'Expiration réseau après 10s',
                ),
              ],
            },
            on: <String, List<StateTransitionConfig>>{
              'CANCEL_TRANSITION': <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'idle',
                  description: 'Annulation utilisateur (invalide la réponse tardive)',
                ),
              ],
            },
          ),
          'loading_context': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description:
                'Chargement du profil utilisateur et des droits avant d’ouvrir le tableau de bord.',
            blockingMessage: 'Chargement du profil et des droits…',
            cancellable: true,
            tags: const <String>['loading', 'blocking'],
            invoke: <StateInvokeConfig>[
              StateInvokeConfig(
                id: 'permissionsCall',
                src: 'fetchUserContext',
                onDone: <StateTransitionConfig>[
                  StateTransitionConfig(
                    target: 'redirecting',
                    actions: <StateActionConfig>[
                      StateActionConfig.assign(
                        const <String, Object?>{'hasPermissions': true},
                      ),
                    ],
                  ),
                ],
                onError: <StateTransitionConfig>[
                  StateTransitionConfig(
                    target: 'context_error',
                    actions: <StateActionConfig>[
                      StateActionConfig.assign(
                        const <String, Object?>{
                          'errorMessage': 'Impossible de charger les permissions.',
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
            after: <int, List<StateTransitionConfig>>{
              8000: <StateTransitionConfig>[
                StateTransitionConfig(target: 'timed_out'),
              ],
            },
            on: <String, List<StateTransitionConfig>>{
              'CANCEL_TRANSITION': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
          'redirecting': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description: 'Redirection finale vers l’écran cible (returnUrl).',
            blockingMessage: 'Ouverture de l’espace…',
            tags: const <String>['loading', 'redirecting'],
            entry: <StateActionConfig>[
              StateActionConfig.navigate(
                '/dashboard',
                description: 'Naviguer vers le tableau de bord',
              ),
            ],
            always: <StateTransitionConfig>[
              StateTransitionConfig(
                target: 'authenticated',
                guard: 'hasPermissions',
              ),
            ],
          ),
          'authenticated': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Session active avec profil et droits résolus.',
            routePath: '/dashboard',
            tags: const <String>['authenticated'],
            on: <String, List<StateTransitionConfig>>{
              'LOGOUT': <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'idle',
                  actions: <StateActionConfig>[
                    StateActionConfig.assign(
                      const <String, Object?>{'hasPermissions': false},
                    ),
                    StateActionConfig.navigate('/login'),
                  ],
                ),
              ],
              'SESSION_EXPIRED': <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'idle',
                  actions: <StateActionConfig>[
                    StateActionConfig.assign(
                      const <String, Object?>{
                        'hasPermissions': false,
                        'errorMessage': 'Session expirée, veuillez vous reconnecter.',
                      },
                    ),
                    StateActionConfig.navigate('/login'),
                  ],
                ),
              ],
            },
          ),
          'auth_error': StateNodeConfig(
            kind: StateSemanticKind.error,
            description: 'Échec d’authentification avec possibilité de réessayer.',
            tags: const <String>['error', 'formEditable'],
            on: <String, List<StateTransitionConfig>>{
              'RETRY': <StateTransitionConfig>[
                StateTransitionConfig(target: 'submitting_credentials'),
              ],
              'RESET': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
          'context_error': StateNodeConfig(
            kind: StateSemanticKind.error,
            description: 'Échec du chargement des droits après authentification.',
            tags: const <String>['error'],
            on: <String, List<StateTransitionConfig>>{
              'RETRY': <StateTransitionConfig>[
                StateTransitionConfig(target: 'loading_context'),
              ],
              'LOGOUT': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
          'timed_out': StateNodeConfig(
            kind: StateSemanticKind.error,
            description: 'La requête a dépassé le délai maximal autorisé.',
            tags: const <String>['error', 'timeout'],
            on: <String, List<StateTransitionConfig>>{
              'RETRY': <StateTransitionConfig>[
                StateTransitionConfig(target: 'submitting_credentials'),
              ],
              'RESET': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
        },
        editorLayout: const <String, StateNodePosition>{
          'idle': StateNodePosition(60, 180),
          'submitting_credentials': StateNodePosition(330, 180),
          'loading_context': StateNodePosition(620, 180),
          'redirecting': StateNodePosition(900, 180),
          'authenticated': StateNodePosition(1160, 180),
          'auth_error': StateNodePosition(330, 390),
          'context_error': StateNodePosition(620, 390),
          'timed_out': StateNodePosition(475, 40),
        },
      );

  /// Machine 2 : Garde de sortie sur formulaire non sauvegardé (`canDeactivate`).
  static StateMachineConfig unsavedFormExitGuard({String? customId}) =>
      StateMachineConfig(
        id: customId ?? 'formExitGuard',
        name: 'Garde de sortie — Formulaire modifié',
        description:
            'Suspend la navigation sortante lorsqu’un formulaire est modifié et mémorise pendingTarget jusqu’à confirmation.',
        initial: 'clean',
        context: const <String, Object?>{'pendingTarget': ''},
        actors: <String, StateActorDefinition>{
          'saveFormChanges': StateActorDefinition(
            id: 'saveFormChanges',
            name: 'Sauvegarder le formulaire',
            kind: StateActorKind.delayMock,
            delayMs: 800,
          ),
        },
        states: <String, StateNodeConfig>{
          'clean': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Aucune modification non enregistrée.',
            tags: const <String>['canLeave'],
            on: <String, List<StateTransitionConfig>>{
              'FORM_CHANGED': <StateTransitionConfig>[
                StateTransitionConfig(target: 'dirty'),
              ],
            },
          ),
          'dirty': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Modifications locales non sauvegardées.',
            tags: const <String>['unsaved'],
            on: <String, List<StateTransitionConfig>>{
              'SAVE': <StateTransitionConfig>[
                StateTransitionConfig(target: 'saving'),
              ],
              'DISCARD': <StateTransitionConfig>[
                StateTransitionConfig(target: 'clean'),
              ],
              'ATTEMPT_LEAVE': <StateTransitionConfig>[
                StateTransitionConfig(target: 'confirming_exit'),
              ],
            },
          ),
          'confirming_exit': StateNodeConfig(
            kind: StateSemanticKind.confirming,
            description:
                'Confirmation bloquante : Rester, Quitter sans enregistrer ou Sauvegarder puis quitter.',
            blockingMessage: 'Vous avez des modifications non enregistrées.',
            cancellable: true,
            tags: const <String>['modalOpen', 'blocking'],
            on: <String, List<StateTransitionConfig>>{
              'STAY': <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'dirty',
                  actions: <StateActionConfig>[
                    StateActionConfig.assign(
                      const <String, Object?>{'pendingTarget': ''},
                    ),
                  ],
                ),
              ],
              'CONFIRM_LEAVE': <StateTransitionConfig>[
                StateTransitionConfig(target: 'leaving'),
              ],
              'SAVE_AND_LEAVE': <StateTransitionConfig>[
                StateTransitionConfig(target: 'saving_before_leave'),
              ],
            },
            after: <int, List<StateTransitionConfig>>{
              30000: <StateTransitionConfig>[
                StateTransitionConfig(target: 'dirty'),
              ],
            },
          ),
          'saving': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description: 'Enregistrement en cours sans quitter l’écran.',
            blockingMessage: 'Enregistrement…',
            tags: const <String>['loading', 'blocking'],
            invoke: <StateInvokeConfig>[
              StateInvokeConfig(
                src: 'saveFormChanges',
                onDone: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'clean'),
                ],
                onError: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'dirty'),
                ],
              ),
            ],
            after: <int, List<StateTransitionConfig>>{
              10000: <StateTransitionConfig>[
                StateTransitionConfig(target: 'dirty'),
              ],
            },
          ),
          'saving_before_leave': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description: 'Enregistrement puis poursuite de la navigation.',
            blockingMessage: 'Sauvegarde avant redirection…',
            tags: const <String>['loading', 'blocking'],
            invoke: <StateInvokeConfig>[
              StateInvokeConfig(
                src: 'saveFormChanges',
                onDone: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'leaving'),
                ],
                onError: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'dirty'),
                ],
              ),
            ],
            after: <int, List<StateTransitionConfig>>{
              10000: <StateTransitionConfig>[
                StateTransitionConfig(target: 'dirty'),
              ],
            },
          ),
          'leaving': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description: 'Navigation sortante autorisée.',
            tags: const <String>['canLeave'],
            always: <StateTransitionConfig>[
              StateTransitionConfig(
                target: 'clean',
                actions: <StateActionConfig>[
                  StateActionConfig.assign(
                    const <String, Object?>{'pendingTarget': ''},
                  ),
                ],
              ),
            ],
          ),
        },
        editorLayout: const <String, StateNodePosition>{
          'clean': StateNodePosition(60, 180),
          'dirty': StateNodePosition(330, 180),
          'confirming_exit': StateNodePosition(630, 180),
          'saving': StateNodePosition(330, 380),
          'saving_before_leave': StateNodePosition(630, 380),
          'leaving': StateNodePosition(930, 180),
        },
      );

  /// Machine 3 : Hydratation post-navigation (maturité des données découplée de la route).
  static StateMachineConfig postNavigationHydration({String? customId}) =>
      StateMachineConfig(
        id: customId ?? 'dataHydration',
        name: 'Hydratation post-navigation',
        description:
            'Sépare l’état de navigation de la maturité des données (loading / ready / stale / error).',
        initial: 'loading',
        actors: <String, StateActorDefinition>{
          'fetchScreenData': StateActorDefinition(
            id: 'fetchScreenData',
            name: 'Chargement des données',
            kind: StateActorKind.delayMock,
            delayMs: 900,
          ),
        },
        states: <String, StateNodeConfig>{
          'loading': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description: 'Écran monté avec skeleton pendant le chargement.',
            blockingMessage: 'Chargement des données…',
            tags: const <String>['skeleton', 'loading'],
            invoke: <StateInvokeConfig>[
              StateInvokeConfig(
                src: 'fetchScreenData',
                onDone: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'ready'),
                ],
                onError: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'error'),
                ],
              ),
            ],
            after: <int, List<StateTransitionConfig>>{
              12000: <StateTransitionConfig>[
                StateTransitionConfig(target: 'error'),
              ],
            },
          ),
          'ready': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Données fraîches et prêtes à l’affichage.',
            tags: const <String>['ready'],
            on: <String, List<StateTransitionConfig>>{
              'INVALIDATE': <StateTransitionConfig>[
                StateTransitionConfig(target: 'stale'),
              ],
              'REFRESH': <StateTransitionConfig>[
                StateTransitionConfig(target: 'loading'),
              ],
            },
          ),
          'stale': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Données affichées mais périmées (rafraîchissement recommandé).',
            tags: const <String>['stale'],
            on: <String, List<StateTransitionConfig>>{
              'REFRESH': <StateTransitionConfig>[
                StateTransitionConfig(target: 'loading'),
              ],
            },
          ),
          'error': StateNodeConfig(
            kind: StateSemanticKind.error,
            description: 'Erreur de chargement avec action de reprise.',
            tags: const <String>['error'],
            on: <String, List<StateTransitionConfig>>{
              'RETRY': <StateTransitionConfig>[
                StateTransitionConfig(target: 'loading'),
              ],
            },
          ),
        },
        editorLayout: const <String, StateNodePosition>{
          'loading': StateNodePosition(80, 180),
          'ready': StateNodePosition(400, 100),
          'stale': StateNodePosition(720, 100),
          'error': StateNodePosition(400, 320),
        },
      );

  /// Machine 4 : Transition optimiste non bloquante avec rollback.
  static StateMachineConfig optimisticRollbackFlow({String? customId}) =>
      StateMachineConfig(
        id: customId ?? 'optimisticAction',
        name: 'Transition optimiste avec rollback',
        description:
            'Applique immédiatement le changement côté UI et réconcilie en arrière-plan avec rollback si échec.',
        initial: 'idle',
        context: const <String, Object?>{'correlationId': '', 'rollbackReason': ''},
        actors: <String, StateActorDefinition>{
          'commitRemoteMutation': StateActorDefinition(
            id: 'commitRemoteMutation',
            name: 'Synchronisation serveur',
            kind: StateActorKind.delayMock,
            delayMs: 1100,
          ),
        },
        states: <String, StateNodeConfig>{
          'idle': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Prêt pour une action optimiste.',
            on: <String, List<StateTransitionConfig>>{
              'APPLY_OPTIMISTIC': <StateTransitionConfig>[
                StateTransitionConfig(target: 'reconciling'),
              ],
            },
          ),
          'reconciling': StateNodeConfig(
            kind: StateSemanticKind.transient,
            description:
                'UI déjà basculée ; confirmation serveur en arrière-plan.',
            blockingMessage: 'Synchronisation en arrière-plan…',
            tags: const <String>['optimistic', 'syncing'],
            invoke: <StateInvokeConfig>[
              StateInvokeConfig(
                src: 'commitRemoteMutation',
                onDone: <StateTransitionConfig>[
                  StateTransitionConfig(target: 'committed'),
                ],
                onError: <StateTransitionConfig>[
                  StateTransitionConfig(
                    target: 'rolled_back',
                    actions: <StateActionConfig>[
                      StateActionConfig.showMessage(
                        'Action annulée : échec de synchronisation serveur.',
                      ),
                    ],
                  ),
                ],
              ),
            ],
            after: <int, List<StateTransitionConfig>>{
              10000: <StateTransitionConfig>[
                StateTransitionConfig(
                  target: 'rolled_back',
                  actions: <StateActionConfig>[
                    StateActionConfig.showMessage(
                      'Synchronisation expirée : retour à l’état précédent.',
                    ),
                  ],
                ),
              ],
            },
          ),
          'committed': StateNodeConfig(
            kind: StateSemanticKind.stable,
            description: 'Transaction confirmée par le serveur.',
            tags: const <String>['synced'],
            on: <String, List<StateTransitionConfig>>{
              'RESET': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
          'rolled_back': StateNodeConfig(
            kind: StateSemanticKind.error,
            description: 'État restauré suite à un échec de réconciliation.',
            tags: const <String>['error', 'rolledBack'],
            on: <String, List<StateTransitionConfig>>{
              'RETRY': <StateTransitionConfig>[
                StateTransitionConfig(target: 'reconciling'),
              ],
              'DISMISS': <StateTransitionConfig>[
                StateTransitionConfig(target: 'idle'),
              ],
            },
          ),
        },
        editorLayout: const <String, StateNodePosition>{
          'idle': StateNodePosition(60, 180),
          'reconciling': StateNodePosition(360, 180),
          'committed': StateNodePosition(690, 90),
          'rolled_back': StateNodePosition(690, 290),
        },
      );
}

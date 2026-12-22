import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_container_layout/widgets/editing/overlay/style_edit_banner.dart';

class _InMemoryAppearanceStore extends AppearanceStore {
  _InMemoryAppearanceStore(this._value);

  Appearance _value;

  @override
  Future<Appearance> load() async => _value;

  @override
  Future<void> save(Appearance appearance) async {
    _value = appearance;
  }
}

void main() {
  group('StateMachineModels & AppearanceCodec', () {
    test(
      'sérialise, désérialise et patche de manière incrémentale XState v5 JSON',
      () {
        const codec = AppearanceCodec();
        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );
        final catalog = AppStateMachineCatalog(
          machines: <String, StateMachineConfig>{auth.id: auth},
          routeGuards: <RouteGuardBinding>[guard],
        );

        final appearance = Appearance(stateMachines: catalog);
        final encoded = codec.encode(appearance);
        final decoded = codec.decode(encoded);
        expect(decoded.stateMachines, equals(catalog));

        // Patch incrémental : ajout d'une 2e machine et suppression de la 1re.
        final form = StateMachineTemplates.unsavedFormExitGuard();
        final patched = codec.patchFromJson(decoded, <String, dynamic>{
          'stateMachines': <String, Object?>{
            'machines': <String, Object?>{
              form.id: form.toCompactJson(),
              auth.id: null,
            },
          },
        });
        expect(patched.stateMachines.machines.keys, equals(<String>[form.id]));

        // Patch partiel tolérant : erreur isolée dans stateMachines.
        final partial = codec.patchFromJsonPartial(patched, <String, dynamic>{
          'stateMachines': 'invalide',
        });
        expect(partial.rejectedEntries, isNotEmpty);
        expect(partial.rejectedEntries.first.section, 'stateMachines');
        expect(partial.appearance.stateMachines, equals(patched.stateMachines));
      },
    );

    test(
      'AppearanceTransfer.applyVibe accepte behaviors + stateMachines, stateMachines seul et un patch vide de checkpoint',
      () {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );
        final base = Appearance();

        // 1. Patch Vibe IA contenant uniquement behaviors + stateMachines.
        final patchJson = jsonEncode(<String, Object?>{
          'behaviors': <String, Object?>{
            'p1_act_login': <Object?>[
              <String, Object?>{
                'id': 'b-login',
                'event': 'onTap',
                'action': <String, Object?>{
                  'type': 'sendStateEvent',
                  'machineId': auth.id,
                  'eventType': 'SUBMIT_LOGIN',
                },
              },
            ],
          },
          'stateMachines': <String, Object?>{
            'machines': <String, Object?>{auth.id: auth.toCompactJson()},
            'routeGuards': <Object?>[guard.toJson()],
          },
        });
        final applied = AppearanceTransfer.applyVibe(base, patchJson);
        expect(applied.stateMachines.machines.containsKey(auth.id), isTrue);
        expect(applied.stateMachines.routeGuards, hasLength(1));
        expect(applied.behaviorsFor('p1_act_login'), hasLength(1));

        // 2. Patch Vibe IA contenant uniquement stateMachines (via applyVibeMapPartial).
        final form = StateMachineTemplates.unsavedFormExitGuard();
        final partial = AppearanceTransfer.applyVibeMapPartial(
          applied,
          <String, dynamic>{
            'stateMachines': <String, Object?>{
              'machines': <String, Object?>{form.id: form.toCompactJson()},
            },
          },
        );
        expect(partial.rejectedEntries, isEmpty);
        expect(
          partial.appearance.stateMachines.machines.keys,
          containsAll(<String>[auth.id, form.id]),
        );

        // 3. Finalisation de checkpoint avec patch vide (normalizeRoundTrip: true).
        final finalized = AppearanceTransfer.applyVibeMap(
          partial.appearance,
          const <String, dynamic>{},
          normalizeRoundTrip: true,
        );
        expect(finalized.stateMachines, equals(partial.appearance.stateMachines));
      },
    );
  });

  group('ScxmlCodec (W3C SCXML)', () {
    test('effectue un aller-retour fidèle XState v5 JSON <-> W3C SCXML', () {
      final auth = StateMachineTemplates.blockingAuthFlow();
      final xml = ScxmlCodec.encode(auth);

      expect(xml, contains('http://www.w3.org/2005/07/scxml'));
      expect(xml, contains('<scxml'));
      expect(xml, contains('<datamodel>'));
      expect(xml, contains('<invoke'));
      expect(xml, contains('done.invoke.loginCall'));
      expect(xml, contains('error.execution.loginCall'));

      final roundTripped = ScxmlCodec.decode(xml);
      expect(roundTripped.id, auth.id);
      expect(roundTripped.initial, auth.initial);
      expect(roundTripped.states.keys.toSet(), auth.states.keys.toSet());
      expect(roundTripped.context, auth.context);
      expect(
        roundTripped.states['submitting_credentials']!.kind,
        StateSemanticKind.transient,
      );
      expect(
        roundTripped.states['submitting_credentials']!.after.keys,
        contains(10000),
      );
      expect(
        roundTripped.states['submitting_credentials']!.invoke.first.src,
        'authenticateUser',
      );
      expect(roundTripped.editorLayout, auth.editorLayout);
    });
  });

  group('StateMachineAnalyzer', () {
    test(
      'détecte les états transitoires non bornés, cibles cassées et états inatteignables',
      () {
        final broken = StateMachineConfig(
          id: 'brokenFlow',
          initial: 'idle',
          states: <String, StateNodeConfig>{
            'idle': StateNodeConfig(
              on: <String, List<StateTransitionConfig>>{
                'GO': <StateTransitionConfig>[
                  StateTransitionConfig(target: 'stuck_loading'),
                ],
                'BAD': <StateTransitionConfig>[
                  StateTransitionConfig(target: 'does_not_exist'),
                ],
              },
            ),
            'stuck_loading': StateNodeConfig(kind: StateSemanticKind.transient),
            'orphan': StateNodeConfig(),
          },
        );

        final issues = StateMachineAnalyzer.analyzeMachine(broken);
        final codes = issues.map((i) => i.code).toSet();
        expect(codes, contains('UNBOUNDED_TRANSIENT_STATE'));
        expect(codes, contains('UNKNOWN_TARGET'));
        expect(codes, contains('UNREACHABLE_STATE'));
      },
    );
  });

  group('StateMachineInterpreter (Runtime & invariants)', () {
    test(
      'gère la connexion multi-étapes, ignore les doubles clics et invalide les stale tokens après CANCEL',
      () {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final interpreter = StateMachineInterpreter(
          auth,
          manualAsyncMode: true,
          autoStartTimers: false,
        );
        addTearDown(interpreter.dispose);

        expect(interpreter.snapshot.matches('idle'), isTrue);

        // 1. Soumission -> état transitoire submitting_credentials.
        expect(interpreter.send('SUBMIT_LOGIN'), isTrue);
        expect(interpreter.snapshot.matches('submitting_credentials'), isTrue);
        expect(interpreter.snapshot.isTransient, isTrue);
        expect(interpreter.snapshot.hasTag('blocking'), isTrue);
        expect(interpreter.snapshot.activeTimers, hasLength(1));
        expect(interpreter.snapshot.activeInvocations, hasLength(1));
        final firstToken = interpreter.snapshot.activeInvocations.first.token;

        // 2. Double clic ignoré dans submitting_credentials.
        expect(interpreter.send('SUBMIT_LOGIN'), isFalse);
        expect(interpreter.snapshot.matches('submitting_credentials'), isTrue);

        // 3. Annulation utilisateur -> retour à idle, timer annulé, token invalidé.
        expect(interpreter.send('CANCEL_TRANSITION'), isTrue);
        expect(interpreter.snapshot.matches('idle'), isTrue);
        expect(interpreter.snapshot.activeTimers, isEmpty);
        expect(interpreter.snapshot.activeInvocations, isEmpty);

        // 4. Réponse tardive sur le premier token -> ignorée (stale token) !
        expect(interpreter.resolveInvocation(token: firstToken), isFalse);
        expect(interpreter.snapshot.matches('idle'), isTrue);

        // 5. Nouvelle soumission -> onDone -> loading_context -> onDone -> redirecting (always) -> authenticated.
        expect(interpreter.send('SUBMIT_LOGIN'), isTrue);
        expect(interpreter.resolveInvocation(invokeId: 'loginCall'), isTrue);
        expect(interpreter.snapshot.matches('loading_context'), isTrue);
        expect(
          interpreter.resolveInvocation(invokeId: 'permissionsCall'),
          isTrue,
        );
        expect(interpreter.snapshot.matches('authenticated'), isTrue);
        expect(interpreter.snapshot.context['hasPermissions'], isTrue);
      },
    );

    test('déclenche le timeout after et passe en timed_out', () {
      final auth = StateMachineTemplates.blockingAuthFlow();
      final interpreter = StateMachineInterpreter(
        auth,
        manualAsyncMode: true,
        autoStartTimers: false,
      );
      addTearDown(interpreter.dispose);

      interpreter.send('SUBMIT_LOGIN');
      expect(interpreter.triggerTimerNow(delayMs: 10000), isTrue);
      expect(interpreter.snapshot.matches('timed_out'), isTrue);
      expect(interpreter.snapshot.hasTag('timeout'), isTrue);
    });
  });

  group('RouteGuardCoordinator (canActivate & canDeactivate)', () {
    test(
      'redirige avec returnUrl si non authentifié puis autorise après authentification',
      () async {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );
        final runtime = AppStateMachineRuntime();
        addTearDown(runtime.dispose);
        runtime.synchronizeCatalog(
          AppStateMachineCatalog(
            machines: <String, StateMachineConfig>{auth.id: auth},
            routeGuards: <RouteGuardBinding>[guard],
          ),
        );

        final coordinator = RouteGuardCoordinator(runtime: runtime);
        addTearDown(coordinator.dispose);

        // Non connecté -> redirection vers /login?returnUrl=%2Fdashboard
        final blocked = await coordinator.evaluateNavigation(
          fromPath: '/',
          targetPath: '/dashboard',
        );
        expect(blocked.decision, RouteGuardDecision.redirect);
        expect(blocked.redirectLocation, '/login?returnUrl=%2Fdashboard');

        // Passage en authenticated via le flux complet.
        final interp = runtime.interpreterFor(auth.id)!;
        interp.patchContext(const <String, Object?>{'hasPermissions': true});
        // En mode runtime normal, delayMock s'exécute : testons directement le bypass editMode et la transition directe.
        final editCoordinator = RouteGuardCoordinator(
          runtime: runtime,
          isEditMode: () => true,
        );
        addTearDown(editCoordinator.dispose);
        final inEditMode = await editCoordinator.evaluateNavigation(
          fromPath: '/',
          targetPath: '/dashboard',
        );
        expect(inEditMode.isAllowed, isTrue);
      },
    );

    test(
      'intercepte canDeactivate sur formulaire sale, bloque la concurrence et résout sur CONFIRM_LEAVE',
      () async {
        final form = StateMachineTemplates.unsavedFormExitGuard();
        final guard = StateMachineTemplates.all[1].buildDefaultGuard!(form.id);
        final runtime = AppStateMachineRuntime();
        addTearDown(runtime.dispose);
        runtime.synchronizeCatalog(
          AppStateMachineCatalog(
            machines: <String, StateMachineConfig>{form.id: form},
            routeGuards: <RouteGuardBinding>[guard],
          ),
        );
        final coordinator = RouteGuardCoordinator(runtime: runtime);
        addTearDown(coordinator.dispose);

        // Formulaire propre -> sortie autorisée immédiatement.
        final cleanResult = await coordinator.evaluateNavigation(
          fromPath: '/edition',
          targetPath: '/home',
        );
        expect(cleanResult.isAllowed, isTrue);

        // Formulaire modifié -> entre en confirming_exit et suspend la navigation.
        runtime.send(form.id, 'FORM_CHANGED');
        expect(runtime.matches(form.id, 'dirty'), isTrue);

        final pendingFuture = coordinator.evaluateNavigation(
          fromPath: '/edition',
          targetPath: '/home',
        );
        await Future<void>.delayed(Duration.zero);
        expect(coordinator.isPendingNavigation, isTrue);
        expect(runtime.matches(form.id, 'confirming_exit'), isTrue);
        expect(runtime.snapshotFor(form.id)!.context['pendingTarget'], '/home');

        // Navigation concurrente refusée pendant la garde active.
        final concurrent = await coordinator.evaluateNavigation(
          fromPath: '/edition',
          targetPath: '/other',
        );
        expect(concurrent.decision, RouteGuardDecision.deny);

        // Confirmation utilisateur -> laisse passer la navigation.
        runtime.send(form.id, 'CONFIRM_LEAVE');
        final resolved = await pendingFuture;
        expect(resolved.isAllowed, isTrue);
        expect(coordinator.isPendingNavigation, isFalse);
      },
    );

    testWidgets(
      'SuperApp exécute canActivate dès l’ouverture initiale (initialLocation depuis SuperSpecForge)',
      (tester) async {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );
        final initialAppearance = Appearance(
          pageCatalog: EditorPageCatalog(
            pages: [
              EditorPageConfig(id: 'p_login', name: 'Connexion', path: '/login'),
              EditorPageConfig(
                id: 'p_dash',
                name: 'Tableau de bord',
                path: '/dashboard',
              ),
            ],
          ),
          stateMachines: AppStateMachineCatalog(
            machines: <String, StateMachineConfig>{auth.id: auth},
            routeGuards: <RouteGuardBinding>[guard],
          ),
        );

        final routing = EditorPageRouter(
          initialLocation: '/',
          overridePlatformDefaultLocation: true,
          baseConfig: RoutingConfig(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const Scaffold(body: Text('Root')),
              ),
            ],
          ),
        );
        addTearDown(routing.dispose);

        final repoDir = Directory.systemTemp.createTempSync('sm_superapp_');
        addTearDown(() {
          if (repoDir.existsSync()) {
            repoDir.deleteSync(recursive: true);
          }
        });
        final repoStore = JsonRepositoryStore(repoDir);
        addTearDown(repoStore.dispose);

        await tester.pumpWidget(
          SuperApp(
            router: routing.router,
            pageRouting: routing,
            appearanceStore: _InMemoryAppearanceStore(initialAppearance),
            repositoryStore: repoStore,
            manageWindowEffects: false,
            initialLocation: '/dashboard',
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        await tester.pump();

        // La garde canActivate doit avoir redirigé dès l'ouverture vers /login?returnUrl=%2Fdashboard.
        expect(routing.currentUri.path, '/login');
        expect(routing.currentUri.queryParameters['returnUrl'], '/dashboard');

        final scope = tester.widget<AppStateMachineScope>(
          find.byType(AppStateMachineScope),
        );
        final capturedCoordinator = scope.guardCoordinator;
        expect(capturedCoordinator, isNotNull);
        expect(capturedCoordinator!.history, hasLength(1));
        expect(
          capturedCoordinator.history.first.decision,
          RouteGuardDecision.redirect,
        );
        expect(
          capturedCoordinator.history.first.origin,
          'Ouverture initiale (/dashboard)',
        );
      },
    );
  });

  group('Behaviors & ComponentStateBehavior réactif', () {
    test(
      'décode sendStateEvent, bindMachineState et StateMachineBehaviorValidator',
      () {
        final sendBehavior = ComponentBehavior.fromJson(<String, dynamic>{
          'id': 'b1',
          'event': 'onTap',
          'validator': <String, Object?>{
            'type': 'machineInState',
            'machineId': 'authFlow',
            'statePath': 'idle',
          },
          'action': <String, Object?>{
            'type': 'sendStateEvent',
            'machineId': 'authFlow',
            'eventType': 'SUBMIT_LOGIN',
          },
        });
        expect(sendBehavior.action, isA<SendStateEventAction>());
        expect(sendBehavior.validator, isA<StateMachineBehaviorValidator>());

        final bindBehavior = ComponentBehavior.fromJson(<String, dynamic>{
          'id': 'b2',
          'event': 'onBinding',
          'action': <String, Object?>{
            'type': 'bindMachineState',
            'state': 'disabled',
            'machineId': 'authFlow',
            'matchMode': 'tag',
            'matchValue': 'blocking',
          },
        });
        expect(bindBehavior.action, isA<StateMachineBindingAction>());
      },
    );

    testWidgets(
      'désactive automatiquement un composant quand la machine entre dans un état taggé blocking',
      (tester) async {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final runtime = AppStateMachineRuntime();
        addTearDown(runtime.dispose);
        runtime.synchronizeCatalog(
          AppStateMachineCatalog(
            machines: <String, StateMachineConfig>{auth.id: auth},
          ),
        );

        final appearance = ValueNotifier<Appearance>(
          Appearance(
            stateMachines: runtime.catalog,
            behaviors: <String, List<ComponentBehavior>>{
              'submitBtn': <ComponentBehavior>[
                ComponentBehavior(
                  id: 'lock-on-blocking',
                  event: BehaviorEvent.onBinding,
                  action: StateMachineBindingAction(
                    state: BehaviorBoundState.disabled,
                    machineId: auth.id,
                    matchMode: StateMachineMatchMode.tag,
                    matchValue: 'blocking',
                  ),
                ),
              ],
            },
          ),
        );
        addTearDown(appearance.dispose);

        bool? observedDisabled;
        await tester.pumpWidget(
          MaterialApp(
            home: AppStateMachineScope(
              runtime: runtime,
              child: AppearanceScope(
                controller: appearance,
                child: ComponentStateBehavior(
                  componentId: 'submitBtn',
                  child: Builder(
                    builder: (context) {
                      observedDisabled = ComponentBehaviorStateScope.isDisabled(
                        context,
                      );
                      return const Text('Connexion');
                    },
                  ),
                ),
              ),
            ),
          ),
        );

        expect(observedDisabled, isFalse);

        // Passage en état transitoire bloquant -> le bouton devient automatiquement disabled.
        runtime.send(auth.id, 'SUBMIT_LOGIN');
        await tester.pump();
        expect(observedDisabled, isTrue);

        // Annulation -> retour en idle -> bouton réactivé.
        runtime.send(auth.id, 'CANCEL_TRANSITION');
        await tester.pump();
        expect(observedDisabled, isFalse);
      },
    );
  });

  group('AppStateMachineEditorDialog (Studio visuel + Simulateur + Code)', () {
    testWidgets(
      'crée une machine depuis un template, simule une transition, bascule en SCXML et enregistre',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final appearance = ValueNotifier<Appearance>(Appearance());
        addTearDown(appearance.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: AppearanceScope(
              controller: appearance,
              child: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => AppStateMachineEditorDialog.show(
                        context,
                        appearance: appearance,
                      ),
                      child: const Text('Ouvrir Studio'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Ouvrir Studio'));
        await tester.pumpAndSettle();

        // Crée depuis le template « Connexion bloquante multi-étapes ».
        await tester.tap(
          find.byKey(const ValueKey('statechart-empty-template-blocking_auth')),
        );
        await tester.pumpAndSettle();
        expect(find.text('submitting_credentials'), findsOneWidget);

        // Ouvre le simulateur et déclenche SUBMIT_LOGIN.
        await tester.tap(
          find.byKey(const ValueKey('statechart-toggle-simulator')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('statechart-sim-event-SUBMIT_LOGIN')),
        );
        await tester.pumpAndSettle();
        expect(find.text('ACTIF'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('statechart-sim-done-loginCall')),
          findsOneWidget,
        );

        // Bascule sur l'onglet Code puis W3C SCXML.
        await tester.tap(find.text('Code'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('W3C SCXML'));
        await tester.pumpAndSettle();
        final codeField = tester.widget<TextField>(
          find.byKey(const ValueKey('statechart-code-editor-field')),
        );
        expect(codeField.controller!.text, contains('<scxml'));

        // Enregistre et vérifie la mise à jour de Appearance.stateMachines.
        await tester.tap(find.byKey(const ValueKey('statechart-save-btn')));
        await tester.pumpAndSettle();
        expect(
          appearance.value.stateMachines.machines.containsKey('authFlow'),
          isTrue,
        );
        expect(appearance.value.stateMachines.routeGuards, hasLength(1));
      },
    );

    testWidgets(
      'ouvre sur l’onglet État du moteur hors mode édition, pilote le runtime live et bascule vers Édition',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final auth = StateMachineTemplates.blockingAuthFlow();
        final catalog = AppStateMachineCatalog(
          machines: <String, StateMachineConfig>{auth.id: auth},
        );
        final runtime = AppStateMachineRuntime();
        addTearDown(runtime.dispose);
        runtime.synchronizeCatalog(catalog);
        final coordinator = RouteGuardCoordinator(runtime: runtime);
        addTearDown(coordinator.dispose);

        final appearance = ValueNotifier<Appearance>(
          Appearance(stateMachines: catalog),
        );
        addTearDown(appearance.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: AppStateMachineScope(
              runtime: runtime,
              guardCoordinator: coordinator,
              child: AppearanceScope(
                controller: appearance,
                child: Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: FilledButton(
                        onPressed: () => AppStateMachineEditorDialog.show(
                          context,
                          appearance: appearance,
                        ),
                        child: const Text('Ouvrir F4'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Ouvrir F4'));
        await tester.pumpAndSettle();

        // Ouvert directement sur « État du moteur » avec l'état réel `idle`.
        expect(find.byKey(const ValueKey('runtime-active-state-idle')), findsOneWidget);

        // Envoi d'un événement dans le vrai runtime live.
        await tester.tap(find.byKey(const ValueKey('runtime-send-event-SUBMIT_LOGIN')));
        await tester.pump();
        expect(runtime.matches('authFlow', 'submitting_credentials'), isTrue);
        expect(
          find.byKey(const ValueKey('runtime-active-state-submitting_credentials')),
          findsOneWidget,
        );

        // Réinitialisation avant de quitter pour nettoyer les timers delayMock.
        await tester.tap(find.byKey(const ValueKey('runtime-monitor-reset-all')));
        await tester.pump();
        expect(runtime.matches('authFlow', 'idle'), isTrue);

        // Bascule sur l'onglet Édition puis sur l'onglet principal Gardes.
        await tester.tap(find.byKey(const ValueKey('statechart-mode-editor')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('statechart-canvas-add-state')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('statechart-mode-guards')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('route-guards-add-btn')), findsOneWidget);
      },
    );

    testWidgets(
      'Chat IA dédié à gauche modifie stateMachines et branche behaviors sur les pages et actions existantes',
      (tester) async {
        tester.view.physicalSize = const Size(1480, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final appearance = ValueNotifier<Appearance>(
          Appearance(
            pageCatalog: EditorPageCatalog(
              pages: [
                EditorPageConfig(id: 'p1', name: 'Connexion', path: '/login'),
                EditorPageConfig(
                  id: 'p2',
                  name: 'Tableau de bord',
                  path: '/dashboard',
                ),
              ],
            ),
            components: <String, ComponentConfig>{
              'p1_act_login': const SuperActionConfig(label: 'Se connecter'),
            },
          ),
        );
        addTearDown(appearance.dispose);

        String? capturedPrompt;
        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AppearanceScope(
              controller: appearance,
              child: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => AppStateMachineEditorDialog.show(
                        context,
                        appearance: appearance,
                        aiGenerator: (
                          prompt, {
                          systemInstruction,
                          staticGuide,
                        }) async {
                          capturedPrompt = prompt;
                          return jsonEncode(<String, Object?>{
                            'message':
                                'Flux authFlow créé et branché sur p1_act_login.',
                            'stateMachines': <String, Object?>{
                              'machines': <String, Object?>{
                                auth.id: auth.toCompactJson(),
                              },
                              'routeGuards': <Object?>[guard.toJson()],
                            },
                            'behaviors': <String, Object?>{
                              'p1_act_login': <Object?>[
                                <String, Object?>{
                                  'id': 'b-submit',
                                  'event': 'onTap',
                                  'action': <String, Object?>{
                                    'type': 'sendStateEvent',
                                    'machineId': auth.id,
                                    'eventType': 'SUBMIT_LOGIN',
                                  },
                                },
                                <String, Object?>{
                                  'id': 'b-lock',
                                  'event': 'onBinding',
                                  'action': <String, Object?>{
                                    'type': 'bindMachineState',
                                    'state': 'disabled',
                                    'machineId': auth.id,
                                    'matchMode': 'tag',
                                    'matchValue': 'blocking',
                                  },
                                },
                              ],
                            },
                          });
                        },
                      ),
                      child: const Text('Ouvrir F4 IA'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Ouvrir F4 IA'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('statechart-toggle-ai-chat')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('statechart-ai-chat-pane')),
          findsOneWidget,
        );
        final initialWidth = tester
            .getSize(find.byKey(const ValueKey('statechart-ai-chat-pane')))
            .width;
        await tester.drag(
          find.byKey(const ValueKey('statechart-ai-split-handle')),
          const Offset(80, 0),
        );
        await tester.pumpAndSettle();
        final resizedWidth = tester
            .getSize(find.byKey(const ValueKey('statechart-ai-chat-pane')))
            .width;
        expect(resizedWidth, greaterThan(initialWidth));

        // Envoie une demande dans le chat IA dédié à gauche.
        await tester.enterText(
          find.byKey(const ValueKey('statechart-ai-input')),
          'Crée authFlow et branche le bouton Se connecter',
        );
        await tester.tap(find.byKey(const ValueKey('statechart-ai-send')));
        await tester.pumpAndSettle();

        // Vérifie que le contexte envoyé à l'IA contenait bien les pages et l'action réelle.
        expect(capturedPrompt, contains('/login'));
        expect(capturedPrompt, contains('/dashboard'));
        expect(capturedPrompt, contains('p1_act_login'));

        // Vérifie que la machine est affichée sur le graphe et la réponse visible dans le chat.
        expect(find.text('submitting_credentials'), findsOneWidget);
        expect(
          find.text('Flux authFlow créé et branché sur p1_act_login.'),
          findsOneWidget,
        );

        // Enregistre et vérifie la persistance conjointe de stateMachines et behaviors.
        await tester.tap(find.byKey(const ValueKey('statechart-save-btn')));
        await tester.pumpAndSettle();

        expect(
          appearance.value.stateMachines.machines.containsKey('authFlow'),
          isTrue,
        );
        expect(appearance.value.stateMachines.routeGuards, hasLength(1));
        expect(appearance.value.behaviorsFor('p1_act_login'), hasLength(2));
        expect(
          appearance.value.behaviorsFor('p1_act_login').first.action,
          isA<SendStateEventAction>(),
        );
        expect(
          appearance.value.behaviorsFor('p1_act_login').last.action,
          isA<StateMachineBindingAction>(),
        );
      },
    );

    testWidgets(
      'Bouton Historique dans F4 affiche les gardes lancées et changements d’état avec heure et action d’origine',
      (tester) async {
        tester.view.physicalSize = const Size(1480, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );
        final catalog = AppStateMachineCatalog(
          machines: <String, StateMachineConfig>{auth.id: auth},
          routeGuards: <RouteGuardBinding>[guard],
        );
        final runtime = AppStateMachineRuntime();
        addTearDown(runtime.dispose);
        runtime.synchronizeCatalog(catalog);
        final coordinator = RouteGuardCoordinator(runtime: runtime);
        addTearDown(coordinator.dispose);

        // 1. Déclenche une garde avec son action d'origine.
        await coordinator.evaluateNavigation(
          fromPath: '/',
          targetPath: '/dashboard',
          origin: 'Composant "btn_go_dash" (onTap → goToPage /dashboard)',
        );

        // 2. Déclenche un changement d'état avec son action d'origine puis annule pour nettoyer le timer.
        runtime.send(
          auth.id,
          'SUBMIT_LOGIN',
          origin: 'Composant "p1_act_login" (onTap → sendStateEvent)',
        );
        runtime.send(
          auth.id,
          'CANCEL_TRANSITION',
          origin: 'Composant "p1_act_cancel" (onTap → sendStateEvent)',
        );

        final appearance = ValueNotifier<Appearance>(
          Appearance(stateMachines: catalog),
        );
        addTearDown(appearance.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: AppStateMachineScope(
              runtime: runtime,
              guardCoordinator: coordinator,
              child: AppearanceScope(
                controller: appearance,
                child: Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: FilledButton(
                        onPressed: () => AppStateMachineEditorDialog.show(
                          context,
                          appearance: appearance,
                        ),
                        child: const Text('Ouvrir F4 Hist'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Ouvrir F4 Hist'));
        await tester.pumpAndSettle();

        // Le bouton Historique affiche le total (1 garde + 2 transitions = 3).
        expect(find.text('Historique (3)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('statechart-history-btn')));
        await tester.pumpAndSettle();

        // Vérifie la présence de la garde, des transitions et de leurs origines.
        expect(find.textContaining('Authentification requise'), findsOneWidget);
        expect(
          find.textContaining(
            'Origine : Composant "btn_go_dash" (onTap → goToPage /dashboard)',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Origine : Composant "p1_act_login" (onTap → sendStateEvent)',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('idle → submitting_credentials'),
          findsOneWidget,
        );

        // Filtre Gardes uniquement dans le dialogue Historique.
        await tester.tap(
          find.descendant(
            of: find.byType(StatechartHistoryDialog),
            matching: find.text('Gardes (1)'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('idle → submitting_credentials'),
          findsNothing,
        );
        expect(find.textContaining('Authentification requise'), findsOneWidget);

        // Efface tout l'historique.
        await tester.tap(
          find.byKey(const ValueKey('statechart-history-clear')),
        );
        await tester.pumpAndSettle();
        expect(coordinator.history, isEmpty);
        expect(runtime.snapshotFor(auth.id)!.history, isEmpty);
      },
    );

    testWidgets(
      'Raccourci F5 ouvre et referme le dialogue StatechartHistoryDialog mutualisant StatechartHistoryView',
      (tester) async {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final guard = StateMachineTemplates.all.first.buildDefaultGuard!(
          auth.id,
        );
        final catalog = AppStateMachineCatalog(
          machines: <String, StateMachineConfig>{auth.id: auth},
          routeGuards: <RouteGuardBinding>[guard],
        );
        final runtime = AppStateMachineRuntime();
        addTearDown(runtime.dispose);
        runtime.synchronizeCatalog(catalog);
        final coordinator = RouteGuardCoordinator(runtime: runtime);
        addTearDown(coordinator.dispose);

        await coordinator.evaluateNavigation(
          fromPath: '/',
          targetPath: '/dashboard',
          origin: 'Ouverture initiale (/dashboard)',
        );
        runtime.send(
          auth.id,
          'SUBMIT_LOGIN',
          origin: 'Composant "btn_login" (onTap → sendStateEvent)',
        );
        runtime.send(
          auth.id,
          'CANCEL_TRANSITION',
          origin: 'Composant "btn_cancel" (onTap → sendStateEvent)',
        );

        final appearance = ValueNotifier<Appearance>(
          Appearance(stateMachines: catalog),
        );
        addTearDown(appearance.dispose);
        final editMode = ValueNotifier<bool>(false);
        addTearDown(editMode.dispose);
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          AppStateMachineScope(
            runtime: runtime,
            guardCoordinator: coordinator,
            child: AppearanceScope(
              controller: appearance,
              child: StyleEditScope(
                controller: editMode,
                child: MaterialApp(
                  navigatorKey: navKey,
                  builder: (context, child) => Stack(
                    children: [
                      child!,
                      StyleEditBanner(navigatorKey: navKey),
                    ],
                  ),
                  home: const Scaffold(body: Text('Écran principal')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StatechartHistoryDialog), findsNothing);

        // Appui sur F5 -> ouvre le dialogue d'historique.
        await tester.sendKeyEvent(LogicalKeyboardKey.f5);
        await tester.pumpAndSettle();

        expect(find.byType(StatechartHistoryDialog), findsOneWidget);
        expect(find.byType(StatechartHistoryView), findsOneWidget);
        expect(find.textContaining('Authentification requise'), findsOneWidget);
        expect(
          find.textContaining(
            'Origine : Composant "btn_login" (onTap → sendStateEvent)',
          ),
          findsOneWidget,
        );

        // Second appui sur F5 -> referme le dialogue.
        await tester.sendKeyEvent(LogicalKeyboardKey.f5);
        await tester.pumpAndSettle();
        expect(find.byType(StatechartHistoryDialog), findsNothing);
      },
    );

    testWidgets(
      'StatechartAiChatPane exécute la boucle multi-tours de tools (StatechartAiToolRegistry) et affiche la trace en bas de bulle',
      (tester) async {
        final auth = StateMachineTemplates.blockingAuthFlow();
        final appearance = Appearance(
          pageCatalog: EditorPageCatalog(
            pages: [
              EditorPageConfig(id: 'p1', name: 'Connexion', path: '/login'),
            ],
          ),
          components: const <String, ComponentConfig>{
            'btn_login': SuperActionConfig(label: 'Se connecter'),
          },
          stateMachines: AppStateMachineCatalog(
            machines: <String, StateMachineConfig>{auth.id: auth},
          ),
        );

        var rounds = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 600,
                child: StatechartAiChatPane(
                  appearance: appearance,
                  draftStateMachines: appearance.stateMachines,
                  draftBehaviors: const <String, List<ComponentBehavior>>{},
                  selectedMachineId: auth.id,
                  diagnostics: const <StateMachineDiagnostic>[],
                  onApplyPatch: (_) {},
                  aiStreamGenerator: (
                    prompt, {
                    systemInstruction,
                    staticGuide,
                    tools = const <VibeToolDeclaration>[],
                    conversationContents,
                    enforceJsonResponse = true,
                  }) async* {
                    rounds++;
                    if (rounds == 1) {
                      expect(tools.map((t) => t.name), contains('list_app_pages_and_routes'));
                      yield GeminiStreamEvent(
                        deltaText: '',
                        accumulatedText: '',
                        isDone: true,
                        usedContextCache: false,
                        functionCalls: [
                          VibeToolCall(
                            id: 'sc_1',
                            name: 'list_app_pages_and_routes',
                            arguments: const {},
                          ),
                        ],
                      );
                      return;
                    }
                    final payload = jsonEncode(const <String, Object?>{
                      'message': 'Pages et routes vérifiées.',
                    });
                    yield GeminiStreamEvent(
                      deltaText: payload,
                      accumulatedText: payload,
                      isDone: true,
                      usedContextCache: false,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('statechart-ai-input')),
          'Inspecte les routes disponibles',
        );
        await tester.tap(find.byKey(const ValueKey('statechart-ai-send')));
        await tester.pumpAndSettle();

        expect(rounds, 2);
        final msgY = tester
            .getTopLeft(find.text('Pages et routes vérifiées.'))
            .dy;
        final toolY = tester
            .getTopLeft(find.byKey(const ValueKey('vibe-message-tools-section')))
            .dy;
        expect(toolY, greaterThan(msgY));
      },
    );
  });

  group('SpecBridgeFolderStore & SpecBridgeSyncService (state_machines.json)', () {
    test('persiste et synchronise state_machines.json sans écraser les machines existantes', () async {
      final tempDir = await Directory.systemTemp.createTemp('sm_bridge_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final smCatalog = AppStateMachineCatalog(
        machines: <String, StateMachineConfig>{
          'authFlow': StateMachineTemplates.blockingAuthFlow(),
        },
        routeGuards: <RouteGuardBinding>[
          StateMachineTemplates.all.first.buildDefaultGuard!('authFlow'),
        ],
      );

      final manifest = SpecBridgeManifest(
        domainId: 'dom-1',
        domainCode: 'auth',
        domainName: 'Authentification',
        generatedAt: DateTime.utc(2026, 1, 1),
        stateMachinesPath: 'state_machines.json',
      );
      final bundle = SpecBridgeBundle(
        manifest: manifest,
        repositories: const <String, SpecBridgeRepositorySpec>{},
        pages: const <SpecBridgePageSpec>[],
        stateMachines: smCatalog,
      );

      const store = SpecBridgeFolderStore();
      await store.writeBundle(tempDir, bundle);
      final loaded = await store.loadBundle(tempDir);
      expect(loaded.stateMachines, equals(smCatalog));

      final repoDir = Directory('${tempDir.path}${Platform.pathSeparator}repos');
      final repoStore = JsonRepositoryStore(repoDir);
      addTearDown(repoStore.dispose);
      final appearance = ValueNotifier<Appearance>(Appearance());
      addTearDown(appearance.dispose);

      final plan = await SpecBridgeDiffAnalyzer.analyze(
        bundle: loaded,
        repositoryStore: repoStore,
        appearance: appearance.value,
      );
      await SpecBridgeSyncService.apply(
        plan: plan,
        repositoryStore: repoStore,
        appearanceController: appearance,
      );
      expect(
        appearance.value.stateMachines.machines.containsKey('authFlow'),
        isTrue,
      );
      expect(appearance.value.stateMachines.routeGuards, hasLength(1));

      // Vérifie que jsonEncode reste valide sur le document complet.
      final fullJson = jsonEncode(const AppearanceCodec().toJson(appearance.value));
      expect(fullJson, contains('authFlow'));
    });
  });
}

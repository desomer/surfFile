# Guide IA — Machines à états applicatives & Gardes de navigation (`stateMachines`)

Ce guide spécifie la section racine optionnelle `"stateMachines"` d'un document ou patch JSON GenUI (`Appearance`) dans **SuperDesigner / `super_container_layout`**.

Le format canonique est conforme au standard **XState v5 JSON** (exportable et importable en **W3C SCXML** depuis l'éditeur d'états `F4`).

---

## 1. Principes d'architecture front-end obligatoires

1. **Jamais de soupe de booléens** (`isLoading`, `isError`, `isLoggingIn`, `isRedirecting` séparés) pour les flux critiques ou les transitions entre écrans : modélisez un graphe d'états explicite où un seul état est actif par région à tout instant.
2. **États transitoires toujours bornés dans le temps** : tout état avec `"meta": {"kind": "transient"}` (ex. `submitting_credentials`, `loading_context`, `confirming_exit`) DOIT déclarer :
   - un délai d'expiration `"after": {"10000": "timed_out"}` (annulé automatiquement à la sortie de l'état) ;
   - des issues complètes `onDone` et `onError` s'il utilise `"invoke"` ;
   - idéalement une sortie d'annulation (`"on": {"CANCEL_TRANSITION": "idle"}`) afin que toute réponse tardive soit ignorée (*stale token*).
3. **UI dérivée de l'état** : liez les boutons, formulaires et indicateurs de chargement à la machine via `bindMachineState` (`onBinding`) plutôt que de dupliquer des flags dans un repository.
4. **Gardes de navigation explicites** : déclarez les règles `canActivate`, `canDeactivate` et `resolve` dans `"stateMachines.routeGuards"` au lieu de disperser des vérifications dans les boutons.

---

## 2. Structure JSON canonique (`Appearance.stateMachines`)

```json
{
  "stateMachines": {
    "machines": {
      "authFlow": {
        "id": "authFlow",
        "initial": "idle",
        "context": {
          "attempts": 0,
          "returnUrl": "/dashboard",
          "errorMessage": ""
        },
        "states": {
          "idle": {
            "description": "Formulaire de connexion prêt",
            "tags": ["unauthenticated", "formEditable"],
            "on": {
              "SUBMIT_LOGIN": {
                "target": "submitting_credentials",
                "guard": "canRetry"
              }
            },
            "meta": { "routePath": "/login" }
          },
          "submitting_credentials": {
            "tags": ["loading", "blocking", "canCancel"],
            "invoke": {
              "id": "loginCall",
              "src": "authenticateUser",
              "onDone": "loading_context",
              "onError": "auth_error"
            },
            "after": {
              "10000": "timed_out"
            },
            "on": {
              "CANCEL_TRANSITION": "idle"
            },
            "meta": {
              "kind": "transient",
              "blockingMessage": "Vérification des identifiants…",
              "cancellable": true
            }
          },
          "loading_context": {
            "tags": ["loading", "blocking"],
            "invoke": {
              "id": "permissionsCall",
              "src": "fetchUserContext",
              "onDone": "authenticated",
              "onError": "context_error"
            },
            "after": { "8000": "timed_out" },
            "meta": {
              "kind": "transient",
              "blockingMessage": "Chargement du profil et des droits…"
            }
          },
          "authenticated": {
            "tags": ["authenticated"],
            "entry": [{ "type": "navigate", "params": { "pagePath": "/dashboard" } }],
            "on": { "LOGOUT": "idle" },
            "meta": { "routePath": "/dashboard" }
          },
          "auth_error": {
            "tags": ["error"],
            "on": { "RETRY": "submitting_credentials", "RESET": "idle" },
            "meta": { "kind": "error" }
          },
          "context_error": {
            "tags": ["error"],
            "on": { "RETRY": "loading_context", "LOGOUT": "idle" },
            "meta": { "kind": "error" }
          },
          "timed_out": {
            "tags": ["error", "timeout"],
            "on": { "RETRY": "submitting_credentials", "RESET": "idle" },
            "meta": { "kind": "error" }
          }
        },
        "meta": {
          "name": "Connexion bloquante",
          "guards": {
            "canRetry": { "id": "canRetry", "kind": "contextExpression", "expression": "context.attempts < 3" }
          },
          "actors": {
            "authenticateUser": { "id": "authenticateUser", "kind": "delayMock", "delayMs": 1200 },
            "fetchUserContext": { "id": "fetchUserContext", "kind": "delayMock", "delayMs": 900 }
          }
        }
      }
    },
    "routeGuards": [
      {
        "id": "guard_auth_dashboard",
        "name": "Authentification requise",
        "routePattern": "/dashboard*",
        "phase": "canActivate",
        "machineId": "authFlow",
        "allowStates": ["authenticated"],
        "redirectStates": ["idle", "auth_error", "context_error", "timed_out"],
        "redirectPath": "/login",
        "appendReturnUrl": true,
        "fallbackDecision": "redirect"
      }
    ]
  }
}
```

### Patch incrémental (`patchFromJson`)
- Ajouter ou remplacer une machine : `"stateMachines": { "machines": { "monFlux": { ... } } }`
- Supprimer une machine : `"stateMachines": { "machines": { "monFlux": null } }`
- Ajouter/mettre à jour une garde : `"stateMachines": { "routeGuards": [ { "id": "guard_1", ... } ] }`
- Supprimer une garde : `"stateMachines": { "routeGuards": [ { "id": "guard_1", "delete": true } ] }`

---

## 3. Types d'états, natures et actions de machine

- **`type`** : `"atomic"` (défaut), `"compound"` (exige `"initial"` + `"states"`), `"parallel"` (régions concurrentes), `"final"`.
- **`meta.kind`** : `"stable"` (défaut), `"transient"`, `"error"`, `"confirming"`.
- **Actions (`entry`, `exit`, `transition.actions`)** :
  - `assign` : `{"type":"assign","params":{"values":{"errorMessage":""}}}`
  - `navigate` : `{"type":"navigate","params":{"pagePath":"/dashboard"}}`
  - `setComponentState` : `{"type":"setComponentState","params":{"componentId":"btn","disabled":true}}`
  - `setComponentVisibility` : `{"type":"setComponentVisibility","params":{"componentId":"loader","visible":true}}`
  - `showMessage` : `{"type":"showMessage","params":{"message":"Session expirée"}}`
  - `emitEvent` : `{"type":"emitEvent","params":{"eventName":"auth.ready"}}`
  - `sendTo` : `{"type":"sendTo","params":{"machineId":"otherFlow","event":"SYNC"}}`

---

## 4. Connexion avec les `behaviors` des composants

1. **Envoyer un événement (`sendStateEvent`)** — sur tout événement impératif (`onTap`, `onChanged`, `onSubmitted`…) :
```json
{
  "id": "b-submit",
  "event": "onTap",
  "action": { "type": "sendStateEvent", "machineId": "authFlow", "eventType": "SUBMIT_LOGIN" }
}
```

2. **Dériver l'UI de la machine (`bindMachineState`)** — sur `"event": "onBinding"` :
```json
{
  "id": "b-lock-btn",
  "event": "onBinding",
  "action": {
    "type": "bindMachineState",
    "state": "disabled",
    "machineId": "authFlow",
    "matchMode": "tag",
    "matchValue": "blocking"
  }
}
```
(`matchMode`: `"state"` | `"tag"` | `"transient"`, `invert`: `true`/`false`, `state`: `"invisible"` | `"disabled"` | `"readOnly"`).

3. **Valider un comportement selon l'état d'une machine** :
- `{"type":"machineInState","machineId":"authFlow","statePath":"authenticated"}`
- `{"type":"machineNotInState","machineId":"authFlow","statePath":"submitting_credentials"}`
- `{"type":"machineHasTag","machineId":"authFlow","tag":"loading"}`
- `{"type":"machineContextEquals","machineId":"authFlow","contextKey":"attempts","value":0}`

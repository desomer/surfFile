/// Guides de lecture du code par technologie Front, insérés dans le prompt
/// d'audit **Reverse Design Front** (`ReverseFrontFramework`).
///
/// Chaque guide dit seulement *où chercher* : les règles d'audit et le format
/// JSON sont communs.
library;

/// Nuxt 3 et 4.
const String nuxtReadingGuide = r'''
## Lire un projet Nuxt
Repère d'abord la version dans `package.json` et les dossiers dans `nuxt.config`. En Nuxt 4, le code est sous `app/` (`app/pages/`) ; en Nuxt 3, à la racine. `srcDir`, `dir.pages`, `extends` (layers) et le hook `pages:extend` peuvent changer ces emplacements.

| Élément | Où le trouver |
|---|---|
| Écrans et routes | Un fichier de `pages/` = un écran et une route. Sans `pages/`, l'écran unique est `app.vue` |
| Paramètres | `[id].vue` → `:id` ; `[[id]].vue` → `:id` avec `required: false` ; `[...slug].vue` → `:slug`, en notant qu'il capture plusieurs segments |
| Groupes | `pages/(admin)/users.vue` → `/users` : le dossier entre parenthèses n'apparaît pas dans l'URL |
| Pages imbriquées | `orders.vue` avec `<NuxtPage />` et un dossier `orders/` : `orders.vue` est la route parente |
| Réglages de page | `definePageMeta({ layout, middleware, name, path, alias })`, `routeRules` de `nuxt.config` |
| Shells | `layouts/*.vue` ; `default.vue` s'applique sauf `layout: false` ou autre valeur |
| Guards | `middleware/*.ts` ; un fichier `*.global.ts` s'applique à **toutes** les routes, moins ses propres exceptions. Vérifie aussi les modules d'authentification (`nuxt-auth-utils`, `@sidebase/nuxt-auth`) et `navigateTo` / `abortNavigation` |
| Appels API | `useFetch`, `useLazyFetch`, `useAsyncData` + `$fetch`, `$fetch`, `useNuxtApp().$api`, clients maison ou générés, actions Pinia, `useQuery` / `useMutation` |
| Formulaires | `v-model`, `UForm`, VeeValidate, FormKit, schémas Zod, Valibot ou Yup |
| États | `pending` / `status`, `error`, `v-if` sur liste vide, `<NuxtLoadingIndicator>`, `error.vue` |

- **Déclencheur** : `useFetch` et `useAsyncData` au niveau du `setup` valent `load`, sauf `immediate: false`. `$fetch` dans un gestionnaire d'événement vaut `submit` ou `action`.
- **`isPublic`** vaut `true` seulement si aucun guard d'authentification, global compris, ne protège la route.
- **`server/api/`, `server/routes/`** : ces routes forment probablement un BFF. Liste-les dans `index.json → serverRoutes`, sans en faire des écrans. Un appel de page vers `/api/...` reste un `apiCalls` normal. Dans `server/api/`, la méthode vient du suffixe (`home.get.ts` → `GET`), et l'URL garde le préfixe `/api`.
- **Proxy** : si `routeRules` ou `nitro.devProxy` redirige `/api/**`, garde la route appelée par la page et décris la redirection dans `audit.summary`.
- **Layers et modules** : une page venant d'un package illisible est notée `not_inspected` dans `coverage`.

''';

/// Flutter mobile, desktop et web.
const String flutterReadingGuide = r'''
## Lire un projet Flutter
Repère d'abord les paquets dans `pubspec.yaml` : routeur, gestion d'état et client HTTP. Un même dépôt peut contenir plusieurs applications ou paquets locaux (`packages/`) : n'audite que l'application demandée, en suivant ses paquets locaux.

| Élément | Où le trouver |
|---|---|
| Écrans | Widgets affichés par une route : `*Screen`, `*Page`, `*View`. Un widget seulement inclus dans un autre n'est pas un écran |
| Routes | `GoRoute` et `TypedGoRoute` (go_router), `@RoutePage` et `AutoRoute` (auto_route), `routes:` et `onGenerateRoute` de `MaterialApp`, `GetPage`, `Navigator.push(MaterialPageRoute(...))` |
| Paramètres | `state.pathParameters`, `state.uri.queryParameters`, `@PathParam`, `@QueryParam`, `ModalRoute.of(context)!.settings.arguments` |
| Shells | `ShellRoute`, `StatefulShellRoute` (`persistenceMode: indexedStack`), `AutoTabsRouter`, `Scaffold` portant `NavigationBar`, `NavigationRail` ou `Drawer` |
| Guards | `redirect:` global ou par route, `AutoRouteGuard`, `PopScope` (`unsavedChanges`), garde dans `initState` |
| Appels API | Dio, `http`, Retrofit (`@GET('/orders/{id}')`), Chopper, clients OpenAPI, `graphql_flutter`, Supabase ou Firebase |
| Formulaires | `Form`, `TextFormField(validator:)`, `flutter_form_builder`, `reactive_forms` |
| États | `AsyncValue.when`, `FutureBuilder`, `StreamBuilder`, `BlocBuilder`, `Skeletonizer`, `ErrorWidget` |

- **Remonter l'appel** : il est souvent à 3 ou 4 niveaux de l'écran, par exemple écran → provider, bloc ou view model → use case → repository → data source. Suis aussi l'injection de dépendances (`get_it`, `injectable`, providers Riverpod) pour trouver l'implémentation réelle, et non un faux de test.
- **Préfixe** : ajoute le chemin fixe de `BaseOptions.baseUrl` ou de `@RestApi(baseUrl:)`, sans l'hôte.
- **Déclencheur** : `build` d'un provider, `initState`, ou événement envoyé à la création du bloc valent `load`.
- **Fichiers générés** (`*.g.dart`, `*.freezed.dart`, `*.gr.dart`) : sers-t'en pour comprendre, mais cite le fichier source comme preuve.
- **Écran sans URL** (`Navigator.push`) : donne-lui un chemin construit sur son nom (`/order-detail`) et écris « Chemin attribué par l'audit » dans `notes` de la route.
- **Boîtes de dialogue** : `showDialog` et `showModalBottomSheet` ne sont des écrans que s'ils portent un vrai formulaire ou un appel API ; mets alors `presentation` à `dialog` ou `bottomSheet`.
- **Firebase ou Supabase sans route HTTP visible** : décris l'accès dans `openQuestions`, sans inventer de route.
- **Application** : `kind` vaut `mobileApp` si Android ou iOS est ciblé, `webFront` si seul le web l'est.

### Avec go_router
Pars de l'instance `GoRouter`, souvent exposée par un provider (`routerProvider`).
- **Chemin complet** : une sous-route (`routes:` d'un `GoRoute`) s'ajoute au chemin de son parent. `GoRoute(path: 'edit')` sous `/orders/:id` donne `/orders/:id/edit`, avec `parentRoute` renseigné.
- **Routes typées** : lis `@TypedGoRoute<...>` et la classe `GoRouteData`. Les champs présents dans le chemin sont des paramètres `path`, les autres des paramètres `query`.
- **`name`** du `GoRoute` va dans `routeName`.
- **Shells** : `ShellRoute` et `StatefulShellRoute` ne sont **ni des routes ni des écrans**, mais des `shells`. Les routes de premier niveau de leurs branches ont `presentation: shellBranch`. Une route dont `parentNavigatorKey` vise le navigateur racine s'affiche par-dessus : laisse son `shell` vide.
- **`redirect`** : le `redirect` global s'applique à toutes les routes, celui d'un parent à ses enfants. Crée un guard par **condition** (connexion, rôle, première ouverture…), et non un guard par fonction. Un `redirect` qui renvoie toujours le même chemin est un simple alias, pas un guard.
- **`isPublic`** : déduis-le des exceptions du `redirect` global (`state.matchedLocation == '/login'`…).
- **`onExit`** qui demande confirmation est un guard `unsavedChanges`.
- **`state.extra`** n'est pas dans l'URL : cite-le dans `notes`, pas dans `params`. Si l'écran ne peut pas s'afficher sans lui, dis-le, car un lien direct échouera.
- **`pageBuilder`** qui renvoie une page de dialogue ou de feuille donne `presentation: dialog` ou `bottomSheet`.
- **`initialLocation`** donne `homeRoute` ; `errorBuilder` n'est pas une route.

### Avec Riverpod
Pour chaque écran, relève tous les `ref.watch`, `ref.listen` et `ref.read` de son arbre de widgets, puis remonte de provider en provider jusqu'à l'appel réseau.
- **Code généré** : avec `@riverpod`, la fonction `orders` devient `ordersProvider`. Pour une classe, le nom exact dépend de la version (suffixe `Notifier` conservé ou non) : vérifie-le dans le `.g.dart`.
- **`load`** : appel fait dans le `build` d'un `AsyncNotifier` ou `Notifier`, un `FutureProvider`, un `StreamProvider` ou une fonction `@riverpod`, dès lors que l'écran l'observe avec `ref.watch`, même indirectement.
- **`submit` ou `action`** : méthode d'un notifier appelée par `ref.read(xProvider.notifier).methode()`. Une méthode que l'écran n'appelle pas ne compte pas pour lui.
- **`ref.invalidate` et `ref.refresh`** relancent un appel existant : ne crée pas un second `apiCalls`, note-le dans `purpose`.
- **Paramètres (`family`)** : `orderProvider(id)` relie le paramètre de route à celui de l'appel ; garde le même nom dans `path`.
- **Provider partagé** : s'il est observé par plusieurs écrans, l'appel compte pour chacun. S'il ne l'est que par le shell ou au démarrage, signale-le dans `audit.summary`.
- **Substitutions** : `overrides` du `ProviderScope` de `main.dart` désigne l'implémentation réelle ; ignore celles des tests et des variantes de démonstration.
- **États** : `AsyncValue.when`, `switch` sur `AsyncData` / `AsyncError` / `AsyncLoading`, `.isLoading`, `.hasError`. L'état vide est le test de liste vide dans la branche `data`. Un `.value` ou `.requireValue` lu sans traiter l'erreur se traduit par un `errorState` vide.
- **Guards** : `reactiveStateSource` est le nom du provider lu par le `redirect` (`authStateProvider`). Vérifie que le routeur est réévalué quand il change (`refreshListenable`, ou `ref.watch` dans le provider du routeur) ; sinon, ouvre une question.

''';

/// React Native et Expo.
const String reactNativeReadingGuide = r'''
## Lire un projet React Native
Repère dans `package.json` si l'application utilise Expo Router ou React Navigation.

| Élément | Où le trouver |
|---|---|
| Écrans et routes | Expo Router : un fichier de `app/` = une route, `(tabs)` et autres groupes hors de l'URL, `[id].tsx` → `:id`. React Navigation : `<Stack.Screen name component>`, `createNativeStackNavigator`, `createStaticNavigation` |
| Chemins | `linking.config.screens` de React Navigation donne l'URL de chaque écran |
| Paramètres | `useLocalSearchParams`, `route.params`, types `ParamList` |
| Shells | `_layout.tsx`, `createBottomTabNavigator`, `createDrawerNavigator` |
| Guards | `<Redirect>`, `Stack.Protected`, navigateur choisi selon la session, écouteur `beforeRemove` (`unsavedChanges`) |
| Appels API | `fetch`, axios, TanStack Query, RTK Query, SWR, Apollo, tRPC, clients générés |
| Formulaires | React Hook Form, Formik, schémas Zod ou Yup |
| États | `isLoading` / `isPending`, `error`, `ListEmptyComponent`, `ErrorBoundary` |

- **Écran sans URL** : donne-lui un chemin construit sur son nom (`/order-detail`) et écris « Chemin attribué par l'audit » dans `notes` de la route.
- **`app/**/+api.ts`** (Expo) : routes serveur, à lister dans `index.json → serverRoutes`.
- **Application** : `kind` vaut `mobileApp`.

''';

/// Next.js, App Router et Pages Router.
const String nextReadingGuide = r'''
## Lire un projet Next.js
Repère les deux systèmes de routes, qui peuvent coexister : App Router (`app/`) et Pages Router (`pages/`), à la racine ou sous `src/`.

| Élément | Où le trouver |
|---|---|
| Écrans et routes | `app/**/page.tsx` ; `pages/**/*.tsx`, hors `_app`, `_document` et `pages/api` |
| Paramètres | `[id]` → `:id` ; `[...slug]` → `:slug` ; `[[...slug]]` → `:slug` avec `required: false` ; `searchParams` |
| Groupes | `(shop)` et les emplacements `@modal` n'apparaissent pas dans l'URL ; `(.)photo` est une route interceptée, souvent affichée en dialogue |
| Shells | `layout.tsx` imbriqués, `getLayout` en Pages Router |
| Guards | `middleware.ts` ou `proxy.ts` et son `matcher`, `redirect()` dans une page ou un layout, `getServerSideProps` avec `redirect`, Auth.js, Clerk |
| Appels API | `fetch` dans un composant serveur, `getServerSideProps`, `getStaticProps`, SWR, TanStack Query, axios, tRPC, clients générés |
| Formulaires | `<form action={...}>`, React Hook Form, schémas Zod |
| États | `loading.tsx`, `error.tsx`, `not-found.tsx`, `<Suspense fallback>` |

- **Composants serveur** : un `fetch` exécuté côté serveur pour afficher la page est un appel de l'écran, avec `trigger: load`.
- **Server Actions** (`'use server'`) : ce ne sont pas des routes HTTP. Relève l'appel réseau fait **à l'intérieur** de l'action, avec `trigger: submit`. Si elle accède directement à une base, décris-le dans `openQuestions`.
- **`app/**/route.ts` et `pages/api/`** : ces routes forment probablement un BFF. Liste-les dans `index.json → serverRoutes`, sans en faire des écrans.
- **`rewrites`** de `next.config` : garde la route appelée par la page et décris la redirection dans `audit.summary`.

''';

/// React en application monopage.
const String reactReadingGuide = r'''
## Lire un projet React
Repère le routeur dans `package.json`, puis le point d'entrée (`main.tsx`, `App.tsx`).

| Élément | Où le trouver |
|---|---|
| Écrans et routes | React Router : `createBrowserRouter`, `<Route path element>`, `routes.ts` et fichiers de `routes/`. TanStack Router : `createFileRoute`, `routeTree.gen.ts` |
| Paramètres | `:id` ; `:id?` → `:id` avec `required: false` ; `*` ou `$` → `:slug` ; `useParams`, `useSearchParams`, `validateSearch` |
| Shells | Route parente avec `<Outlet />`, composant de mise en page |
| Guards | Composants enveloppants (`RequireAuth`, `ProtectedRoute`), `loader` ou `beforeLoad` avec `redirect`, `useBlocker` (`unsavedChanges`) |
| Appels API | `loader` et `action`, TanStack Query, RTK Query, SWR, axios, `fetch`, Apollo, thunks Redux, clients générés |
| Formulaires | React Hook Form, Formik, `<Form>`, schémas Zod ou Yup |
| États | `isLoading` / `isPending`, `error`, `<Suspense fallback>`, `errorElement`, `ErrorBoundary` |

- **Chemins imbriqués** : recompose l'URL complète à partir des routes parentes.
- **Déclencheur** : `loader`, `useQuery` et `useEffect` au montage valent `load` ; `action` et `useMutation` valent `submit` ou `action`.
- **Loaders exécutés côté serveur** (React Router en mode framework, Remix) : l'appel réseau du loader est un appel de l'écran ; les routes sans composant vont dans `serverRoutes`.

''';

/// Vue en application monopage.
const String vueReadingGuide = r'''
## Lire un projet Vue
Repère `vue-router` et sa configuration (`src/router/`), ou `unplugin-vue-router` qui déduit les routes de `src/pages/`.

| Élément | Où le trouver |
|---|---|
| Écrans et routes | Tableau `routes` de `createRouter` : `path`, `name`, `component`, `children`, `redirect` |
| Paramètres | `:id` ; `:id?` → `:id` avec `required: false` ; `:slug(.*)*` → `:slug` ; `useRoute().params` et `.query` |
| Shells | Route parente avec `<router-view />`, composant de `layouts/` |
| Guards | `router.beforeEach`, `beforeEnter`, `meta.requiresAuth` et `meta.roles`, `onBeforeRouteLeave` (`unsavedChanges`) |
| Appels API | axios et ses instances, `fetch`, actions Pinia ou Vuex, TanStack Query, `useFetch` de VueUse, Apollo, clients générés |
| Formulaires | `v-model`, VeeValidate, Vuelidate, FormKit, schémas Zod ou Yup |
| États | variables `loading` et `error`, `v-if` sur liste vide, `<Suspense>` |

- **Chemins imbriqués** : un enfant sans `/` initial s'ajoute au chemin de son parent.
- **`meta`** ne protège rien à lui seul : vérifie qu'un guard le lit.
- **Déclencheur** : un appel dans `setup`, `onMounted` ou `beforeRouteEnter` vaut `load`.

''';

/// Angular.
const String angularReadingGuide = r'''
## Lire un projet Angular
Repère les projets dans `angular.json` (ou `project.json` avec Nx) et n'audite que l'application demandée, en suivant ses bibliothèques locales.

| Élément | Où le trouver |
|---|---|
| Écrans et routes | Tableaux `Routes` : `provideRouter`, `RouterModule.forRoot` et `forChild`, `loadComponent`, `loadChildren` |
| Paramètres | `:id` ; `**` est la page introuvable ; `ActivatedRoute`, `input()` lié à la route, `withComponentInputBinding` |
| Shells | Route parente dont le composant contient `<router-outlet>` |
| Guards | `canActivate`, `canActivateChild`, `canMatch`, `canDeactivate` (`unsavedChanges`), `resolve` |
| Appels API | `HttpClient`, `httpResource`, `rxResource`, effets NgRx, services et clients générés |
| Formulaires | `FormGroup`, `FormBuilder`, `Validators`, `ngModel`, Signal Forms |
| États | `@if`, `@empty`, `@defer`, `isLoading()`, `catchError` |

- **Chemins imbriqués** : recompose l'URL complète, y compris à travers `loadChildren`.
- **Intercepteurs** (`HttpInterceptorFn`) : ajoute au chemin le préfixe fixe qu'ils posent.
- **`Observable` jamais souscrit** : sans `subscribe`, pipe `async` ou `toSignal`, l'appel n'a pas lieu.
- **Déclencheur** : constructeur, `ngOnInit`, `resolve` et `httpResource` valent `load`.
- **NgRx** : relie l'action envoyée par l'écran à l'effet qui fait l'appel.

''';

/// SvelteKit.
const String svelteKitReadingGuide = r'''
## Lire un projet SvelteKit
Tout part de `src/routes/`.

| Élément | Où le trouver |
|---|---|
| Écrans et routes | Un dossier avec `+page.svelte` = un écran et une route |
| Paramètres | `[id]` → `:id` ; `[[lang]]` → `:lang` avec `required: false` ; `[...rest]` → `:rest` ; `[id=integer]` → `:id`, le contrôle allant dans `validationRule` |
| Groupes | `(app)` n'apparaît pas dans l'URL |
| Shells | `+layout.svelte` ; `+page@.svelte` sort des mises en page parentes |
| Guards | `hooks.server.ts` (`handle`), `redirect` ou `error` dans `+layout.server.ts` et `+page.server.ts`, `beforeNavigate` (`unsavedChanges`) |
| Appels API | `fetch` des fonctions `load`, `fetch` dans un composant, fonctions distantes (`*.remote.ts`), clients générés |
| Formulaires | `<form method="POST">` avec `use:enhance`, `actions` de `+page.server.ts`, Superforms, schémas Zod |
| États | `{#await}`, `{:else}` d'un `{#each}`, `+error.svelte`, `navigating` |

- **`load` côté serveur** : son appel réseau est un appel de l'écran, avec `trigger: load`. Un `load` de layout ne compte pas pour chaque écran : signale-le dans `audit.summary`.
- **`actions`** : relève l'appel réseau fait à l'intérieur, avec `trigger: submit`. Un accès direct à une base va dans `openQuestions`.
- **`+server.ts`** : ces routes forment probablement un BFF. Liste-les dans `index.json → serverRoutes`.

''';

/// Toute autre technologie.
const String genericReadingGuide = r'''
## Lire un projet d'une autre technologie
Commence par identifier la technologie, sa version, son routeur, sa gestion d'état et son client réseau, et note-les dans `application.framework` et `audit.summary`. Consulte sa documentation si tu ne la connais pas bien.

Cherche ensuite, dans cet ordre :
1. **La table des routes** : déclaration centrale, annotations, ou convention de fichiers. À défaut (application native ou de bureau), le mécanisme qui passe d'un écran à l'autre.
2. **L'écran affiché par chaque route**, et la mise en page qui l'entoure.
3. **Les contrôles d'accès** : ce qui empêche d'ouvrir une route, globalement ou route par route.
4. **Les appels réseau**, en suivant chaque écran jusqu'au client HTTP ou GraphQL.
5. **Les formulaires**, leurs validations, et les états de chargement, vide et erreur.

- **Écran sans URL** : donne-lui un chemin construit sur son nom (`/order-detail`) et écris « Chemin attribué par l'audit » dans `notes` de la route.
- **Routes serveur du même projet** : liste-les dans `index.json → serverRoutes`, sans en faire des écrans.
- **Pages rendues par le serveur** (Django, Rails, Laravel, JSP…) : un écran sans appel réseau depuis le navigateur n'a pas d'`apiCalls`. Dis-le dans `audit.summary`.
- **Application** : `kind` vaut `mobileApp` pour une application installée sur téléphone, sinon `webFront`.
- En cas de doute sur une convention, ouvre une question au lieu de supposer.

''';

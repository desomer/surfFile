# Plan de réalisation : clôture d'une feature et d'un projet

Objectif : donner une fin au parcours. Une feature livrée est constatée, reversée dans les domaines applicatifs, puis close. Ce document ne contient aucun code et ne décrit que le premier lot ; la suite est résumée en section 7.

## 1. Principes

- **Le projet décrit un changement, le domaine applicatif décrit le SI.** Après la livraison, on consulte et on fait évoluer le domaine. Le projet devient une archive.
- **On clôture une feature à la fois.** Un projet est clos quand toutes ses features le sont. Cet état est déduit, jamais saisi.
- **Rien n'est déclaré livré à la place de l'utilisateur.** L'application propose, à partir de preuves ; l'utilisateur confirme.
- **Une clôture se rouvre.** Le constat précédent est conservé.
- **Les projets existants s'ouvrent sans migration.**

## 2. Ce que le code impose

| Constat | Conséquence |
|---|---|
| « Archivée » signifie « écartée », et plusieurs analyses (impact, objets partagés, similarité) ignorent ces features | Une feature livrée a besoin de son propre statut et reste visible des analyses |
| Un jalon photographie **tout** le domaine, y compris ce que d'autres projets y ont promu sans l'avoir livré | Un jalon ne prouve pas à lui seul ce qui est en production : il doit porter la liste de ses éléments non livrés |
| Un jalon ne contient pas les règles de gestion rattachées aux contrats, ni les points d'entrée, ni les mappings sortants | Les règles entrent dans ce lot ; les deux autres viennent plus tard |
| Créer un jalon l'active par défaut comme référence des badges « Nouveau / Modifié » et des prompts Delta | L'activer pendant qu'un autre projet est en cours masquerait les nouveautés de ce projet : il faut le demander |
| Quand un second projet promeut le même objet, l'origine enregistrée sur le contrat est remplacée | L'historique des livraisons est conservé dans le constat de clôture, pas dans cette origine |
| L'état « À créer / À modifier / Existant » pilote l'estimation des coûts | La clôture n'y touche pas : tout passer à « Existant » viderait l'estimation initiale |

## 3. Statuts

| Statut | Sens | Analyses | Reste à faire |
|---|---|---|---|
| À cadrer, En cours, Validée | Inchangés | Oui | Oui |
| **Livrée** (nouveau) | En production, constat enregistré | Oui, traitée comme une feature validée | Non |
| **Abandonnée** (nouveau) | Arrêtée, avec un motif | Non | Non |
| Archivée | Inchangé : écartée ou rangée | Non | Non |

- Livrée et Abandonnée ne s'obtiennent que par la clôture. Elles n'apparaissent ni dans la liste de choix du statut, ni parmi les statuts que l'IA peut attribuer.
- Une initiative est livrée quand toutes ses features sont closes et qu'au moins une est livrée.
- Un projet est clos quand toutes ses features sont closes ou archivées et qu'au moins une est livrée ou abandonnée.

## 4. Parcours de clôture

Nouvelle page **Livrables › Clôturer**, portée feature, identifiant `feature_closure`. Quatre étapes, sans IA.

### Étape 1. Constater

Liste des exigences, règles, objets métier et écrans de la feature. Pour chacun : **Livré**, **Reporté** ou **Abandonné**.

- « Livré » est proposé si l'étape « Livraison » du contrat est terminée, ou si les tests liés ont réussi. La preuve est affichée.
- Un élément marqué « Existant » dans l'état de réalisation est aussi proposé livré.
- Un contrat déjà livré dans un jalon antérieur, partagé ou en écart avec la spec ne prouve rien.
- Sans preuve, l'élément reste « À confirmer ». Une action groupée permet de tout confirmer.
- Un test en échec est signalé, sans bloquer.
- La suite n'est accessible que lorsque tout est statué.

### Étape 2. Vérifier les domaines

Domaines qui ont reçu des objets de la feature, avec quatre alertes :

- objet livré mais jamais promu dans un domaine ;
- écart entre la spec et le domaine, repris de l'analyse de dérive existante ;
- objet reporté ou abandonné déjà présent dans un domaine. Il n'est jamais supprimé automatiquement ;
- contrat aussi modifié par un autre projet ou une autre feature en cours : il n'est pas marqué livré.

Chaque alerte ouvre la page qui permet de la corriger. On peut continuer en l'acceptant : elle est alors inscrite au constat.

### Étape 3. Traiter les restes

- Chaque élément reporté devient une demande du backlog de build, liée au projet, à la feature et à l'élément. On peut les regrouper en une seule demande.
- Les demandes liées à la feature et encore ouvertes sont proposées à « Résolue », cochées une par une.
- Une demande liée au seul projet n'est proposée qu'à la clôture de la dernière feature.

### Étape 4. Confirmer

Récapitulatif de tout ce qui sera écrit, puis :

1. création et mise à jour des demandes ;
2. étape « Livraison » terminée sur les contrats livrés ;
3. un jalon par domaine touché, nommé d'après le projet et la feature ;
4. enregistrement du constat et passage à « Livrée ».

Le jalon ne devient la référence active par défaut que si le domaine ne contient aucun élément non livré.

**Abandon :** chemin court avec motif obligatoire, liste des objets déjà promus à examiner et traitement des demandes. Aucun jalon.

## 5. Données enregistrées

**Sur la feature, le constat de clôture :** issue (livrée ou abandonnée), date, auteur, note ou motif, verdict et preuve par élément, alertes acceptées, jalons et demandes créés. Une réouverture conserve les constats précédents.

**Sur le jalon :** règles de gestion par contrat, éléments non livrés, projet et feature d'origine. Ces champs sont facultatifs : les anciens jalons restent lisibles, et l'absence de règles s'y lit « non capturé », pas « supprimé ».

**Compatibilité :** une version antérieure de SpecForge lit un statut inconnu comme « À cadrer ». Dans un workspace partagé par Git, toute l'équipe doit être à jour avant la première clôture.

## 6. Tâches

### Tâche 1. Statuts (moyen) — faite

- Ajouter les deux statuts, leur déduction pour l'initiative et le projet, et leurs badges.
- Centraliser les questions « est close », « est stabilisée », « compte dans les analyses », puis passer en revue tous les usages directs du statut.
- Principaux fichiers : `spec_initiative.dart`, `spec_remaining_work.dart`, `spec_progress_map.dart`, `cross_feature_object_analyzer.dart`, `impact_analysis_engine.dart`, `cost_calculator.dart`, `spec_app_tools.dart`, `portfolio_slicing_ai.dart`, `project_initiatives_view.dart`.

**Terminé quand :** une feature livrée reste visible dans l'analyse d'impact, protège ses objets comme une feature validée et sort du reste à faire.

### Tâche 2. Constat et jalons enrichis (moyen) — faite

- Modèle immuable du constat, enregistré avec les métadonnées de la feature (`spec_project_store.dart`).
- Règles, éléments non livrés et origine dans `domain_iteration_snapshot.dart` ; prise en compte des règles dans `design_evolution_analyzer.dart`.

**Terminé quand :** un constat survit à la fermeture, et un ancien jalon s'ouvre sans signaler de fausses suppressions.

### Tâche 3. Moteur de clôture (moyen) — faite

- Un analyseur pur, sans écriture, qui produit propositions, preuves et alertes.
- Une exécution dans l'ordre de l'étape 4. Le statut est écrit en dernier : après une erreur, la feature reste ouverte.
- Relancer après une erreur ne doit créer ni demande ni jalon en double.

**Terminé quand :** les tests couvrent la livraison complète, la livraison partielle, l'abandon, un domaine partagé par deux projets et la reprise après erreur.

### Tâche 4. Page « Clôturer » (grand) — faite

- Les quatre étapes et l'abandon, accessibles depuis les deux menus et la recherche.
- Bandeau « Livrée le … » avec **Rouvrir** sur les pages d'une feature close. Rouvrir remet la feature en cours, sans défaire les jalons ni les demandes.

**Terminé quand :** une feature peut être close, relue et rouverte sans quitter l'application.

### Tâche 5. Fin du parcours (petit) — faite

- Prochaine action : « Clôturer la feature » quand toutes ses demandes de build sont terminées, puis « Projet clos » (`spec_forge_journey.dart`).
- « Concevoir » et « Construire » peuvent enfin être « Terminé » : quand toutes les features sont closes.
- Projets clos regroupés à part dans Mes projets.
- README mis à jour.

**Terminé quand :** la prochaine action est exacte sur un projet en cours, partiellement livré et clos.

**Ordre :** 1 → 2 → 3 → 4 → 5. Chaque tâche est livrable seule, avec ses tests ; les nouveaux statuts restent inutilisés jusqu'à la tâche 4.

## 7. Hors du premier lot

- **Verrouillage réel** des features closes — fait depuis : lecture seule pour l'utilisateur, l'IA et le serveur MCP jusqu'à la réouverture.
- **Réalignement assisté** par le reverse du code.
- **Bilan** : coût estimé contre réel, délais, enseignements.
- **Points d'entrée et mappings sortants** dans les jalons.
- **Nouveau projet à partir des domaines**, avec l'existant déjà marqué « Existant » — fait depuis : carte « Faire évoluer l’existant » de la page Nouveau projet / évolution.
- **Exigences, parcours et scénarios de test** dans le patrimoine. Ils restent dans le projet clos, mais un nouveau projet à partir des domaines les y retrouve (étape **Acquis**).

## 8. Risques

| Risque | Réponse |
|---|---|
| Le statut est lu directement à plusieurs dizaines d'endroits | Tâche 1 isolée, avec un test par famille d'analyse |
| Le constat devient une corvée sur une grosse feature | Propositions avec preuves, action groupée, regroupement des reports |
| Le jalon est pris pour une photo exacte de la production | Éléments non livrés affichés sur le jalon |
| Deux projets modifient le même objet | Alerte à l'étape 2 et historique dans les constats |
| Des modifications non commitées sont en cours dans le package | Les mettre à l'abri et relever l'état des tests avant de commencer |

## 9. Décisions à valider

1. **Granularité :** clôture par feature. *Recommandé*, car les lots sortent rarement ensemble.
2. **Alertes :** acceptables avec trace au constat. *Recommandé* ; les rendre bloquantes pousserait à contourner la clôture.
3. **Verrouillage :** reporté au lot suivant. *Recommandé* pour livrer vite ; à avancer si plusieurs personnes ou agents écrivent dans les mêmes projets.

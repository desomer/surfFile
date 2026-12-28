/// Repère les objets métier d'un Reverse Spec qui ne justifient pas un objet
/// nommé et doivent être intégrés à leur parent ([ReverseSpecObjectFolding]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/reverse_spec_bundle.dart';
import 'reverse_spec_attribute_catalog.dart';

/// Objet à intégrer comme sous-objet non nommé de son unique parent.
@immutable
class ReverseSpecFoldedObject {
  /// Construit un repli.
  const ReverseSpecFoldedObject({
    required this.object,
    required this.parent,
    required this.attributePath,
  });

  /// Objet replié.
  final ReverseSpecBusinessObject object;

  /// Seul objet qui l'utilise.
  final ReverseSpecBusinessObject parent;

  /// Attribut de [parent] qui portera ses champs (ex. `customerReference`).
  final String attributePath;
}

/// Décide quels objets valeur n'ont pas à être nommés.
///
/// Un objet reste nommé s'il a une identité, un cycle de vie ou une règle, s'il
/// est utilisé à plusieurs endroits, s'il est cité par un flux, un événement ou
/// une exigence, ou si l'audit justifie de le conserver
/// (`standaloneReason`). Dans le doute, il est conservé.
abstract final class ReverseSpecObjectFolding {
  /// Objets de [bundle] à replier, par identifiant.
  ///
  /// Si [contextIds] est fourni, un objet dont le parent n'est pas importé est
  /// conservé.
  static Map<String, ReverseSpecFoldedObject> analyze(
    ReverseSpecBundle bundle, {
    Set<String>? contextIds,
    ReverseSpecAttributeCatalog? catalog,
  }) {
    final attributes = catalog ?? ReverseSpecAttributeCatalog(bundle);
    final contextByObjectId = <String, String>{};
    final objects = <String, ReverseSpecBusinessObject>{};
    for (final entry in bundle.contextFilesByBcId.entries) {
      for (final object in entry.value.businessObjects) {
        if (objects.containsKey(object.id)) continue;
        objects[object.id] = object;
        contextByObjectId[object.id] = entry.key;
      }
    }

    final usages = <String, List<(ReverseSpecBusinessObject, String)>>{};
    for (final object in objects.values) {
      final carried = <String>{};
      void visit(List<BusinessAttribute> items, String prefix) {
        for (final attribute in items) {
          final path = '$prefix${attribute.name}';
          if (attribute.type == BusinessAttributeType.reference) {
            carried.add(attribute.referenceObjectId);
            usages
                .putIfAbsent(attribute.referenceObjectId, () => [])
                .add((object, path));
          }
          visit(attribute.children, '$path.');
        }
      }

      visit(attributes.attributesOf(object), '');
      for (final relation in object.relations) {
        // Lien sans attribut porteur : rien ne pourrait accueillir les champs.
        if (carried.add(relation.targetObjectId)) {
          usages
              .putIfAbsent(relation.targetObjectId, () => [])
              .add((object, ''));
        }
      }
    }

    final cited = _citedObjectIds(bundle, objects.values);
    final folded = <String, ReverseSpecFoldedObject>{};
    for (final object in objects.values) {
      final places = usages[object.id] ?? const [];
      if (places.length != 1 || cited.contains(object.id)) continue;
      final (parent, path) = places.single;
      if (path.isEmpty || parent.id == object.id) continue;
      if (contextIds != null &&
          !contextIds.contains(contextByObjectId[parent.id])) {
        continue;
      }
      if (_deservesName(object, attributes)) continue;
      folded[object.id] = ReverseSpecFoldedObject(
        object: object,
        parent: parent,
        attributePath: path,
      );
    }

    // Une chaîne de replis doit aboutir à un objet conservé.
    for (final id in folded.keys.toList()) {
      final seen = <String>{};
      var current = id;
      while (folded.containsKey(current) && seen.add(current)) {
        current = folded[current]!.parent.id;
      }
      // Au-delà de trois niveaux, l'import ne déplie plus les champs.
      if (folded.containsKey(current) || seen.length > 3) folded.remove(id);
    }

    // Ne jamais dépasser la taille maximale d'un objet : garder alors nommés les
    // sous-objets les plus volumineux.
    int sizeOf(ReverseSpecBusinessObject object) {
      int count(BusinessAttribute attribute) {
        final target = folded[attribute.referenceObjectId];
        return attribute.type == BusinessAttributeType.reference &&
                target != null
            ? 1 + sizeOf(target.object)
            : 1 + attribute.children.fold(0, (sum, c) => sum + count(c));
      }

      return attributes
          .attributesOf(object)
          .fold(0, (sum, attribute) => sum + count(attribute));
    }

    for (final host in objects.values) {
      if (folded.containsKey(host.id)) continue;
      while (sizeOf(host) > BusinessObjectSpec.maxAttributesPerObject) {
        final inside = folded.values.where((f) => f.parent.id == host.id);
        if (inside.isEmpty) break;
        final largest = inside.reduce(
          (a, b) => sizeOf(a.object) >= sizeOf(b.object) ? a : b,
        );
        folded.remove(largest.object.id);
      }
    }
    return Map<String, ReverseSpecFoldedObject>.unmodifiable(folded);
  }

  static bool _deservesName(
    ReverseSpecBusinessObject object,
    ReverseSpecAttributeCatalog catalog,
  ) {
    if (!object.isValueObject ||
        object.standaloneReason.isNotEmpty ||
        object.lifecycleStates.isNotEmpty ||
        object.invariants.isNotEmpty ||
        object.relationNotes.isNotEmpty) {
      return true;
    }
    final attributes = catalog.attributesOf(object);
    if (attributes.isEmpty) return true;
    if (attributes.any((a) => a.unique || a.name.toLowerCase() == 'id')) {
      return true;
    }
    final carried = {for (final a in attributes) a.referenceObjectId};
    return object.relations.any((r) => !carried.contains(r.targetObjectId));
  }

  static Set<String> _citedObjectIds(
    ReverseSpecBundle bundle,
    Iterable<ReverseSpecBusinessObject> objects,
  ) {
    final idByName = <String, String>{
      for (final object in objects)
        for (final name in [object.name, ...object.technicalNames])
          name.trim().toLowerCase(): object.id,
    };
    final cited = <String>{};
    void citeRule(ReverseSpecBusinessRule rule) {
      cited.addAll(rule.targetObjectIds);
      for (final path in rule.targetAttributes) {
        final owner = idByName[path.split('.').first.trim().toLowerCase()];
        if (path.contains('.') && owner != null) cited.add(owner);
      }
    }

    bundle.macroBusinessRules.forEach(citeRule);
    for (final ctx in bundle.contextFilesByBcId.values) {
      ctx.businessRules.forEach(citeRule);
      for (final event in ctx.domainEvents) {
        cited.addAll(event.businessObjectIds);
      }
      for (final flow in ctx.eventStormFlows) {
        cited.addAll(flow.steps.map((step) => step.aggregateObjectId));
      }
    }
    for (final bdd in bundle.bddFilesByBcId.values) {
      for (final capability in bdd.capabilities) {
        for (final requirement in capability.requirements) {
          cited.addAll(requirement.businessObjectIds);
        }
      }
    }
    return cited;
  }
}

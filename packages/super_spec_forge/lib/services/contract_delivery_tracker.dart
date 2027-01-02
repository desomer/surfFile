/// Repère les contrats modifiés après leur livraison ([ContractDeliveryTracker],
/// [ContractDelivery]).
library;

import 'dart:convert';

import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';

/// Lecture de la livraison réelle d'un contrat.
///
/// L'étape « Livraison » ne recule jamais d'elle-même : c'est la comparaison
/// avec l'empreinte prise à la livraison qui dit si le contrat a changé depuis.
extension ContractDelivery on DomainContracts {
  static final Expando<Map<String, bool>> _modified = Expando();

  /// Vrai si l'étape « Livraison » de [entryId] est terminée.
  bool isMarkedDelivered(String entryId) =>
      details[entryId]?.states[ContractStage.delivery] == ContractStatus.done;

  /// Vrai si [entryId] a été livré puis modifié.
  bool isModifiedSinceDelivery(String entryId) {
    if (!isMarkedDelivered(entryId)) return false;
    final delivered = details[entryId]!.deliveredFingerprint;
    // Livré avant l'apparition des empreintes : aucun écart connu.
    if (!delivered.startsWith(ContractDeliveryTracker.versionPrefix)) {
      return false;
    }
    // Un document est immuable : le résultat vaut pour toute sa durée de vie.
    return (_modified[this] ??= <String, bool>{}).putIfAbsent(
      entryId,
      () => ContractDeliveryTracker.fingerprintOf(this, entryId) != delivered,
    );
  }

  /// Vrai si l'état actuel de [entryId] est livré.
  bool isDelivered(String entryId) =>
      isMarkedDelivered(entryId) && !isModifiedSinceDelivery(entryId);

  /// Métadonnées de [entryId] où son état actuel est livré.
  ContractDetails deliveredDetailsOf(String entryId) {
    final current = details[entryId] ?? ContractDetails.defaults;
    return current.copyWith(
      states: {...current.states, ContractStage.delivery: ContractStatus.done},
      deliveredFingerprint: ContractDeliveryTracker.fingerprintOf(
        this,
        entryId,
      ),
    );
  }

  /// Métadonnées de [entryId] après un clic sur [stage]. Sur un contrat modifié
  /// depuis sa livraison, le clic confirme la livraison de son état actuel.
  ContractDetails detailsAfterStageTap(String entryId, ContractStage stage) {
    if (stage == ContractStage.delivery && isModifiedSinceDelivery(entryId)) {
      return deliveredDetailsOf(entryId);
    }
    final current = details[entryId] ?? ContractDetails.defaults;
    return current.copyWith(
      states: {
        ...current.states,
        stage: nextContractStatus(current.states[stage]),
      },
    );
  }
}

/// Prend et conserve l'empreinte des contrats au moment de leur livraison.
abstract final class ContractDeliveryTracker {
  /// Préfixe de version : une empreinte d'un autre format n'est pas comparée.
  static const String versionPrefix = 'v1:';

  /// Champs sans effet sur ce qui est développé : les changer ne remet pas une
  /// livraison en cause.
  static const Set<String> _documentationKeys = <String>{
    'id',
    'title',
    'label',
    'description',
    'notes',
    'comment',
    'example',
    'examples',
  };

  /// Empreinte du contenu développé de [entryId], ou vide s'il n'existe plus.
  static String fingerprintOf(DomainContracts contracts, String entryId) {
    final entry = contracts.entryById(entryId);
    if (entry == null) return '';
    final object = contracts.objectFor(entry).toJson()
      // Libellé métier ; le nom technique est conservé.
      ..remove('name');
    final rules = [
      for (final rule in contracts.businessRulesFor(entry))
        if (rule.active) _canonical(_ruleContent(rule)),
    ]..sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));
    final content = jsonEncode([
      entry.name,
      entry.type,
      _canonical(object),
      _canonical(contracts.domainLayerFor(entry).toJson()),
      rules,
    ]);
    return '$versionPrefix${_hash(content, 0x811c9dc5)}'
        '${_hash(content, 0x01234567)}';
  }

  /// Complète [next] avant son enregistrement : chaque contrat livré y porte
  /// l'empreinte de ce qui a été livré.
  static DomainCatalog track(DomainCatalog previous, DomainCatalog next) {
    final previousById = {for (final d in previous.domains) d.id: d.contracts};
    var changed = false;
    final domains = <FunctionalDomain>[];
    for (final domain in next.domains) {
      final contracts = domain.contracts;
      final before = previousById[domain.id];
      if (contracts == null || identical(contracts, before)) {
        domains.add(domain);
        continue;
      }
      final stamped = _trackContracts(before, contracts);
      changed = changed || !identical(stamped, contracts);
      domains.add(
        identical(stamped, contracts)
            ? domain
            : domain.copyWith(contracts: stamped),
      );
    }
    return changed ? next.copyWith(domains: domains) : next;
  }

  static DomainContracts _trackContracts(
    DomainContracts? before,
    DomainContracts contracts,
  ) {
    final stamped = <String, ContractDetails>{};
    for (final MapEntry(key: entryId, value: detail)
        in contracts.details.entries) {
      if (!contracts.isMarkedDelivered(entryId)) continue;
      if (contracts.entryById(entryId) == null) continue;
      final wasDelivered = before?.isMarkedDelivered(entryId) ?? false;
      final known = before?.details[entryId]?.deliveredFingerprint ?? '';
      final own = detail.deliveredFingerprint;
      final fingerprint = !wasDelivered
          ? fingerprintOf(contracts, entryId)
          // Livraison explicitement confirmée par l'appelant.
          : own.isNotEmpty && own != known
          ? own
          : known.isNotEmpty
          ? known
          // Livré avant les empreintes : la référence est l'état d'avant.
          : fingerprintOf(before!, entryId);
      if (fingerprint.isEmpty || fingerprint == own) continue;
      stamped[entryId] = detail.copyWith(deliveredFingerprint: fingerprint);
    }
    return stamped.isEmpty
        ? contracts
        : contracts.patch(contracts.source, {...contracts.details, ...stamped});
  }

  static Map<String, Object?> _ruleContent(BusinessRuleSpec rule) => {
    'code': rule.code.trim(),
    'category': rule.category.name,
    'trigger': rule.trigger.trim(),
    'condition': rule.condition.trim(),
    'effect': rule.effect.trim(),
    'errorMessage': rule.errorMessage.trim(),
    'targetAttributes': [...rule.targetAttributes]..sort(),
    'detail': rule.detailedSpec.trim(),
  };

  static Object? _canonical(Object? value) => switch (value) {
    final Map<Object?, Object?> map => {
      for (final key in map.keys.map((k) => '$k').toList()..sort())
        if (!_documentationKeys.contains(key)) key: _canonical(map[key]),
    },
    final List<Object?> list => [for (final item in list) _canonical(item)],
    _ => value,
  };

  /// FNV-1a sur 32 bits.
  static String _hash(String content, int seed) {
    var hash = seed;
    for (final byte in utf8.encode(content)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}

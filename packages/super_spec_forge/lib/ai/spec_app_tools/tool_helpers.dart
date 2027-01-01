part of '../spec_app_tools.dart';

Map<String, Object?> _lotSummaryToJson(CostLotSummary lot) => <String, Object?>{
  'itemCount': lot.itemCount,
  'wbsOptimisticDays': _round2(lot.wbsOptimisticDays),
  'wbsExpectedDays': _round2(lot.wbsExpectedDays),
  'wbsPessimisticDays': _round2(lot.wbsPessimisticDays),
  'wbsP80Days': _round2(lot.wbsP80Days),
  'transverseDays': _round2(lot.transverseDays),
  'contingencyDays': _round2(lot.contingencyDays),
  'classicTotalDays': _round2(lot.classicTotalDays),
  'classicTotalCost': _round2(lot.classicTotalCost),
  'aiWbsExpectedDays': _round2(lot.aiWbsExpectedDays),
  'aiTransverseDays': _round2(lot.aiTransverseDays),
  'aiContingencyDays': _round2(lot.aiContingencyDays),
  'aiTotalDays': _round2(lot.aiTotalDays),
  'aiTotalCost': _round2(lot.aiTotalCost),
  'effectiveTotalDays': _round2(lot.effectiveTotalDays),
  'effectiveTotalCost': _round2(lot.effectiveTotalCost),
  'effectiveP80Cost': _round2(lot.effectiveP80Cost),
  'aiSavedDays': _round2(lot.aiSavedDays),
  'aiSavedCost': _round2(lot.aiSavedCost),
  'byDiscipline': <String, Object?>{
    for (final entry in lot.byDiscipline.entries)
      entry.key.name: <String, Object?>{
        'itemCount': entry.value.itemCount,
        'classicExpectedDays': _round2(entry.value.classicExpectedDays),
        'aiExpectedDays': _round2(entry.value.aiExpectedDays),
        'classicCost': _round2(entry.value.classicCost),
        'aiCost': _round2(entry.value.aiCost),
        'savedDays': _round2(entry.value.savedDays),
        'savedCost': _round2(entry.value.savedCost),
      },
  },
};

double _round2(double value) =>
    value.isFinite ? (value * 100.0).roundToDouble() / 100.0 : 0.0;

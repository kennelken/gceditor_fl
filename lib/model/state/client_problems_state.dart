import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gceditor/consts/consts.dart';
import 'package:gceditor/consts/loc.dart';
import 'package:gceditor/main.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db_model_problems.dart';
import 'package:gceditor/model/state/client_state.dart';
import 'package:gceditor/model/state/style_state.dart';

import '../model_root.dart';
import 'service/client_navigation_service.dart';

export 'package:gceditor/model/db_model_problems.dart';

final clientProblemsStateProvider = ChangeNotifierProvider((ref) {
  final notifier = ClientProblemsStateNotifier(ClientProblemsState());
  ref.read(clientStateProvider).addListener(
    () {
      final model = ref.read(clientStateProvider).state.model;
      notifier.updateProblems(model);
    },
  );
  return notifier;
});

class ClientProblemsState {
  List<DbModelProblem> problems = [];
  final Map<ProblemSeverity, List<DbModelProblem>> _errorsBySeverity = {};
  int warningsCount = 0;
  int errorsCount = 0;
  int currentProblemIndex = -1;

  void _setProblems(List<DbModelProblem> problems) {
    this.problems = problems;

    _errorsBySeverity.clear();
    for (var severity in ProblemSeverity.values) {
      _errorsBySeverity[severity] = [];
    }
    for (var problem in problems) {
      _errorsBySeverity[problem.severity]!.add(problem);
    }
  }

  List<DbModelProblem> getProblems(ProblemSeverity severity) {
    return _errorsBySeverity[severity] ?? [];
  }
}

class ClientProblemsStateNotifier extends ChangeNotifier {
  final ClientProblemsState state;

  DbModel? _needUpdateModel;
  bool _isUpdating = false;

  ClientProblemsStateNotifier(this.state);

  void updateProblems(DbModel model) async {
    _needUpdateModel = model;
    _updateIfRequired();
  }

  void _updateIfRequired() async {
    if (_isUpdating) //
      return;

    if (_needUpdateModel != null) {
      final model = _needUpdateModel!;
      _needUpdateModel = null;
      _isUpdating = true;

      final modelJson = jsonEncode(model.toJson());

      late final List<DbModelProblem> computeResult;
      if (kIsWeb) {
        computeResult = await compute(computeProblems, modelJson);
      } else {
        computeResult = await computer.compute(
          computeProblems,
          param: modelJson, // optional
        );
      }

      state._setProblems(computeResult);

      notifyListeners();
      _isUpdating = false;
      _updateIfRequired();
    }
  }

  void focusOnNextProblem(DbModelProblem? problem) {
    if (state.problems.isEmpty) //
      return;

    var nextProblem = problem;
    if (nextProblem != null) {
      state.currentProblemIndex = state.problems.indexOf(problem!);
    } else {
      state.currentProblemIndex = (state.currentProblemIndex + 1) % state.problems.length;
      nextProblem = state.problems[state.currentProblemIndex];
    }

    if (nextProblem.tableId != null && nextProblem.rowIndex != null) {
      providerContainer.read(clientNavigationServiceProvider).focusOn(
            NavigationData.toTable(
              tableId: nextProblem.tableId!,
              fieldId: nextProblem.fieldId,
              rowIndex: nextProblem.rowIndex!,
            ),
          );
    } else if (nextProblem.classId != null) {
      providerContainer.read(clientNavigationServiceProvider).focusOn(
            NavigationData.toClassProperties(
              classId: nextProblem.classId!,
            ),
          );
    }

    notifyListeners();
  }
}

extension DbModelProblemUi on DbModelProblem {
  String getDescription() {
    final baseDesc = () {
      switch (type) {
        case ProblemType.invalidReference:
          return Loc.get.problemInvalidReference;
        case ProblemType.invalidValue:
          return Loc.get.problemInvalidValue;
        case ProblemType.notUniqueValue:
          return Loc.get.problemValueIsNotUnique;
        case ProblemType.repeatingSetValue:
          return Loc.get.problemRepeatingSetValue;
        case ProblemType.repeatingDictionaryKey:
          return Loc.get.problemRepeatingDictionaryKey;
        case ProblemType.unsupportedInheritance:
          return Loc.get.problemUnsupportedInheritance;
        case ProblemType.unsupportedInterface:
          return Loc.get.problemUnsupportedInterface;
        case ProblemType.unsupportedValueType:
          return Loc.get.problemUnsupportedValueType;
        case ProblemType.unsupportedReferenceType:
          return Loc.get.problemUnsupportedReferenceType;
        case ProblemType.unsupportedDictionaryKeyType:
          return Loc.get.problemUnsupportedDictionaryKeyType;
        case ProblemType.unsupportedRecursiveValueType:
          return Loc.get.problemUnsupportedRecursiveValueType;
      }
    }();
    if (details != null && details!.isNotEmpty) {
      return '$baseDesc ($details)';
    }
    return baseDesc;
  }

  Color get color {
    switch (severity) {
      case ProblemSeverity.error:
        return kColorAccentRed2;

      case ProblemSeverity.warning:
        return kColorAccentYellow;
    }
  }

  InputDecoration inputDecoration(bool isSelected) {
    switch (severity) {
      case ProblemSeverity.error:
        return isSelected ? kStyle.kInputTextStyleError : kStyle.kInputTextStyleErrorTransparent;

      case ProblemSeverity.warning:
        return isSelected ? kStyle.kInputTextStyleWarning : kStyle.kInputTextStyleWarningTransparent;
    }
  }
}

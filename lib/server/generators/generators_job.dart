import 'dart:convert';

import 'package:darq/darq.dart';
import 'package:gceditor/main.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/model_root.dart';
import 'package:gceditor/model/state/app_state.dart';
import 'package:gceditor/model/state/log_state.dart';
import 'package:gceditor/server/generators/generators_common.dart';
import 'package:gceditor/server/generators/generators_executor.dart';

export 'package:gceditor/server/generators/generators_common.dart';

class GeneratorsJob {
  Future<List<GeneratorResult>> start(DbModel model, String user) async {
    final results = <GeneratorResult>[];

    final generators = model.settings.generators;
    if (generators!.isEmpty) {
      providerContainer.read(logStateProvider).addMessage(LogEntry(LogLevel.warning, 'generators list is empty'));
      return results;
    }

    final modelJson = jsonEncode(model.toJson());

    final allTasks = <Future>[];
    var numErrors = 0;
    final numGenerators = generators.length;

    final outputFolder = providerContainer.read(appStateProvider).state.output!;

    for (var i = 0; i < generators.length; i++) {
      final generatorType = generators[i].$type;

      final task = computer.compute(
        _executeGenerator,
        param: Tuple4(modelJson, i, outputFolder.path, user), // optional
      );

      allTasks.add(task);

      task.then(
        (result) {
          results.add(result);
          if (!result.success) {
            numErrors++;
            providerContainer
                .read(logStateProvider)
                .addMessage(LogEntry(LogLevel.error, 'Generator "${generatorType!.name}" failed with error: "${result.error}"'));
          } else {
            providerContainer.read(logStateProvider).addMessage(LogEntry(LogLevel.log, 'Generator "${generatorType!.name}" finished'));
          }
        },
      );
    }

    await Future.wait(allTasks);
    providerContainer
        .read(logStateProvider)
        .addMessage(LogEntry(LogLevel.warning, 'All $numGenerators generators finished. Errors count: $numErrors'));
    return results;
  }
}

Future<GeneratorResult> _executeGenerator(Tuple4<String, int, String, String> params) {
  final model = DbModel.fromJson(jsonDecode(params.item0));
  return executeGenerator(
    model: model,
    generatorData: model.settings.generators![params.item1],
    outputFolder: params.item2,
    user: params.item3,
  );
}

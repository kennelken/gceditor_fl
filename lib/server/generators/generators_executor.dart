import 'package:gceditor/consts/formats.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/generator_csharp.dart';
import 'package:gceditor/model/db/generator_gdscript.dart';
import 'package:gceditor/model/db/generator_java.dart';
import 'package:gceditor/model/db/generator_json.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/server/generators/generator_csharp_runner.dart';
import 'package:gceditor/server/generators/generator_gdscript_runner.dart';
import 'package:gceditor/server/generators/generator_java_runner.dart';
import 'package:gceditor/server/generators/generator_json_runner.dart';
import 'package:gceditor/server/generators/generator_rust_runner.dart';
import 'package:gceditor/server/generators/generators_common.dart';

/// Runs a single generator. Does not depend on the application state, so can be used in isolates and headless tools.
Future<GeneratorResult> executeGenerator({
  required DbModel model,
  required BaseGenerator generatorData,
  required String outputFolder,
  required String user,
}) async {
  final additionalInfo = GeneratorAdditionalInformation(
    date: '${kDateTimeFormat.format(DateTime.now().toUtc())} UTC',
    user: user,
  );

  final generatorType = generatorData.$type!;
  switch (generatorType) {
    case GeneratorType.undefined:
      return GeneratorResult.error('Unexpected generator type "${generatorData.$type!.name}"');

    case GeneratorType.json:
      return await GeneratorJsonRunner().execute(outputFolder, model, generatorData as GeneratorJson, additionalInfo);

    case GeneratorType.csharp:
      return await GeneratorCsharpRunner().execute(outputFolder, model, generatorData as GeneratorCsharp, additionalInfo);

    case GeneratorType.java:
      return await GeneratorJavaRunner().execute(outputFolder, model, generatorData as GeneratorJava, additionalInfo);

    case GeneratorType.gdscript:
      return await GeneratorGdscriptRunner().execute(outputFolder, model, generatorData as GeneratorGdscript, additionalInfo);

    case GeneratorType.rust:
      return await GeneratorRustRunner().execute(outputFolder, model, generatorData as GeneratorRust, additionalInfo);
  }
}

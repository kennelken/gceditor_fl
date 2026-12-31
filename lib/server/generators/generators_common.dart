import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:gceditor/consts/config.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:path/path.dart' as path;

class GeneratorResult {
  String? error;
  bool success = false;

  GeneratorResult.success() {
    success = true;
  }

  GeneratorResult.error(this.error) {
    success = false;
  }
}

abstract class BaseGeneratorRunner<T extends BaseGenerator> {
  /// Ends a line of generated code that only tells when or by whom it was made.
  static const stampMarker = 'gceditor:stamp';

  Future<GeneratorResult> execute(String outputFolder, DbModel model, T data, GeneratorAdditionalInformation additionalInfo);
}

class GeneratorAdditionalInformation {
  String date = '';
  String user = '';

  GeneratorAdditionalInformation({
    required this.date,
    required this.user,
  });
}

mixin OutputFolderSaver {
  Future<String?> saveToFile({required String outputFolder, required String fileName, required String fileExtension, required String data}) async {
    try {
      final file = _getFile(outputFolder: outputFolder, fileName: fileName, fileExtension: fileExtension);

      if (!await file.exists()) {
        await file.create(recursive: true);
      }

      await file.writeAsString(data);
      // ignore: unused_catch_stack
    } catch (e, callstack) {
      return e.toString();
    }

    return null;
  }

  Future<String?> readFromFile({required String outputFolder, required String fileName, required String fileExtension}) async {
    try {
      final file = _getFile(outputFolder: outputFolder, fileName: fileName, fileExtension: fileExtension);
      if (!await file.exists()) //
        return null;

      return await file.readAsString();
    } catch (e) {
      return null;
    }
  }

  File _getFile({required String outputFolder, required String fileName, required String fileExtension}) {
    final fullPath = path.join(outputFolder, '$fileName.$fileExtension');
    final file = File(fullPath);
    return file;
  }
}

mixin FilesComparer {
  bool resultChanged(String newResult, String? oldResult, String payloadBeginning) {
    if (oldResult == null || oldResult.isEmpty) //
      return true;

    final payloadStartOldResult = oldResult.indexOf(payloadBeginning);
    final payloadStartNewResult = newResult.indexOf(payloadBeginning);

    if (payloadStartOldResult <= -1 && payloadStartNewResult <= -1) //
      return false;

    if (payloadStartOldResult <= -1 || payloadStartNewResult <= -1) //
      return true;

    final hashOld = _getHash(oldResult, payloadStartOldResult);
    final hashNew = _getHash(newResult, payloadStartNewResult);

    return hashOld != hashNew;
  }

  /// For generated code, which starts with three lines of header: the title, the date and the user.
  /// A new date or user alone is not a change.
  bool codeChanged(String newResult, String? oldResult) {
    if (oldResult == null || oldResult.isEmpty) //
      return true;

    // Only the header and the marked lines tell when and by whom a file was made. A change there alone is no change.
    String withoutStamps(String input) => input
        .replaceAll(Config.newLinePattern, Config.newLineSymbol)
        .split(Config.newLineSymbol)
        .skip(3)
        .where((line) => !line.endsWith(BaseGeneratorRunner.stampMarker))
        .join(Config.newLineSymbol);

    return withoutStamps(newResult) != withoutStamps(oldResult);
  }

  String _getHash(String input, int startingFrom) {
    return md5.convert(utf8.encode(input.substring(startingFrom).replaceAll(Config.newLinePattern, Config.newLineSymbol))).toString();
  }
}

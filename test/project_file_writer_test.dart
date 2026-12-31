import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/server/project_file_writer.dart';

void main() {
  test('A project file that was changed by others stays until the model changes', () async {
    final folder = Directory.systemTemp.createTempSync('gceditor_project_writer_test');
    try {
      final file = File('${folder.path}/project.json')..writeAsStringSync('as read');
      final writer = ProjectFileWriter(file)..remember('as read');

      file.writeAsStringSync('changed outside');
      expect(await writer.write('as read'), isFalse);
      expect(file.readAsStringSync(), 'changed outside');

      expect(await writer.write('changed inside'), isTrue);
      expect(file.readAsStringSync(), 'changed inside');

      file.writeAsStringSync('changed outside again');
      expect(await writer.write('changed inside'), isFalse);
      expect(file.readAsStringSync(), 'changed outside again');
    } finally {
      folder.deleteSync(recursive: true);
    }
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_dictionary_item.dart';
import 'package:gceditor/model/db/data_table_cell_list_inline_item.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/data_table_row.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/enum_value.dart';
import 'package:gceditor/model/db/generator_csharp.dart';
import 'package:gceditor/model/db/generator_gdscript.dart';
import 'package:gceditor/model/db/generator_java.dart';
import 'package:gceditor/model/db/generator_json.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/state/db_model_factory.dart';
import 'package:gceditor/server/generators/generator_csharp_runner.dart';
import 'package:gceditor/server/generators/generator_gdscript_runner.dart';
import 'package:gceditor/server/generators/generator_java_runner.dart';
import 'package:gceditor/server/generators/generator_json_runner.dart';
import 'package:gceditor/server/generators/generator_rust_runner.dart';
import 'package:gceditor/server/generators/generators_job.dart';

// The generated loader of every language is run on good data, which must load, and on broken data, which must not.
// A test is skipped on a machine without the tools of its language. Where they are not found by themselves:
//   GODOT                      the Godot 4 executable, if it is not on the PATH
//   GCEDITOR_JACKSON_CLASSPATH the Jackson jars for Java, if they are not in the Maven or Gradle cache

ClassMetaFieldDescription _field(String id, ClassFieldType type, {String? classId, ClassFieldType? keyType, ClassFieldType? valueType}) {
  final field = ClassMetaFieldDescription()
    ..id = id
    ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: type, classId: classId);
  if (keyType != null) field.keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: keyType);
  if (valueType != null) field.valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: valueType, classId: classId);
  return field;
}

DbModel _model() {
  final model = DbModel();
  model.classes.add(ClassMetaEntityEnum()
    ..id = 'Element'
    ..values = [EnumValue()..id = 'Fire', EnumValue()..id = 'Water']);
  model.classes.add(ClassMetaEntity()
    ..id = 'Cost'
    ..classType = ClassType.valueType
    ..fields = [_field('Count', ClassFieldType.int)]);
  model.classes.add(ClassMetaEntity()
    ..id = 'Gear'
    ..fields = [
      _field('Level', ClassFieldType.int),
      _field('Weight', ClassFieldType.float),
      _field('Title', ClassFieldType.string),
      _field('Active', ClassFieldType.bool),
      _field('Element', ClassFieldType.reference, classId: 'Element'),
      _field('Next', ClassFieldType.reference, classId: 'Gear'),
      _field('Size', ClassFieldType.vector2Int),
      _field('Tags', ClassFieldType.list, valueType: ClassFieldType.string),
      _field('Counts', ClassFieldType.dictionary, keyType: ClassFieldType.string, valueType: ClassFieldType.int),
      _field('Costs', ClassFieldType.listInline, classId: 'Cost', valueType: ClassFieldType.reference),
    ]);

  DataTableRow row(String id, String next) => DataTableRow()
    ..id = id
    ..values = [
      DataTableCellValue.simple(3),
      DataTableCellValue.simple(1.5),
      DataTableCellValue.simple('Sword'),
      DataTableCellValue.simple(true),
      DataTableCellValue.simple('Water'),
      DataTableCellValue.simple(next),
      DataTableCellValue.simple('1;2'),
      DataTableCellValue.list(['a', 'b']),
      DataTableCellValue.list([DataTableCellDictionaryItem.values(key: 'x', value: 5)]),
      DataTableCellValue.list([
        DataTableCellListInlineItem.values(values: [7]),
      ]),
    ];

  model.tables.add(TableMetaEntity()
    ..id = 'Items'
    ..classId = 'Gear'
    ..rows = [row('First', 'Second'), row('Second', '')]);
  model.cache.invalidate();
  return model;
}

typedef _Json = Map<String, dynamic>;

_Json _row(_Json data) => (data['tables']['Items'] as List).first as _Json;

/// Each breaks good data in one way.
final _faults = <String, void Function(_Json data)>{
  'missing_number': (d) => _row(d).remove('Level'),
  'missing_text': (d) => _row(d).remove('Title'),
  'missing_enum': (d) => _row(d).remove('Element'),
  'missing_reference': (d) => _row(d).remove('Next'),
  'missing_list': (d) => _row(d).remove('Tags'),
  'missing_dictionary': (d) => _row(d).remove('Counts'),
  'missing_inline_field': (d) => (_row(d)['Costs'] as List).first.remove('Count'),
  'null_value': (d) => _row(d)['Weight'] = null,
  'broken_reference': (d) => _row(d)['Next'] = 'Nothing',
  'unknown_enum': (d) => _row(d)['Element'] = 'Earth',
  'empty_enum': (d) => _row(d)['Element'] = '',
  'text_for_number': (d) => _row(d)['Level'] = 'many',
  'text_for_decimal': (d) => _row(d)['Weight'] = 'heavy',
  'fraction_for_whole_number': (d) => _row(d)['Level'] = 2.5,
  'number_for_text': (d) => _row(d)['Title'] = 5,
  'wrong_bool': (d) => _row(d)['Active'] = 5,
  'short_vector': (d) => _row(d)['Size'] = [1],
  'text_for_list': (d) => _row(d)['Tags'] = 'a',
  'list_for_dictionary': (d) => _row(d)['Counts'] = [1],
  'text_for_inline_list': (d) => _row(d)['Costs'] = 'none',
  'number_for_inline_item': (d) => _row(d)['Costs'] = [1],
  'row_is_not_an_object': (d) => (d['tables']['Items'] as List).add(1),
  'missing_table': (d) => (d['tables'] as _Json).remove('Items'),
  'unknown_table': (d) => d['tables']['Other'] = <dynamic>[],
  // Both have to be reported, not only the first one.
  'two_faults': (d) {
    _row(d).remove('Title');
    _row(d)['Next'] = 'Nothing';
  },
};

final _info = GeneratorAdditionalInformation(date: '2000-01-01', user: 'Test');

/// Writes `good.json` and one file for every fault into [folder].
Future<List<File>> _writeData(Directory folder, DbModel model) async {
  final json = GeneratorJson()
    ..fileName = 'good'
    ..fileExtension = 'json';
  final result = await GeneratorJsonRunner().execute(folder.path, model, json, _info);
  expect(result.success, isTrue, reason: result.error);

  final good = File('${folder.path}/good.json');
  return [
    good,
    for (final fault in _faults.entries)
      File('${folder.path}/${fault.key}.json')
        ..writeAsStringSync(jsonEncode((jsonDecode(good.readAsStringSync()) as _Json)..also(fault.value))),
  ];
}

extension on _Json {
  void also(void Function(_Json) change) => change(this);
}

/// A runner prints `RESULT <file> OK` or `RESULT <file> FAILED <errors>` for every file it gets.
void _expectStrict(ProcessResult run, List<File> files) {
  final output = '${run.stdout}';
  final results = {
    for (final match in RegExp(r'^RESULT (\S+) (.*)$', multiLine: true).allMatches(output)) match[1]!.split('/').last: match[2]!,
  };

  final wrong = <String>[];
  for (final file in files) {
    final name = file.path.split('/').last;
    final result = results[name];
    final good = name == 'good.json';
    if (result == null || (good ? result != 'OK' : !result.startsWith('FAILED '))) //
      wrong.add('$name: ${result ?? 'no result'}');
  }
  expect(wrong, isEmpty, reason: '$output\n${run.stderr}');

  final both = results['two_faults.json']!;
  expect(both, allOf(contains('Title'), contains('Nothing')));
}

Future<ProcessResult?> _tryRun(String executable, List<String> arguments, {Map<String, String>? environment}) async {
  try {
    return await Process.run(executable, arguments, environment: environment);
  } on ProcessException {
    return null;
  }
}

Future<void> _inTemporaryFolder(Future<void> Function(Directory folder) body) async {
  final folder = Directory.systemTemp.createTempSync('gceditor_strict_loading_test');
  try {
    await body(folder);
  } finally {
    folder.deleteSync(recursive: true);
  }
}

String? _findJackson() {
  final fromEnvironment = Platform.environment['GCEDITOR_JACKSON_CLASSPATH'];
  if (fromEnvironment != null) return fromEnvironment;

  final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (home == null) return null;

  final jars = <String, String>{};
  for (final cache in ['$home/.m2/repository/com/fasterxml/jackson', '$home/.gradle']) {
    final folder = Directory(cache);
    if (!folder.existsSync()) continue;
    for (final file in folder.listSync(recursive: true, followLinks: false).whereType<File>()) {
      final match = RegExp(r'[/\\]jackson-(core|databind|annotations)-[\d.]+\.jar$').firstMatch(file.path);
      if (match != null) jars.putIfAbsent(match[1]!, () => file.path);
    }
  }
  return jars.length == 3 ? jars.values.join(Platform.isWindows ? ';' : ':') : null;
}

void main() {
  const timeout = Timeout(Duration(minutes: 10));

  test('The generated Rust loader is strict', () async {
    await _inTemporaryFolder((folder) async {
      final sources = Directory('${folder.path}/src')..createSync();
      File('${folder.path}/Cargo.toml').writeAsStringSync('''
[package]
name = "strict_loading_check"
version = "0.0.0"
edition = "2024"

[dependencies]
bevy_math = { version = "0.20.1", features = ["serialize"] }
serde = { version = "1", features = ["derive"] }
serde_json = "1"
''');
      final main = File('${sources.path}/main.rs')..writeAsStringSync('fn main() {}');
      final environment = {'CARGO_TARGET_DIR': '${Directory.current.path}/build/rust_compile_check'};
      Future<ProcessResult?> cargo(List<String> arguments) => _tryRun(
            'cargo',
            [arguments.first, '--quiet', '--manifest-path', '${folder.path}/Cargo.toml', ...arguments.skip(1)],
            environment: environment,
          );

      final empty = await cargo(['build']);
      if (empty == null || empty.exitCode != 0) {
        markTestSkipped('Rust cannot be built on this machine: ${empty?.stderr ?? 'cargo is not installed'}');
        return;
      }

      final model = _model();
      final settings = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_root'
        ..fileExtension = 'rs';
      final generated = await GeneratorRustRunner().execute(sources.path, model, settings, _info);
      expect(generated.success, isTrue, reason: generated.error);
      main.writeAsStringSync('''
mod model_root;
fn main() {
    for path in std::env::args().skip(1) {
        match model_root::ModelRoot::parse(&std::fs::read_to_string(&path).unwrap()) {
            Ok(_) => println!("RESULT {path} OK"),
            Err(errors) => println!("RESULT {path} FAILED {}", errors.replace('\\n', " ;; ")),
        }
    }
}
''');
      final files = await _writeData(folder, model);
      final run = await cargo(['run', '--', ...files.map((f) => f.path)]);
      expect(run!.exitCode, 0, reason: '${run.stderr}');
      _expectStrict(run, files);
    });
  }, timeout: timeout);

  test('The generated C# loader is strict', () async {
    await _inTemporaryFolder((folder) async {
      final version = await _tryRun('dotnet', ['--version']);
      if (version == null || version.exitCode != 0) {
        markTestSkipped('The .NET SDK is not installed');
        return;
      }

      final model = _model();
      final settings = DbModelFactory.generator(GeneratorType.csharp) as GeneratorCsharp
        ..namespace = 'Test'
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelRoot'
        ..fileExtension = 'cs';
      final generated = await GeneratorCsharpRunner().execute(folder.path, model, settings, _info);
      expect(generated.success, isTrue, reason: generated.error);

      final major = '${version.stdout}'.split('.').first;
      File('${folder.path}/check.csproj').writeAsStringSync('''
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net$major.0</TargetFramework>
  </PropertyGroup>
</Project>
''');
      File('${folder.path}/Program.cs').writeAsStringSync('''
using System;
using System.IO;
using Test;

foreach (var path in args)
{
    try
    {
        ModelRoot.Parse(File.ReadAllText(path), null, _ => { });
        Console.WriteLine(\$"RESULT {path} OK");
    }
    catch (GceditorParseException e)
    {
        Console.WriteLine(\$"RESULT {path} FAILED {string.Join(" ;; ", e.Errors)}");
    }
}
''');
      final files = await _writeData(folder, model);
      final run = await Process.run('dotnet', ['run', '--project', '${folder.path}/check.csproj', '--', ...files.map((f) => f.path)]);
      expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
      _expectStrict(run, files);
    });
  }, timeout: timeout);

  test('The generated Java loader is strict', () async {
    await _inTemporaryFolder((folder) async {
      final compiler = await _tryRun('javac', ['-version']);
      final jackson = _findJackson();
      if (compiler == null || compiler.exitCode != 0 || jackson == null) {
        markTestSkipped('A JDK and the Jackson jars are needed');
        return;
      }

      final model = _model();
      final settings = DbModelFactory.generator(GeneratorType.java) as GeneratorJava
        ..namespace = ''
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelRoot'
        ..fileExtension = 'java';
      final generated = await GeneratorJavaRunner().execute(folder.path, model, settings, _info);
      expect(generated.success, isTrue, reason: generated.error);

      File('${folder.path}/Program.java').writeAsStringSync('''
public class Program {
    public static void main(String[] args) throws Exception {
        for (var path : args) {
            try {
                ModelRoot.GceditorJsonParser.Parse(java.nio.file.Files.readString(java.nio.file.Path.of(path)), null, error -> {});
                System.out.println("RESULT " + path + " OK");
            } catch (ModelRoot.GceditorJsonParser.GceditorParseException e) {
                System.out.println("RESULT " + path + " FAILED " + String.join(" ;; ", e.errors));
            }
        }
    }
}
''');
      final separator = Platform.isWindows ? ';' : ':';
      final classPath = '${folder.path}$separator$jackson';
      final build = await Process.run('javac', ['-d', folder.path, '-cp', jackson, '${folder.path}/ModelRoot.java', '${folder.path}/Program.java']);
      expect(build.exitCode, 0, reason: '${build.stderr}');

      final files = await _writeData(folder, model);
      final run = await Process.run('java', ['-cp', classPath, 'Program', ...files.map((f) => f.path)]);
      expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
      _expectStrict(run, files);
    });
  }, timeout: timeout);

  test('The generated GDScript loader is strict', () async {
    await _inTemporaryFolder((folder) async {
      String? godot;
      for (final candidate in [Platform.environment['GODOT'], 'godot4', 'godot']) {
        if (candidate == null) continue;
        final version = await _tryRun(candidate, ['--version']);
        if (version != null && '${version.stdout}'.startsWith('4.')) {
          godot = candidate;
          break;
        }
      }
      if (godot == null) {
        markTestSkipped('Godot 4 is not found, set GODOT to its executable');
        return;
      }

      final model = _model();
      final settings = GeneratorGdscript()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_root'
        ..fileExtension = 'gd';
      final generated = await GeneratorGdscriptRunner().execute(folder.path, model, settings, _info);
      expect(generated.success, isTrue, reason: generated.error);

      File('${folder.path}/project.godot').writeAsStringSync('config_version=5\n');
      File('${folder.path}/check.gd').writeAsStringSync('''
extends SceneTree

func _init() -> void:
	for path in OS.get_cmdline_user_args():
		var context = ModelRoot.ParserContext.new(func(_error): pass)
		var root = ModelRoot.parse(FileAccess.get_file_as_string(path), null, Callable(), context)
		if root != null and context.errors.is_empty():
			print("RESULT %s OK" % path)
		elif root == null:
			print("RESULT %s FAILED %s" % [path, " ;; ".join(context.errors)])
		else:
			print("RESULT %s LOADED_WITH_ERRORS" % path)
	quit()
''');
      // Registers the classes of the project.
      await Process.run(godot, ['--headless', '--path', folder.path, '--import']);


      final files = await _writeData(folder, model);
      final run = await Process.run(godot, ['--headless', '--path', folder.path, '--script', 'res://check.gd', '--', ...files.map((f) => f.path)]);
      _expectStrict(run, files);
    });
  }, timeout: timeout);
}

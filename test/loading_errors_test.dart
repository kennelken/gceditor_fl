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

// The generated loader of every language is run on good and broken data. It has to load both, and to pass every
// problem of the broken data to the error handler that it is given.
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
  // A value type with rows of its own, in two tables, to be referred to and listed like a reference type.
  model.classes.add(ClassMetaEntity()
    ..id = 'Spot'
    ..classType = ClassType.valueType
    ..exportList = true
    ..fields = [_field('Depth', ClassFieldType.int)]);
  model.classes.add(ClassMetaEntity()
    ..id = 'Gear'
    ..exportList = true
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
      _field('Spot', ClassFieldType.reference, classId: 'Spot'),
      _field('Spots', ClassFieldType.list, classId: 'Spot', valueType: ClassFieldType.reference),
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
      DataTableCellValue.simple('Spot_B'),
      DataTableCellValue.list(['Spot_A', 'Spot_B']),
    ];

  TableMetaEntity spots(String id, String rowId, int depth) => TableMetaEntity()
    ..id = id
    ..classId = 'Spot'
    ..exportList = true
    ..rows = [
      DataTableRow()
        ..id = rowId
        ..values = [DataTableCellValue.simple(depth)],
    ];
  model.tables.addAll([spots('Spots', 'Spot_A', 4), spots('MoreSpots', 'Spot_B', 5)]);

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
  // Any other value in the place of a row makes the whole file unreadable for C# and Java.
  'null_row': (d) => (d['tables']['Items'] as List).add(null),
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

/// A runner loads every file with its own error handler and prints `RESULT <file> <number of rows> <errors>`,
/// where the errors are `NONE` if the handler was not called.
void _expectReported(ProcessResult run, List<File> files) {
  final output = '${run.stdout}';
  final results = {
    for (final match in RegExp(r'^RESULT (\S+) (\d+) (.*)$', multiLine: true).allMatches(output))
      match[1]!.split('/').last: (rows: int.parse(match[2]!), errors: match[3]!),
  };

  final wrong = <String>[];
  for (final file in files) {
    final name = file.path.split('/').last;
    final result = results[name];
    final rows = name == 'missing_table.json' ? 0 : 2;
    if (result == null || result.rows != rows || (result.errors == 'NONE') != (name == 'good.json')) //
      wrong.add('$name: ${result ?? 'not loaded'}');
  }
  expect(wrong, isEmpty, reason: '$output\n${run.stderr}');

  expect(results['two_faults.json']!.errors, allOf(contains('Title'), contains('Nothing')));

  // The rows themselves, got from the lists of a class and of a table and through a reference.
  expect(output, contains('LISTED 3 4 5 4 5'));
}

Future<ProcessResult?> _tryRun(String executable, List<String> arguments, {Map<String, String>? environment}) async {
  try {
    return await Process.run(executable, arguments, environment: environment);
  } on ProcessException {
    return null;
  }
}

Future<void> _inTemporaryFolder(Future<void> Function(Directory folder) body) async {
  final folder = Directory.systemTemp.createTempSync('gceditor_loading_errors_test');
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

  test('The generated Rust loader reports problems and goes on', () async {
    await _inTemporaryFolder((folder) async {
      final sources = Directory('${folder.path}/src')..createSync();
      File('${folder.path}/Cargo.toml').writeAsStringSync('''
[package]
name = "loading_errors_check"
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
use std::{cell::RefCell, rc::Rc};
fn main() {
    std::panic::set_hook(Box::new(|_| {}));
    let before = std::panic::catch_unwind(|| model_root::ModelRoot::global().tables.items.len());
    assert!(before.is_err(), "there is no global root before the first load");
    let _ = std::panic::take_hook();

    for path in std::env::args().skip(1) {
        let errors = Rc::new(RefCell::new(Vec::new()));
        let collected = errors.clone();
        let text = std::fs::read_to_string(&path).unwrap();
        if let Ok(root) = model_root::ModelRoot::parse_with_error_handler(&text, move |e| collected.borrow_mut().push(e.message)) {
            assert!(std::ptr::eq(root, model_root::ModelRoot::global()), "the latest load is the global one");
            assert!(model_root::ModelRoot::parse("").is_err());
            assert!(std::ptr::eq(root, model_root::ModelRoot::global()), "a failed load changes nothing");
            let errors = errors.borrow();
            let errors = if errors.is_empty() { "NONE".to_string() } else { errors.join(" ;; ") };
            println!("RESULT {path} {} {errors}", root.tables.items.len());
            if path.ends_with("good.json") {
                let lists = &root.lists;
                println!(
                    "LISTED {} {} {} {} {}",
                    lists.gear.first().level,
                    lists.spot.spot_a().depth,
                    lists.spot.spot_b().depth,
                    lists.spots.spot_a().depth,
                    lists.gear.first().spot.and_then(|id| id.get()).unwrap().depth
                );
            }
            if path.ends_with("missing_table.json") {
                std::panic::set_hook(Box::new(|info| println!("PANIC {info}")));
                assert!(std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| root.lists.gear.first().level)).is_err());
                let _ = std::panic::take_hook();
            }
        }
    }
}
''');
      final files = await _writeData(folder, model);
      final run = await cargo(['run', '--', ...files.map((f) => f.path)]);
      expect(run!.exitCode, 0, reason: '${run.stderr}');
      _expectReported(run, files);
          });
  }, timeout: timeout);

  test('The generated C# loader reports problems and goes on', () async {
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
    var errors = new System.Collections.Generic.List<string>();
    var root = ModelRoot.Parse(File.ReadAllText(path), null, e => errors.Add(e.Message));
    Console.WriteLine(\$"RESULT {path} {root.Tables.Items.Count} {(errors.Count == 0 ? "NONE" : string.Join(" ;; ", errors))}");
    if (path.EndsWith("good.json"))
        Console.WriteLine(\$"LISTED {root.Lists.Gear.First.Level} {root.Lists.Spot.Spot_A.Depth} {root.Lists.Spot.Spot_B.Depth} {root.Lists.Spots.Spot_A.Depth} {root.Lists.Gear.First.Spot.Depth}");
}
''');
      final files = await _writeData(folder, model);
      final run = await Process.run('dotnet', ['run', '--project', '${folder.path}/check.csproj', '--', ...files.map((f) => f.path)]);
      expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
      _expectReported(run, files);

      // The same rows built into the code instead of loaded from JSON.
      final embedded = await GeneratorCsharpRunner().execute(folder.path, model, settings..embedData = true, _info);
      expect(embedded.success, isTrue, reason: embedded.error);
      File('${folder.path}/Program.cs').writeAsStringSync('''
using System;
using Test;

var root = ModelRoot.Create();
Console.WriteLine(\$"LISTED {root.Lists.Gear.First.Level} {root.Lists.Spot.Spot_A.Depth} {root.Lists.Spot.Spot_B.Depth} {root.Lists.Spots.Spot_A.Depth} {root.Lists.Gear.First.Spot.Depth}");
''');
      final embeddedRun = await Process.run('dotnet', ['run', '--project', '${folder.path}/check.csproj']);
      expect(embeddedRun.stdout, contains('LISTED 3 4 5 4 5'), reason: '${embeddedRun.stderr}');
    });
  }, timeout: timeout);

  test('The generated Java loader reports problems and goes on', () async {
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
            var errors = new java.util.ArrayList<String>();
            var root = ModelRoot.GceditorJsonParser.Parse(java.nio.file.Files.readString(java.nio.file.Path.of(path)), null, error -> errors.add(error.getMessage()));
            System.out.println("RESULT " + path + " " + root.Tables.getItems().size() + " " + (errors.isEmpty() ? "NONE" : String.join(" ;; ", errors)));
            if (path.endsWith("good.json")) {
                var lists = root.getLists();
                System.out.println("LISTED " + lists.getGear().getFirst().Level + " " + lists.getSpot().getSpot_A().Depth + " " + lists.getSpot().getSpot_B().Depth + " " + lists.getSpots().getSpot_A().Depth + " " + lists.getGear().getFirst().Spot.Depth);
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
      _expectReported(run, files);
    });
  }, timeout: timeout);

  test('The generated GDScript loader reports problems and goes on', () async {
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
		var errors: Array[String] = []
		var root = ModelRoot.parse(FileAccess.get_file_as_string(path), null, func(error): errors.append(error.message))
		if root != null:
			print("RESULT %s %d %s" % [path, root.tables.Items.size(), "NONE" if errors.is_empty() else " ;; ".join(errors)])
			if path.ends_with("good.json"):
				var lists = root.lists
				print("LISTED %d %d %d %d %d" % [lists.gear.First.Level, lists.spot.Spot_A.Depth, lists.spot.Spot_B.Depth, lists.spots.Spot_A.Depth, lists.gear.First.Spot.Depth])
	quit()
''');
      // Registers the classes of the project.
      await Process.run(godot, ['--headless', '--path', folder.path, '--import']);


      final files = await _writeData(folder, model);
      final run = await Process.run(godot, ['--headless', '--path', folder.path, '--script', 'res://check.gd', '--', ...files.map((f) => f.path)]);
      _expectReported(run, files);
    });
  }, timeout: timeout);
}

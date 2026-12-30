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

// "Embed data" must change only where the data comes from. Every language loads the same project both ways and prints
// everything it got: the two printouts have to be equal.
//
// The tools are found as in `loading_errors_test.dart`.

/// Every type of a single value: name, type, referred class and a value that is easy to get wrong.
const _types = <(String, ClassFieldType, String?, Object)>[
  ('Bool', ClassFieldType.bool, null, true),
  ('Int', ClassFieldType.int, null, -7),
  ('Long', ClassFieldType.long, null, 5000000000),
  ('Float', ClassFieldType.float, null, 0.1),
  ('Double', ClassFieldType.double, null, 100.0),
  ('String', ClassFieldType.string, null, 'quote " slash \\ dollar \$x {y} tab\tend'),
  ('Date', ClassFieldType.date, null, '2001.02.03 04:05:06'),
  ('Duration', ClassFieldType.duration, null, '1d 2h'),
  ('Color', ClassFieldType.color, null, 0x80FF4020),
  ('Vector2', ClassFieldType.vector2, null, 'x:1.5 y:-2'),
  ('Vector2Int', ClassFieldType.vector2Int, null, 'x:1 y:-2'),
  ('Vector3', ClassFieldType.vector3, null, 'x:1.5 y:-2 z:3'),
  ('Vector3Int', ClassFieldType.vector3Int, null, 'x:1 y:-2 z:3'),
  ('Vector4', ClassFieldType.vector4, null, 'x:1.5 y:-2 z:3 w:4'),
  ('Vector4Int', ClassFieldType.vector4Int, null, 'x:1 y:-2 z:3 w:4'),
  ('Rectangle', ClassFieldType.rectangle, null, 'x:1 y:2 w:3 h:4'),
  ('RectangleInt', ClassFieldType.rectangleInt, null, 'x:1 y:2 w:3 h:4'),
  ('Enum', ClassFieldType.reference, 'Element', 'Water'),
  ('Row', ClassFieldType.reference, 'Gear', 'Gear_Second'),
  ('ValueRow', ClassFieldType.reference, 'Spot', 'Spot_B'),
  ('BaseRow', ClassFieldType.reference, 'Base', 'Tool_Only'),
  ('NoRow', ClassFieldType.reference, 'Gear', ''),
];

ClassFieldDescriptionDataInfo _info(ClassFieldType type, [String? classId]) => ClassFieldDescriptionDataInfo.fromData(type: type, classId: classId);

ClassMetaFieldDescription _field(String id, ClassFieldType type, [String? classId]) => ClassMetaFieldDescription()
  ..id = id
  ..typeInfo = _info(type, classId);

DbModel _model() {
  final model = DbModel();
  model.classes.add(ClassMetaEntityEnum()
    ..id = 'Element'
    ..values = [EnumValue()..id = 'Fire', EnumValue()..id = 'Water']);
  // Its values come from files: the generated code keeps their paths.
  model.classes.add(ClassMetaEntityEnum()
    ..id = 'Icon'
    ..autoByFile = true
    ..values = [
      EnumValue()
        ..id = 'Sword'
        ..description = 'icons/sword.png'
    ]);
  model.classes.add(ClassMetaEntity()
    ..id = 'Cost'
    ..classType = ClassType.valueType
    ..fields = [_field('Count', ClassFieldType.int), _field('Of', ClassFieldType.reference, 'Gear')]);
  model.classes.add(ClassMetaEntity()
    ..id = 'Spot'
    ..classType = ClassType.valueType
    ..exportList = true
    ..fields = [_field('Depth', ClassFieldType.int)]);
  // A value type that holds another one. It cannot be the same type: a C# struct can not contain itself.
  model.classes.add(ClassMetaEntity()
    ..id = 'Mark'
    ..classType = ClassType.valueType
    ..fields = [_field('At', ClassFieldType.reference, 'Spot')]);
  model.classes.add(ClassMetaEntity()
    ..id = 'Base'
    ..exportList = true
    ..fields = [_field('Price', ClassFieldType.int)]);
  model.classes.add(ClassMetaEntity()
    ..id = 'Tool'
    ..parent = 'Base'
    ..fields = [_field('Uses', ClassFieldType.int)]);

  final fields = <ClassMetaFieldDescription>[];
  final filled = <DataTableCellValue>[];
  final empty = <DataTableCellValue>[];
  void add(ClassMetaFieldDescription field, DataTableCellValue value, DataTableCellValue emptyValue) {
    fields.add(field);
    filled.add(value);
    empty.add(emptyValue);
  }

  for (final type in _types) {
    add(_field('One${type.$1}', type.$2, type.$3), DataTableCellValue.simple(type.$4), DataTableCellValue.simple(type.$4));
    add(
      _field('List${type.$1}', ClassFieldType.list)..valueTypeInfo = _info(type.$2, type.$3),
      DataTableCellValue.list(type.$1 == 'NoRow' ? <dynamic>[] : [type.$4]),
      DataTableCellValue.list(<dynamic>[]),
    );
    add(
      _field('By${type.$1}', ClassFieldType.dictionary)
        ..keyTypeInfo = _info(ClassFieldType.string)
        ..valueTypeInfo = _info(type.$2, type.$3),
      DataTableCellValue.list([if (type.$1 != 'NoRow') DataTableCellDictionaryItem.values(key: 'k', value: type.$4)]),
      DataTableCellValue.list(<DataTableCellDictionaryItem>[]),
    );
  }
  for (final (name, keyType, keyClass, key) in const [
    ('Int', ClassFieldType.int, null, 3),
    ('Enum', ClassFieldType.reference, 'Element', 'Water'),
    ('Row', ClassFieldType.reference, 'Gear', 'Gear_Second'),
  ]) {
    add(
      _field('KeyedBy$name', ClassFieldType.dictionary)
        ..keyTypeInfo = _info(keyType, keyClass)
        ..valueTypeInfo = _info(ClassFieldType.int),
      DataTableCellValue.list([DataTableCellDictionaryItem.values(key: key, value: 9)]),
      DataTableCellValue.list(<DataTableCellDictionaryItem>[]),
    );
  }
  add(
    _field('Icon', ClassFieldType.reference, 'Icon'),
    DataTableCellValue.simple('Sword'),
    DataTableCellValue.simple('Sword'),
  );
  add(
    _field('Costs', ClassFieldType.listInline)..valueTypeInfo = _info(ClassFieldType.reference, 'Cost'),
    DataTableCellValue.list([
      DataTableCellListInlineItem.values(values: [7, 'Gear_Second']),
    ]),
    DataTableCellValue.list(<DataTableCellListInlineItem>[]),
  );

  model.classes.add(ClassMetaEntity()
    ..id = 'Gear'
    ..exportList = true
    ..fields = fields);

  TableMetaEntity table(String id, String classId, Map<String, List<DataTableCellValue>> rows) => TableMetaEntity()
    ..id = id
    ..classId = classId
    ..exportList = true
    ..rows = [
      for (final row in rows.entries)
        DataTableRow()
          ..id = row.key
          ..values = row.value,
    ];
  List<DataTableCellValue> numbers(List<int> values) => [for (final v in values) DataTableCellValue.simple(v)];

  // The table that refers to others comes first, to show that the order of tables does not matter.
  model.tables.addAll([
    table('Gears', 'Gear', {'Gear_First': filled, 'Gear_Second': empty}),
    // A value type row that refers to one of a table that is filled after its own.
    table('Marks', 'Mark', {'Mark_A': [DataTableCellValue.simple('Spot_B')]}),
    table('Spots', 'Spot', {'Spot_A': numbers([4])}),
    table('MoreSpots', 'Spot', {'Spot_B': numbers([5])}),
    table('Tools', 'Tool', {'Tool_Only': numbers([10, 2])}),
  ]);
  model.cache.invalidate();
  return model;
}

final _additionalInfo = GeneratorAdditionalInformation(date: '2000-01-01', user: 'Test');

Future<void> _writeJson(Directory folder) async {
  final json = GeneratorJson()
    ..fileName = 'data'
    ..fileExtension = 'json';
  final result = await GeneratorJsonRunner().execute(folder.path, _model(), json, _additionalInfo);
  expect(result.success, isTrue, reason: result.error);
}

/// The printout of a program starts with `JSON` for the loaded data and with `EMBEDDED` for the built in one.
void _expectSame(Object? loaded, Object? embedded) {
  final a = '$loaded'.trim().split('\n');
  final b = '$embedded'.trim().split('\n');
  expect('$loaded'.length, greaterThan(2000), reason: 'Too little was printed:\n$loaded');
  File('${Directory.systemTemp.path}/gceditor_loaded.txt').writeAsStringSync(a.join('\n'));
  File('${Directory.systemTemp.path}/gceditor_embedded.txt').writeAsStringSync(b.join('\n'));
  expect(b, a);
}

Future<ProcessResult> _run(String executable, List<String> arguments, {Map<String, String>? environment}) async {
  final result = await Process.run(executable, arguments, environment: environment);
  expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  return result;
}

Future<bool> _available(String executable, String versionArgument) async {
  try {
    return (await Process.run(executable, [versionArgument])).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<void> _inTemporaryFolder(Future<void> Function(Directory folder) body) async {
  final folder = Directory.systemTemp.createTempSync('gceditor_embedded_data_test');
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

// Each dumper prints one line per property of everything that can be reached from the root: tables, lists and the
// paths of enum values. A row that another row refers to is printed by its id and the value of its own fields.

const _rustDumper = r'''
macro_rules! dump {
    ($root:expr) => {{
        let t = &$root.tables;
        for row in &t.gears {
            println!("{:#?}", row);
            // References are followed without being given the root.
            println!("{:#?}", row.one_row.and_then(|id| id.get()).map(|r| &r.id));
            println!("{:#?}", row.one_base_row.and_then(|id| id.get()).map(|r| r.id().to_string()));
        }
        for row in &t.marks { println!("{:#?}", row); }
        for row in &t.spots { println!("{:#?}", row); }
        for row in &t.more_spots { println!("{:#?}", row); }
        for row in &t.tools { println!("{:#?}", row); }
        let l = &$root.lists;
        println!("{:#?}", l.gear.gear_first());
        println!("{:#?}", l.spot.spot_a());
        println!("{:#?}", l.spot.spot_b());
        println!("{:#?}", l.base.tool_only());
        println!("{:#?}", l.spots.spot_a());
        println!("{:#?}", l.tools.tool_only());
        let mut paths: Vec<_> = $root.path_by_enum.iter().collect();
        paths.sort_by_key(|e| e.0);
        println!("{:#?}", paths);
    }};
}
''';

const _csharpDumper = r'''
using System;
using System.Collections;
using System.Linq;
using System.Reflection;
using Test;

public static class Dumper
{
    static string Text(object value, int depth)
    {
        if (value == null) return "null";
        if (value is string s) return "'" + s + "'";
        if (value is DateTime date) return date.ToUniversalTime().ToString("o");
        if (value is IDictionary map)
            return "{" + string.Join(", ", map.Keys.Cast<object>().Select(k => Text(k, depth) + ": " + Text(map[k], depth)).OrderBy(x => x)) + "}";
        if (value is IEnumerable list)
            return "[" + string.Join(", ", list.Cast<object>().Select(v => Text(v, depth))) + "]";
        if (value is IIdentifiable row)
        {
            if (depth > 1) return row.Id;
            return value.GetType().Name + "(" + string.Join(", ", value.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance)
                .Where(p => p.GetIndexParameters().Length == 0).OrderBy(p => p.Name).Select(p => p.Name + "=" + Text(p.GetValue(value), depth + 1))) + ")";
        }
        return Convert.ToString(value, System.Globalization.CultureInfo.InvariantCulture);
    }

    public static void Dump(object owner, string name)
    {
        foreach (var property in owner.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance).Where(p => p.GetIndexParameters().Length == 0).OrderBy(p => p.Name))
        {
            var value = property.GetValue(owner);
            if (value is IList rows)
                foreach (var row in rows)
                    Console.WriteLine(name + property.Name + " " + Text(row, 0));
            else if (value is IIdentifiable || value == null)
                Console.WriteLine(name + property.Name + " " + Text(value, 0));
            else
                Dump(value, name + property.Name + ".");
        }
    }
}
''';

const _javaDumper = r'''
import java.lang.reflect.*;
import java.util.*;

public class Dumper {
    static List<Field> fields(Class<?> type) {
        var result = new ArrayList<Field>();
        for (var c = type; c != null && c != Object.class; c = c.getSuperclass())
            for (var f : c.getDeclaredFields())
                if (!Modifier.isStatic(f.getModifiers())) { f.setAccessible(true); result.add(f); }
        result.sort(Comparator.comparing(Field::getName));
        return result;
    }

    static String text(Object value, int depth) throws Exception {
        if (value == null) return "null";
        if (value instanceof String) return "'" + value + "'";
        if (value instanceof Map<?, ?> map) {
            var items = new ArrayList<String>();
            for (var e : map.entrySet()) items.add(text(e.getKey(), depth) + ": " + text(e.getValue(), depth));
            Collections.sort(items);
            return "{" + String.join(", ", items) + "}";
        }
        if (value instanceof Iterable<?> list) {
            var items = new ArrayList<String>();
            for (var v : list) items.add(text(v, depth));
            if (value instanceof Set) Collections.sort(items);
            return "[" + String.join(", ", items) + "]";
        }
        if (value.getClass().isEnum() || value.getClass().getName().startsWith("java.")) return value.toString();
        if (value instanceof ModelRoot.IIdentifiable row && depth > 1) return row.getId();
        var items = new ArrayList<String>();
        for (var f : fields(value.getClass())) items.add(f.getName() + "=" + text(f.get(value), depth + 1));
        return value.getClass().getSimpleName() + "(" + String.join(", ", items) + ")";
    }

    static void dump(Object owner, String name) throws Exception {
        for (var f : fields(owner.getClass())) {
            var value = f.get(owner);
            if (value instanceof List<?> rows)
                for (var row : rows) System.out.println(name + f.getName() + " " + text(row, 0));
            else if (value instanceof ModelRoot.IIdentifiable || value == null || value.getClass().getName().startsWith("java."))
                System.out.println(name + f.getName() + " " + text(value, 0));
            else
                dump(value, name + f.getName() + ".");
        }
    }
}
''';

const _gdscriptDumper = r'''
extends SceneTree

func _text(value, depth: int) -> String:
	if value is Object:
		if depth > 1:
			return value.id
		var items: Array = []
		for p in value.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				items.append("%s=%s" % [p.name, _text(value.get(p.name), depth + 1)])
		items.sort()
		return "(%s)" % ", ".join(items)
	if value is Dictionary:
		var items: Array = []
		for k in value:
			items.append("%s: %s" % [_text(k, depth), _text(value[k], depth)])
		items.sort()
		return "{%s}" % ", ".join(items)
	if value is Array:
		return "[%s]" % ", ".join(value.map(func(v): return _text(v, depth)))
	return "%s:%s" % [type_string(typeof(value)), var_to_str(value)]

func _dump(owner: Object, name: String) -> void:
	for p in owner.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var value = owner.get(p.name)
		if value is Array:
			for row in value:
				print("%s%s %s" % [name, p.name, _text(row, 0)])
		else:
			print("%s%s %s" % [name, p.name, _text(value, 0)])
''';

void main() {
  const timeout = Timeout(Duration(minutes: 10));

  test('Embedded Rust data is the same as loaded from JSON', () async {
    if (!await _available('cargo', '--version')) {
      markTestSkipped('cargo is not installed');
      return;
    }
    await _inTemporaryFolder((folder) async {
      final sources = Directory('${folder.path}/src')..createSync();
      File('${folder.path}/Cargo.toml').writeAsStringSync('''
[package]
name = "embedded_data_check"
version = "0.0.0"
edition = "2024"

[dependencies]
bevy_math = { version = "0.20.1", features = ["serialize"] }
serde = { version = "1", features = ["derive"] }
serde_json = "1"
''');
      await _writeJson(folder);
      for (final (name, embed) in [('loaded', false), ('embedded', true)]) {
        final settings = GeneratorRust()
          ..prefix = 'Model'
          ..postfix = ''
          ..fileName = name
          ..fileExtension = 'rs'
          ..embedData = embed;
        final result = await GeneratorRustRunner().execute(sources.path, _model(), settings, _additionalInfo);
        expect(result.success, isTrue, reason: result.error);
      }
      File('${sources.path}/main.rs').writeAsStringSync('''
mod embedded;
mod loaded;
$_rustDumper
fn main() {
    if std::env::args().nth(1).as_deref() == Some("embedded") {
        let root = embedded::ModelRoot::create();
        dump!(root);
    } else {
        let root = loaded::ModelRoot::parse(include_str!("../data.json")).unwrap();
        dump!(root);
    }
}
''');
      final environment = {'CARGO_TARGET_DIR': '${Directory.current.path}/build/rust_compile_check'};
      Future<String> print(String mode) async =>
          '${(await _run('cargo', ['run', '--quiet', '--manifest-path', '${folder.path}/Cargo.toml', '--', mode], environment: environment)).stdout}';

      _expectSame(await print('loaded'), await print('embedded'));
    });
  }, timeout: timeout);

  test('Embedded C# data is the same as loaded from JSON', () async {
    if (!await _available('dotnet', '--version')) {
      markTestSkipped('The .NET SDK is not installed');
      return;
    }
    await _inTemporaryFolder((folder) async {
      final major = '${(await _run('dotnet', ['--version'])).stdout}'.split('.').first;
      await _writeJson(folder);
      Future<String> print(bool embed) async {
        final project = Directory('${folder.path}/$embed')..createSync();
        final settings = DbModelFactory.generator(GeneratorType.csharp) as GeneratorCsharp
          ..namespace = 'Test'
          ..prefix = 'Model'
          ..postfix = ''
          ..fileName = 'ModelRoot'
          ..fileExtension = 'cs'
          ..embedData = embed;
        final result = await GeneratorCsharpRunner().execute(project.path, _model(), settings, _additionalInfo);
        expect(result.success, isTrue, reason: result.error);

        File('${project.path}/check.csproj').writeAsStringSync('''
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net$major.0</TargetFramework>
  </PropertyGroup>
</Project>
''');
        File('${project.path}/Dumper.cs').writeAsStringSync(_csharpDumper);
        final load = embed ? 'ModelRoot.Create()' : 'ModelRoot.Parse(System.IO.File.ReadAllText("${folder.path}/data.json"))';
        File('${project.path}/Program.cs').writeAsStringSync('Dumper.Dump(Test.$load, "");\n');
        return '${(await _run('dotnet', ['run', '--project', '${project.path}/check.csproj'])).stdout}';
      }

      _expectSame(await print(false), await print(true));
    });
  }, timeout: timeout);

  test('Embedded Java data is the same as loaded from JSON', () async {
    final jackson = _findJackson();
    if (!await _available('javac', '-version') || jackson == null) {
      markTestSkipped('A JDK and the Jackson jars are needed');
      return;
    }
    await _inTemporaryFolder((folder) async {
      await _writeJson(folder);
      Future<String> print(bool embed) async {
        final project = Directory('${folder.path}/$embed')..createSync();
        final settings = DbModelFactory.generator(GeneratorType.java) as GeneratorJava
          ..namespace = ''
          ..prefix = 'Model'
          ..postfix = ''
          ..fileName = 'ModelRoot'
          ..fileExtension = 'java'
          ..embedData = embed;
        final result = await GeneratorJavaRunner().execute(project.path, _model(), settings, _additionalInfo);
        expect(result.success, isTrue, reason: result.error);

        final load = embed
            ? 'ModelRoot.Create()'
            : 'ModelRoot.GceditorJsonParser.Parse(java.nio.file.Files.readString(java.nio.file.Path.of("${folder.path}/data.json")), null, e -> System.out.println(e.getMessage()))';
        File('${project.path}/Dumper.java').writeAsStringSync(_javaDumper);
        File('${project.path}/Program.java').writeAsStringSync('''
public class Program {
    public static void main(String[] args) throws Exception {
        Dumper.dump($load, "");
    }
}
''');
        await _run('javac', ['-d', project.path, '-cp', jackson, for (final f in ['ModelRoot', 'Dumper', 'Program']) '${project.path}/$f.java']);
        return '${(await _run('java', ['-cp', '${project.path}${Platform.isWindows ? ';' : ':'}$jackson', 'Program'])).stdout}';
      }

      _expectSame(await print(false), await print(true));
    });
  }, timeout: timeout);

  test('Embedded GDScript data is the same as loaded from JSON', () async {
    String? godot;
    for (final candidate in [Platform.environment['GODOT'], 'godot4', 'godot']) {
      if (candidate != null && await _available(candidate, '--version')) {
        godot = candidate;
        break;
      }
    }
    if (godot == null) {
      markTestSkipped('Godot 4 is not found, set GODOT to its executable');
      return;
    }
    await _inTemporaryFolder((folder) async {
      await _writeJson(folder);
      Future<String> print(bool embed) async {
        final project = Directory('${folder.path}/$embed')..createSync();
        final settings = GeneratorGdscript()
          ..prefix = 'Model'
          ..postfix = ''
          ..fileName = 'model_root'
          ..fileExtension = 'gd'
          ..embedData = embed;
        final result = await GeneratorGdscriptRunner().execute(project.path, _model(), settings, _additionalInfo);
        expect(result.success, isTrue, reason: result.error);

        final load = embed ? 'ModelRoot.create()' : 'ModelRoot.parse(FileAccess.get_file_as_string("${folder.path}/data.json"))';
        File('${project.path}/project.godot').writeAsStringSync('config_version=5\n');
        File('${project.path}/check.gd').writeAsStringSync('''
$_gdscriptDumper
func _init() -> void:
	_dump($load, "")
	quit()
''');
        await Process.run(godot!, ['--headless', '--path', project.path, '--import']);
        final run = await _run(godot!, ['--headless', '--path', project.path, '--script', 'res://check.gd']);
        expect('${run.stderr}', isNot(contains('SCRIPT ERROR')));
        return '${run.stdout}'.split('\n').where((l) => !l.startsWith('Godot Engine')).join('\n');
      }

      _expectSame(await print(false), await print(true));
    });
  }, timeout: timeout);
}

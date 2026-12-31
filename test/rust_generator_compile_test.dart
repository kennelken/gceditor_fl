import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_dictionary_item.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/data_table_row.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/enum_value.dart';
import 'package:gceditor/model/db/generator_gdscript.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db_model_problems.dart';
import 'package:gceditor/model/state/db_model_factory.dart';
import 'package:gceditor/server/generators/generator_gdscript_runner.dart';
import 'package:gceditor/server/generators/generator_rust_runner.dart';
import 'package:gceditor/server/generators/generators_job.dart';

// Everything here is built in code and written to a temporary folder: the tests depend on nothing outside the repository.

ClassMetaFieldDescription _field(String id, ClassFieldType type, {String? classId}) => ClassMetaFieldDescription()
  ..id = id
  ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: type, classId: classId);

ClassMetaFieldDescription _list(String id, ClassFieldType elementType, {String? classId}) => _field(id, ClassFieldType.list)
  ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: elementType, classId: classId);

ClassMetaEntity _class(String id, List<ClassMetaFieldDescription> fields, {ClassType type = ClassType.referenceType}) => ClassMetaEntity()
  ..id = id
  ..classType = type
  ..fields = fields;

TableMetaEntity _table(String id, String classId, List<String> rowIds) => TableMetaEntity()
  ..id = id
  ..classId = classId
  ..rows = [for (final rowId in rowIds) DataTableRow()..id = rowId];

/// A model that uses every field type and the class relations that change the shape of the generated code.
DbModel _sampleModel() {
  final model = DbModel();

  model.classes.add(ClassMetaEntityEnum()
    ..id = 'Element'
    ..values = [EnumValue()..id = 'Fire', EnumValue()..id = 'type']);

  model.classes.add(_class('Named', [_field('DisplayName', ClassFieldType.string)], type: ClassType.interface));
  model.classes.add(_class('Cost', [_field('Item', ClassFieldType.reference, classId: 'InventoryItem'), _field('Count', ClassFieldType.int)], type: ClassType.valueType));

  // A base class without a table of its own, shared by two classes that have tables.
  model.classes.add(_class('InventoryItem', [_field('Price', ClassFieldType.float)])..interfaces = ['Named']);
  model.classes.add(_class('Weapon', [_field('Damage', ClassFieldType.double)])..parent = 'InventoryItem');
  model.classes.add(_class('Armor', [_field('Rating', ClassFieldType.long)])..parent = 'InventoryItem');

  model.classes.add(_class('AllTypes', [
    _field('match', ClassFieldType.bool),
    _field('Text', ClassFieldType.text),
    _field('Date', ClassFieldType.date),
    _field('Duration', ClassFieldType.duration),
    _field('Color', ClassFieldType.color),
    _field('Vector2', ClassFieldType.vector2),
    _field('Vector2Int', ClassFieldType.vector2Int),
    _field('Vector3', ClassFieldType.vector3),
    _field('Vector3Int', ClassFieldType.vector3Int),
    _field('Vector4', ClassFieldType.vector4),
    _field('Vector4Int', ClassFieldType.vector4Int),
    _field('Rectangle', ClassFieldType.rectangle),
    _field('RectangleInt', ClassFieldType.rectangleInt),
    _field('Element', ClassFieldType.reference, classId: 'Element'),
    _field('Weapon', ClassFieldType.reference, classId: 'Weapon'),
    _field('AnyItem', ClassFieldType.reference, classId: 'InventoryItem'),
    _list('Points', ClassFieldType.vector2),
    _list('Weapons', ClassFieldType.reference, classId: 'Weapon'),
    _field('Tags', ClassFieldType.set)..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
    _field('CountByElement', ClassFieldType.dictionary)
      ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Element')
      ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
    _field('ArmorByLevel', ClassFieldType.dictionary)
      ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int)
      ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Armor'),
    _list('Costs', ClassFieldType.reference, classId: 'Cost')..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.listInline),
  ]));

  model.tables.addAll([
    _table('Weapons', 'Weapon', ['Weapon_Sword', 'Weapon_Bow']),
    _table('Armors', 'Armor', ['Armor_Vest']),
    _table('AllTypesTable', 'AllTypes', ['AllTypes_First']),
    // A value type that has rows of its own besides being stored inline.
    _table('Costs', 'Cost', ['Cost_First'])..exportList = true,
  ]);

  model.cache.invalidate();
  return model;
}

/// Every type the editor offers for the key or the value of a dictionary, with a cell value of that type.
const _dictionaryTypes = <(String, ClassFieldType, String?, Object)>[
  ('Bool', ClassFieldType.bool, null, true),
  ('Int', ClassFieldType.int, null, 1),
  ('Long', ClassFieldType.long, null, 2),
  ('Float', ClassFieldType.float, null, 1.5),
  ('Double', ClassFieldType.double, null, 2.5),
  ('String', ClassFieldType.string, null, 'text'),
  ('Date', ClassFieldType.date, null, '2000.01.01 00:00:00'),
  ('Duration', ClassFieldType.duration, null, '1d'),
  ('Color', ClassFieldType.color, null, 0xFFFF0000),
  ('Vector2', ClassFieldType.vector2, null, '1;2'),
  ('Vector2Int', ClassFieldType.vector2Int, null, '1;2'),
  ('Vector3', ClassFieldType.vector3, null, '1;2;3'),
  ('Vector3Int', ClassFieldType.vector3Int, null, '1;2;3'),
  ('Vector4', ClassFieldType.vector4, null, '1;2;3;4'),
  ('Vector4Int', ClassFieldType.vector4Int, null, '1;2;3;4'),
  ('Rectangle', ClassFieldType.rectangle, null, '1;2;3;4'),
  ('RectangleInt', ClassFieldType.rectangleInt, null, '1;2;3;4'),
  ('Enum', ClassFieldType.reference, 'Element', 'Fire'),
  ('Row', ClassFieldType.reference, 'Weapon', 'Weapon_Sword'),
];

/// Reported as unsupported keys, see the test of that.
const _unhashableInRust = ['Float', 'Double', 'Color', 'Vector2', 'Vector3', 'Vector4', 'Rectangle'];

/// Adds a class with one dictionary for every type of [_dictionaryTypes] used as a key or as a value.
/// References to rows are resolved by other code than plain values, so each type is paired with both.
DbModel _dictionaryModel(Iterable<(String, ClassFieldType, String?, Object)> keyTypes) {
  final model = _sampleModel();
  final fields = <ClassMetaFieldDescription>[];
  final cells = <DataTableCellValue>[];

  void add(String id, (String, ClassFieldType, String?, Object) key, (String, ClassFieldType, String?, Object) value) {
    // "String to row" and the like come from both loops.
    if (fields.any((f) => f.id == id)) return;
    fields.add(_field(id, ClassFieldType.dictionary)
      ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: key.$2, classId: key.$3)
      ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: value.$2, classId: value.$3));
    cells.add(DataTableCellValue.list([DataTableCellDictionaryItem.values(key: key.$4, value: value.$4)]));
  }

  final plain = _dictionaryTypes.firstWhere((t) => t.$1 == 'String');
  final row = _dictionaryTypes.firstWhere((t) => t.$1 == 'Row');
  for (final type in keyTypes) {
    add('${type.$1}KeyToString', type, plain);
    add('${type.$1}KeyToRow', type, row);
  }
  for (final type in _dictionaryTypes) {
    add('StringKeyTo${type.$1}', plain, type);
    add('RowKeyTo${type.$1}', row, type);
  }

  model.classes.add(_class('Dictionaries', fields));
  model.tables.add(_table('DictionariesTable', 'Dictionaries', ['Dictionaries_First']));
  (model.tables.last as TableMetaEntity).rows.first.values = cells;
  model.cache.invalidate();
  return model;
}

final _additionalInfo = GeneratorAdditionalInformation(date: '2000-01-01', user: 'Test');

GeneratorRust _rustSettings(String fileName) => GeneratorRust()
  ..prefix = 'Model'
  ..postfix = ''
  ..fileName = fileName
  ..fileExtension = 'rs';

List<GeneratorRust> _everySetting() => [
      _rustSettings('bevy_math_serde')
        ..useBevyMath = true
        ..useSerde = true,
      _rustSettings('glam_fory')
        ..useBevyMath = false
        ..useGlam = true
        ..useSerde = false
        ..useFory = true,
      _rustSettings('embedded_data')
        ..useBevyMath = true
        ..useSerde = false
        ..embedData = true,
      _rustSettings('own_geometry_types')
        ..useBevyMath = false
        ..useGlam = false
        ..useSerde = false,
      _rustSettings('without_global_root')..useGlobalRoot = false,
      _rustSettings('embedded_without_global_root')
        ..useGlobalRoot = false
        ..embedData = true,
    ];

/// Generates one module for every setting of [variants] into a new crate and runs `cargo check` on it.
///
/// The test is skipped, not failed, on a machine that cannot build Rust: without `cargo`, with a broken or too old
/// toolchain, or without the dependencies and no network to get them. To tell these from a fault in the generated code,
/// the crate is first checked while still empty.
Future<void> _expectGeneratedRustCompiles(DbModel model, List<GeneratorRust> variants) async {
  final crate = Directory.systemTemp.createTempSync('gceditor_rust_compile_test');
  try {
    final sources = Directory('${crate.path}/src')..createSync();
    final rootModule = File('${sources.path}/lib.rs')..writeAsStringSync('');
    File('${crate.path}/Cargo.toml').writeAsStringSync('''
[package]
name = "generated_code_check"
version = "0.0.0"
edition = "2024"

[dependencies]
bevy_math = { version = "0.20.1", features = ["serialize"] }
glam = "0.33"
fory = "1.7.8"
serde = { version = "1", features = ["derive"] }
serde_json = "1"
''');

    final emptyCheck = await _cargoCheck(crate);
    if (emptyCheck == null || emptyCheck.exitCode != 0) {
      markTestSkipped('Rust cannot be built on this machine: ${emptyCheck?.stderr ?? 'cargo is not installed'}');
      return;
    }

    for (final settings in variants) {
      final result = await GeneratorRustRunner().execute(sources.path, model, settings, _additionalInfo);
      expect(result.success, isTrue, reason: result.error);
    }
    rootModule.writeAsStringSync(variants.map((v) => 'pub mod ${v.fileName};\n').join());

    final check = (await _cargoCheck(crate))!;
    expect(check.exitCode, 0, reason: '${check.stdout}\n${check.stderr}');
  } finally {
    crate.deleteSync(recursive: true);
  }
}

/// Returns null if there is no `cargo` to run.
Future<ProcessResult?> _cargoCheck(Directory crate) async {
  // Kept between runs, so that the dependencies are built once. The folder is ignored by git.
  final targetFolder = '${Directory.current.path}/build/rust_compile_check';
  try {
    return await Process.run(
      'cargo',
      ['check', '--manifest-path', '${crate.path}/Cargo.toml'],
      environment: {'CARGO_TARGET_DIR': targetFolder},
    );
  } on ProcessException {
    return null;
  }
}

void main() {
  const compileTimeout = Timeout(Duration(minutes: 10));

  test('Generated Rust compiles with every math and serialization setting', () async {
    await _expectGeneratedRustCompiles(_sampleModel(), _everySetting());
  }, timeout: compileTimeout);

  test('Generated Rust compiles with "export list" on a base class', () async {
    final model = _sampleModel();
    (model.classes.firstWhere((c) => c.id == 'InventoryItem') as ClassMetaEntity).exportList = true;
    (model.tables.first as TableMetaEntity).exportList = true;
    model.cache.invalidate();

    await _expectGeneratedRustCompiles(model, [_rustSettings('export_list')..useBevyMath = true]);
  }, timeout: compileTimeout);

  test('Generated Rust compiles with every dictionary key and value type', () async {
    await _expectGeneratedRustCompiles(_dictionaryModel(_dictionaryTypes.where((t) => !_unhashableInRust.contains(t.$1))), _everySetting());
  }, timeout: compileTimeout);

  test('Dictionary keys that Rust cannot hash are reported and not generated', () async {
    final model = _dictionaryModel(_dictionaryTypes);
    model.settings.generators = [_rustSettings('unsupported_keys')];

    final problems = computeProblems(jsonEncode(model.toJson()))
        .where((p) => p.type == ProblemType.unsupportedDictionaryKeyType)
        .toList();
    expect(problems.every((p) => p.severity == ProblemSeverity.error && p.classId == 'Dictionaries'), isTrue);
    expect(problems.map((p) => p.fieldId).toSet(), {
      for (final type in _unhashableInRust) ...['${type}KeyToString', '${type}KeyToRow'],
    });

    final outputFolder = Directory.systemTemp.createTempSync('gceditor_rust_unsupported_keys_test');
    try {
      final result = await GeneratorRustRunner().execute(outputFolder.path, model, _rustSettings('unsupported_keys'), _additionalInfo);
      expect(result.success, isFalse);
      expect(result.error, contains('Dictionaries.FloatKeyToString (float)'));
      expect(outputFolder.listSync(), isEmpty);
    } finally {
      outputFolder.deleteSync(recursive: true);
    }
  });

  test('Generated code is not rewritten when only the date or the user changes', () async {
    final outputFolder = Directory.systemTemp.createTempSync('gceditor_header_change_test');
    try {
      final model = _sampleModel();
      Future<String> generate(String date, String user) async {
        final info = GeneratorAdditionalInformation(date: date, user: user);
        final result = await GeneratorRustRunner().execute(outputFolder.path, model, _rustSettings('model_root'), info);
        expect(result.success, isTrue, reason: result.error);
        return File('${outputFolder.path}/model_root.rs').readAsStringSync();
      }

      final first = await generate('2000-01-01', 'First');
      expect(await generate('2001-02-03', 'Second'), first);

      model.classes.firstWhere((c) => c.id == 'Element').description = 'Changed';
      expect(await generate('2001-02-03', 'Second'), contains('Changed'));
    } finally {
      outputFolder.deleteSync(recursive: true);
    }
  });

  test('Embedded data is not rewritten when only the date or the user changes', () async {
    final outputFolder = Directory.systemTemp.createTempSync('gceditor_embedded_stamp_test');
    try {
      final model = _sampleModel();
      final settings = _rustSettings('model_root')..embedData = true;
      Future<String> generate(String date, String user) async {
        final info = GeneratorAdditionalInformation(date: date, user: user);
        final result = await GeneratorRustRunner().execute(outputFolder.path, model, settings, info);
        expect(result.success, isTrue, reason: result.error);
        return File('${outputFolder.path}/model_root.rs').readAsStringSync();
      }

      final first = await generate('2000-01-01', 'First');
      expect(await generate('2001-02-03', 'Second'), first);
    } finally {
      outputFolder.deleteSync(recursive: true);
    }
  });

  test('Fields and enum values keep their descriptions', () async {
    final outputFolder = Directory.systemTemp.createTempSync('gceditor_descriptions_test');
    try {
      final model = _sampleModel();
      final element = model.classes.firstWhere((c) => c.id == 'Element') as ClassMetaEntityEnum;
      element.values.first.description = 'Burns "everything"';
      (model.classes.firstWhere((c) => c.id == 'Weapon') as ClassMetaEntity).fields.first.description = 'Harm of one hit';
      final result = await GeneratorRustRunner()
          .execute(outputFolder.path, model, _rustSettings('model_root'), GeneratorAdditionalInformation(date: '2000-01-01', user: 'Test'));
      expect(result.success, isTrue, reason: result.error);
      final code = File('${outputFolder.path}/model_root.rs').readAsStringSync();
      expect(code, contains('/// Harm of one hit'));
      expect(code, contains('/// Burns "everything"'));
      expect(code, contains(r'Self::Fire => "Burns \"everything\""'));
    } finally {
      outputFolder.deleteSync(recursive: true);
    }
  });

  test('A value type that holds itself is reported for C#', () {
    final model = DbModel();
    model.classes.addAll([
      _class('Chain', [_field('Next', ClassFieldType.reference, classId: 'Link'), _field('Count', ClassFieldType.int)], type: ClassType.valueType),
      _class('Link', [_field('Back', ClassFieldType.reference, classId: 'Chain')], type: ClassType.valueType),
      // Holding one of the above, or a collection of its own type, is fine.
      _class('Holder', [_field('First', ClassFieldType.reference, classId: 'Chain'), _list('Others', ClassFieldType.reference, classId: 'Holder')],
          type: ClassType.valueType),
      _class('Node', [_field('Parent', ClassFieldType.reference, classId: 'Node')]),
    ]);
    model.cache.invalidate();

    Iterable<String> reported(GeneratorType generator) {
      model.settings.generators = [DbModelFactory.generator(generator)];
      return computeProblems(jsonEncode(model.toJson()))
          .where((p) => p.type == ProblemType.unsupportedRecursiveValueType)
          .map((p) => '${p.severity.name} ${p.classId}.${p.fieldId}');
    }

    expect(reported(GeneratorType.csharp), ['error Chain.Next', 'error Link.Back']);
    expect(reported(GeneratorType.java), isEmpty);
  });

  test('GDScript generator accepts the same model', () async {
    final outputFolder = Directory.systemTemp.createTempSync('gceditor_gdscript_model_test');
    try {
      final settings = GeneratorGdscript()
        ..fileName = 'model_root'
        ..fileExtension = 'gd';
      final result = await GeneratorGdscriptRunner().execute(outputFolder.path, _sampleModel(), settings, _additionalInfo);
      expect(result.success, isTrue, reason: result.error);
    } finally {
      outputFolder.deleteSync(recursive: true);
    }
  });
}

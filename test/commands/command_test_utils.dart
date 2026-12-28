import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/class_meta_group.dart';
import 'package:gceditor/model/db/data_table_cell_dictionary_item.dart';
import 'package:gceditor/model/db/data_table_cell_list_inline_item.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/data_table_row.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/enum_value.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db/table_meta_group.dart';
import 'package:gceditor/model/db_cmd/base_db_cmd.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';

ClassFieldDescriptionDataInfo typeOf(ClassFieldType type, [String? classId]) => ClassFieldDescriptionDataInfo.fromData(type: type, classId: classId);

ClassMetaFieldDescription field(
  String id,
  ClassFieldType type, {
  String? classId,
  ClassFieldDescriptionDataInfo? key,
  ClassFieldDescriptionDataInfo? value,
  String defaultValue = '',
}) =>
    ClassMetaFieldDescription()
      ..id = id
      ..typeInfo = typeOf(type, classId)
      ..keyTypeInfo = key
      ..valueTypeInfo = value
      ..defaultValue = defaultValue;

DataTableCellValue simple(dynamic value) => DataTableCellValue.simple(value);
DataTableCellValue listOf(List<dynamic> values) => DataTableCellValue.list(values);
DataTableCellValue dictionaryOf(Map<dynamic, dynamic> values) =>
    DataTableCellValue.dictionary(values.entries.map((e) => DataTableCellDictionaryItem.values(key: e.key, value: e.value)).toList());
DataTableCellValue inlineOf(List<List<dynamic>> values) =>
    DataTableCellValue.listInline(values.map((e) => DataTableCellListInlineItem.values(values: e)).toList());

DataTableRow rowOf(String id, List<DataTableCellValue> values) => DataTableRow()
  ..id = id
  ..values = values;

/// Classes:
/// * Kind (enum): Aa, Bb, Cc
/// * Loot (valueType, used as listInline): amount, kind
/// * INamed (interface): title; IRare (interface): rarity
/// * Base (implements INamed): level
/// * Item (extends Base): next, kind, loot, prices, tags
/// * Weapon (extends Item): damage
/// * Other: level (string), note
/// Tables: Items, Weapons, Others, and Empty that does not have a class yet.
DbModel buildModel() {
  final model = DbModel();
  model.classes = [
    ClassMetaGroup()
      ..id = 'Enums'
      ..entries = [
        ClassMetaEntityEnum()
          ..id = 'Kind'
          ..values = [
            for (final id in ['Aa', 'Bb', 'Cc'])
              EnumValue()
                ..id = id
                ..description = '$id description'
          ],
      ],
    ClassMetaGroup()
      ..id = 'Classes'
      ..entries = [
        ClassMetaEntity()
          ..id = 'Loot'
          ..classType = ClassType.valueType
          ..fields = [field('amount', ClassFieldType.int, defaultValue: '1'), field('kind', ClassFieldType.reference, classId: 'Kind', defaultValue: 'Aa')],
        ClassMetaEntity()
          ..id = 'INamed'
          ..classType = ClassType.interface
          ..fields = [field('title', ClassFieldType.string, defaultValue: 'none')],
        ClassMetaEntity()
          ..id = 'IRare'
          ..classType = ClassType.interface
          ..fields = [field('rarity', ClassFieldType.int, defaultValue: '3')],
        ClassMetaEntity()
          ..id = 'Base'
          ..interfaces = ['INamed']
          ..fields = [field('level', ClassFieldType.int, defaultValue: '1')],
        ClassMetaEntity()
          ..id = 'Item'
          ..parent = 'Base'
          ..fields = [
            field('next', ClassFieldType.reference, classId: 'Item'),
            field('kind', ClassFieldType.reference, classId: 'Kind', defaultValue: 'Aa'),
            field('loot', ClassFieldType.listInline, value: typeOf(ClassFieldType.reference, 'Loot'), defaultValue: '[{"vs":["5","Bb"]}]'),
            field('prices', ClassFieldType.dictionary, key: typeOf(ClassFieldType.reference, 'Kind'), value: typeOf(ClassFieldType.float)),
            field('tags', ClassFieldType.list, value: typeOf(ClassFieldType.string)),
          ],
        ClassMetaEntity()
          ..id = 'Weapon'
          ..parent = 'Item'
          ..fields = [field('damage', ClassFieldType.float, defaultValue: '1.5')],
      ],
    ClassMetaEntity()
      ..id = 'Other'
      ..fields = [field('level', ClassFieldType.string), field('note', ClassFieldType.string)],
  ];
  model.tables = [
    // goes first on purpose: a table without a class must not affect the loading of the others
    TableMetaEntity()..id = 'Empty',
    TableMetaGroup()
      ..id = 'Data'
      ..entries = [
        TableMetaEntity()
          ..id = 'Items'
          ..classId = 'Item'
          ..rows = [
            rowOf('Potion', [
              simple('Potion'),
              simple(1),
              simple('Sword'),
              simple('Aa'),
              inlineOf([
                [10, 'Aa'],
                [20, 'Bb']
              ]),
              dictionaryOf({'Aa': 1.5, 'Bb': 2}),
              listOf(['Aa', 'x']),
            ]),
            rowOf('Scroll', [simple('Scroll'), simple(2), simple(''), simple('Bb'), inlineOf([]), dictionaryOf({}), listOf([])]),
            rowOf('Gem', [
              simple('Gem'),
              simple(3),
              simple('Potion'),
              simple('Cc'),
              inlineOf([
                [30, 'Cc']
              ]),
              dictionaryOf({'Cc': 0.5}),
              listOf(['z']),
            ]),
          ],
        TableMetaEntity()
          ..id = 'Weapons'
          ..classId = 'Weapon'
          ..columWidth = {'damage': 150}
          ..rows = [
            rowOf('Sword', [
              simple('Sword'),
              simple(5),
              simple('Potion'),
              simple('Aa'),
              inlineOf([
                [1, 'Bb']
              ]),
              dictionaryOf({}),
              listOf([]),
              simple(10.5)
            ]),
            rowOf('Bow', [simple('Bow'), simple(6), simple(''), simple('Bb'), inlineOf([]), dictionaryOf({}), listOf([]), simple(7.0)]),
          ],
      ],
    TableMetaEntity()
      ..id = 'Others'
      ..classId = 'Other'
      ..rows = [
        rowOf('OtherA', [simple('12'), simple('first')]),
        rowOf('OtherB', [simple('abc'), simple('second')]),
      ],
  ];
  // the same way as the application gets it
  return DbModel.fromJson(jsonDecode(jsonEncode(model.toJson())));
}

String toText(DbModel model) => const JsonEncoder.withIndent(' ').convert(model.toJson());

/// Ignores the differences that do not have any meaning for the user: 1 and 1.0, a missing and a default value.
/// Sizes of the columns are ignored too unless [withLayout] is set.
String toNormalizedText(DbModel model, {bool withLayout = false}) {
  dynamic normalize(dynamic value) {
    if (value is List) //
      return value.map(normalize).toList();
    if (value is Map) {
      return {
        for (final MapEntry(:key, value: entryValue) in value.entries)
          if ((withLayout || (key != 'columnInnerCellFlex' && key != 'columWidth' && key != 'idsColumnWidth')) &&
              !(key == 'exportList' && entryValue != true) &&
              !(key == 'rowHeightMultiplier' && (entryValue ?? 1) == 1))
            key: normalize(entryValue)
      };
    }
    return value is double && value == value.truncateToDouble() ? value.toInt() : value;
  }

  return const JsonEncoder.withIndent(' ').convert(normalize(jsonDecode(jsonEncode(model.toJson()))));
}

/// Compares the texts and reports only the different part.
void expectSameText(String actual, String expected, String reason) {
  if (actual == expected) //
    return;
  final actualLines = actual.split('\n');
  final expectedLines = expected.split('\n');
  var i = 0;
  while (i < actualLines.length && i < expectedLines.length && actualLines[i] == expectedLines[i]) //
    i++;
  String part(List<String> lines) => lines.skip(max(0, i - 8)).take(14).join('\n');
  fail('$reason\nExpected:\n${part(expectedLines)}\nActual:\n${part(actualLines)}');
}

/// Commands are always transferred between a client and a server as json.
BaseDbCmd transfer(BaseDbCmd command) => BaseDbCmd.decode(jsonDecode(jsonEncode(BaseDbCmd.encode(command))));

List<dynamic> valuesOf(DbModel model, String rowId) =>
    jsonDecode(jsonEncode(model.cache.getTableRow(rowId)!.row.values.map((e) => e.toJson()).toList()));

dynamic valueOf(DbModel model, String rowId, String fieldId) {
  final data = model.cache.getTableRow(rowId)!;
  final index = model.cache.getAllFieldsByClassId(data.table.classId)!.indexWhere((e) => e.id == fieldId);
  expect(index, greaterThan(-1), reason: 'field $fieldId');
  return valuesOf(model, rowId)[index];
}

List<String> rowIds(DbModel model, String tableId) => model.cache.getTable<TableMetaEntity>(tableId)!.rows.map((e) => e.id).toList();

/// Every column has a valid value in every row, and no value is shared between the cells.
void checkIntegrity(DbModel model, {String? reason}) {
  final where = reason == null ? '' : ' after $reason';
  final instances = Set<Object>.identity();
  final ids = <String>{};

  for (final entity in model.cache.allClasses) {
    final fields = model.cache.getAllFields(entity).map((e) => e.id).toList();
    expect(fields.toSet().length, fields.length, reason: 'repeating fields $fields in ${entity.id}$where');
  }

  for (final table in model.cache.allDataTables) {
    final fields = model.cache.getAllFieldsByClassId(table.classId) ?? [];
    for (final row in table.rows) {
      expect(ids.add(row.id), isTrue, reason: 'row id ${row.id} is repeated$where');
      expect(row.values.length, fields.length, reason: 'number of values in ${table.id}.${row.id}$where');
      for (var i = 0; i < fields.length; i++) {
        final cell = row.values[i];
        final name = '${table.id}.${row.id}.${fields[i].id}';
        expect(instances.add(cell), isTrue, reason: '$name shares its value with another cell$where');
        for (final item in cell.listInlineCellValues() ?? <DataTableCellListInlineItem>[]) //
          expect(instances.add(item), isTrue, reason: '$name shares an inline item with another cell$where');
        var valid = false;
        try {
          valid = DbModelUtils.validateValue(model, fields[i], cell);
        } catch (_) {}
        expect(valid, isTrue, reason: '$name has invalid value ${cell.toJson()} for type ${fields[i].typeInfo.type.name}$where');
      }
    }
  }

  final text = toText(model);
  expectSameText(toText(DbModel.fromJson(jsonDecode(text))), text, 'the project is not the same after saving and loading$where');
}

/// Executes a command and checks that undo and redo work, also repeatedly. The command stays applied.
void expectWorks(DbModel model, BaseDbCmd command, {bool withLayout = false}) {
  final name = command.$type!.name;
  final before = toNormalizedText(model, withLayout: withLayout);
  final undo = transfer(command.createUndoCmd(model));

  void run(BaseDbCmd command, String step) {
    final result = transfer(command).execute(model);
    expect(result.success, isTrue, reason: '$name $step: ${result.error}');
    checkIntegrity(model, reason: '$name $step');
  }

  run(command, 'execute');
  final after = toNormalizedText(model, withLayout: withLayout);
  for (var i = 0; i < 2; i++) {
    run(undo, 'undo');
    expectSameText(toNormalizedText(model, withLayout: withLayout), before, '$name: undo does not restore the initial state');
    run(command, 'redo');
    expectSameText(toNormalizedText(model, withLayout: withLayout), after, '$name: redo gives a different result');
  }
}

/// Checks that a command is rejected without an exception and without any changes in the model.
void expectRejected(DbModel model, BaseDbCmd command, [Pattern? error]) {
  final before = toText(model);
  final result = transfer(command).execute(model);
  expect(result.success, isFalse, reason: '${command.$type!.name} is expected to be rejected');
  expect(result.error, isNotEmpty);
  if (error != null) //
    expect(result.error, contains(error));
  expectSameText(toText(model), before, '${command.$type!.name} was rejected, but the model is modified');
}

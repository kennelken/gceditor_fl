import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/enum_value.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db_cmd/base_db_cmd.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_copypaste.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_cell_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_row_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_meta_entity.dart';

import 'command_test_utils.dart';

/// Applies all the commands, reverts them in the reverse order and applies again, checking every intermediate state.
void _expectSequenceWorks(DbModel model, List<BaseDbCmd Function()> steps) {
  final commands = <BaseDbCmd>[];
  final undoCommands = <BaseDbCmd>[];
  final states = [toNormalizedText(model)];

  void run(BaseDbCmd command, int index, String name) {
    final result = transfer(command).execute(model);
    expect(result.success, isTrue, reason: '$name of step $index ${command.$type!.name}: ${result.error}');
    checkIntegrity(model, reason: '$name of step $index');
  }

  for (var i = 0; i < steps.length; i++) {
    final command = steps[i]();
    commands.add(command);
    undoCommands.add(transfer(command.createUndoCmd(model)));
    run(command, i, 'execute');
    states.add(toNormalizedText(model));
  }
  for (var i = steps.length - 1; i >= 0; i--) {
    run(undoCommands[i], i, 'undo');
    expectSameText(toNormalizedText(model), states[i], 'undo of step $i gives a wrong state');
  }
  for (var i = 0; i < steps.length; i++) {
    run(commands[i], i, 'redo');
    expectSameText(toNormalizedText(model), states[i + 1], 'redo of step $i gives a wrong state');
  }
}

DbCmdAddClassField _addField(String classId, String id, ClassFieldType type, {int index = 0, String defaultValue = ''}) =>
    DbCmdAddClassField.values(entityId: classId, index: index, field: field(id, type, defaultValue: defaultValue));

DbCmdEditClass _setParent(String id, String? parentId) => DbCmdEditClass.values(entityId: id, editParentClassId: true, parentClassId: parentId);

DbCmdAddNewClass _addClass(String id) => DbCmdAddNewClass.fromType(entityId: id, type: ClassMetaType.$class, index: 0, parentId: null);

void main() {
  late DbModel model;
  setUp(() => model = buildModel());

  group('Deep hierarchy', () {
    const depth = 6;

    /// Level0 <- Level1 <- ... every class has its own field, table and row. Values are unique: 0, 1, 2...
    setUp(() {
      model = DbModel();
      for (var i = 0; i < depth; i++) {
        model.classes.add(ClassMetaEntity()
          ..id = 'Level$i'
          ..parent = i == 0 ? null : 'Level${i - 1}'
          ..fields = [field('f$i', ClassFieldType.int)]);
        model.tables.add(TableMetaEntity()
          ..id = 'Table$i'
          ..classId = 'Level$i'
          ..rows = [rowOf('row$i', List.generate(i + 1, (j) => simple(i * 10 + j)))]);
      }
      checkIntegrity(model);
    });

    test('a field can be added, retyped, renamed, moved and deleted on every level', () {
      for (var level = 0; level < depth; level++) {
        _expectSequenceWorks(model, [
          () => _addField('Level$level', 'extra$level', ClassFieldType.int, index: 1, defaultValue: '7'),
          () => DbCmdEditClassField.values(entityId: 'Level$level', fieldId: 'extra$level', newId: 'renamed$level', newType: typeOf(ClassFieldType.string)),
          () => DbCmdReorderClassField.values(entityId: 'Level$level', fieldIndex: 1, indexDelta: -1),
          () => DbCmdDeleteClassField.values(entityId: 'Level$level', fieldId: 'f$level'),
        ]);
        for (var i = 0; i < depth; i++) //
          expect(valuesOf(model, 'row$i').where((e) => e == '7'), hasLength(min(i, level) + 1), reason: 'level $level, row $i');
        // values of the other levels are not affected
        for (var i = level + 1; i < depth; i++) //
          expect(valueOf(model, 'row$i', 'f$i'), i * 10 + i);
      }
    });

    test('a class can be cut out of the middle and returned', () {
      for (var level = 1; level < depth; level++) {
        _expectSequenceWorks(model, [
          () => _setParent('Level$level', null),
          () => _addField('Level0', 'root_field', ClassFieldType.int),
          () => DbCmdDeleteClassField.values(entityId: 'Level0', fieldId: 'root_field'),
          () => _setParent('Level$level', 'Level${level - 1}'),
        ]);
        expect(valueOf(model, 'row${depth - 1}', 'f${depth - 1}'), (depth - 1) * 11);
      }
    });

    test('an interface can be moved along the hierarchy', () {
      _expectSequenceWorks(model, [
        () => _addClass('IExtra'),
        () => DbCmdEditClass.values(entityId: 'IExtra', classType: ClassType.interface),
        () => _addField('IExtra', 'note', ClassFieldType.string, defaultValue: 'x'),
        () => DbCmdAddClassInterface.values(entityId: 'Level3', index: 0, interfaceId: 'IExtra'),
        () => DbCmdEditTableCellValue.values(tableId: 'Table5', fieldId: 'note', rowId: 'row5', value: simple('kept')),
        // both the class and its parent have the interface for a while, so the values survive
        () => DbCmdAddClassInterface.values(entityId: 'Level1', index: 0, interfaceId: 'IExtra'),
        () => DbCmdDeleteClassInterface.values(entityId: 'Level3', index: 0),
      ]);
      expect(valueOf(model, 'row5', 'note'), 'kept');
      expect(valueOf(model, 'row1', 'note'), 'x');
    });
  });

  group('Names', () {
    test('ids of two rows can be swapped, the references follow', () {
      _expectSequenceWorks(model, [
        () => DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Potion', newId: 'temp'),
        () => DbCmdEditTableRowId.values(tableId: 'Weapons', oldId: 'Sword', newId: 'Potion'),
        () => DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'temp', newId: 'Sword'),
      ]);
      expect(valueOf(model, 'Sword', 'next'), 'Potion'); // it was Potion -> Sword
      expect(valueOf(model, 'Potion', 'next'), 'Sword');
      expect(valueOf(model, 'Gem', 'next'), 'Sword');
    });

    test('ids of two enum values can be swapped', () {
      DbCmdEditEnumValue rename(String from, String to) => DbCmdEditEnumValue.values(entityId: 'Kind', valueId: from, newId: to);
      _expectSequenceWorks(model, [() => rename('Aa', 'temp'), () => rename('Bb', 'Aa'), () => rename('temp', 'Bb')]);
      expect(valueOf(model, 'Potion', 'kind'), 'Bb');
      expect(valueOf(model, 'Potion', 'prices'), [
        {'k': 'Bb', 'v': 1.5},
        {'k': 'Aa', 'v': 2}
      ]);
    });

    test('ids of two classes can be swapped', () {
      DbCmdEditMetaEntityId rename(String from, String to) => DbCmdEditMetaEntityId.values(entityId: from, newValue: to);
      _expectSequenceWorks(model, [() => rename('Item', 'temp'), () => rename('Other', 'Item'), () => rename('temp', 'Other')]);
      expect(model.cache.getTable<TableMetaEntity>('Items')!.classId, 'Other');
      expect(model.cache.getClass<ClassMetaEntity>('Weapon')!.parent, 'Other');
      expect(model.cache.getField('next', model.cache.getClass('Other'))!.typeInfo.classId, 'Other');
    });

    test('an enum value with the same id in another enum is not affected', () {
      model.classes.add(ClassMetaEntityEnum()
        ..id = 'Kind2'
        ..values = [EnumValue()..id = 'Aa']);
      model.cache.invalidate();
      _expectSequenceWorks(model, [
        () => _addField('Other', 'kind2', ClassFieldType.int),
        () => DbCmdEditClassField.values(
            entityId: 'Other', fieldId: 'kind2', newType: typeOf(ClassFieldType.reference, 'Kind2'), newDefaultValue: 'Aa'),
        () => DbCmdEditTableCellValue.values(tableId: 'Others', fieldId: 'kind2', rowId: 'OtherA', value: simple('Aa')),
        () => DbCmdEditEnumValue.values(entityId: 'Kind', valueId: 'Aa', newId: 'Renamed'),
      ]);
      expect(valueOf(model, 'OtherA', 'kind2'), 'Aa');
      expect(valueOf(model, 'Potion', 'kind'), 'Renamed');
    });

    test('a row can reference itself', () {
      _expectSequenceWorks(model, [
        () => DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'next', rowId: 'Potion', value: simple('Potion')),
        () => DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Potion', newId: 'Elixir'),
      ]);
      expect(valueOf(model, 'Elixir', 'next'), 'Elixir');
    });
  });

  group('Data', () {
    test('special characters survive everything', () {
      const texts = ['', ' ', '"quoted"', "it's", 'a\tb', 'line1\nline2\r\n', r'back\slash $1 {name}', 'Привет, 世界 🎮', '[1, 2]', '{"vs":[1]}', 'null'];
      for (final text in texts) {
        model = buildModel();
        _expectSequenceWorks(model, [
          () => DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'title', rowId: 'Gem', value: simple(text)),
          () => DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'tags', rowId: 'Gem', value: listOf([text, text])),
          // rows are transferred as text by these commands
          () => DbCmdCopyPaste.values(fromTableId: 'Items', toTableId: 'Weapons', fromIndices: [2], toIndices: [0], cut: true).prepareCommand(model),
          () => DbCmdCopyPaste.values(fromTableId: 'Weapons', toTableId: null, fromIndices: [0], toIndices: null, delete: true).prepareCommand(model),
        ]);
      }
    });

    test('a table can be emptied, rebuilt with another class and filled again', () {
      _expectSequenceWorks(model, [
        () => DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Scroll'),
        () => DbCmdCopyPaste.values(fromTableId: 'Items', toTableId: null, fromIndices: [0, 1], toIndices: null, delete: true).prepareCommand(model),
        () => DbCmdEditTable.values(entityId: 'Items', classId: 'Loot'),
        () => DbCmdAddDataRow.values(tableId: 'Items', rowId: 'Potion', index: 0),
        () => DbCmdEditTable.values(entityId: 'Items', classId: 'Weapon'),
      ]);
      expect(valueOf(model, 'Potion', 'damage'), 1.5);
    });

    test('a chain of type changes returns the original values', () {
      final reference = typeOf(ClassFieldType.reference, 'Kind');
      DbCmdEditClassField retype(ClassFieldType type, {dynamic key, dynamic value}) => DbCmdEditClassField.values(
          entityId: 'Item', fieldId: 'prices', newType: typeOf(type), newKeyType: key, newValueType: value, newDefaultValue: '');
      final before = valueOf(model, 'Potion', 'prices');
      final initial = toNormalizedText(model);
      _expectSequenceWorks(model, [
        () => retype(ClassFieldType.dictionary, key: typeOf(ClassFieldType.string), value: typeOf(ClassFieldType.string)),
        () => retype(ClassFieldType.dictionary, key: reference, value: typeOf(ClassFieldType.int)),
        () => retype(ClassFieldType.listInline, value: typeOf(ClassFieldType.reference, 'Loot')),
        () => retype(ClassFieldType.list, value: reference),
        () => retype(ClassFieldType.int),
      ]);
      expect(before, hasLength(2));
      expect(toNormalizedText(model), isNot(initial));
    });

    test('two inline columns of the same class are independent', () {
      _expectSequenceWorks(model, [
        () => _addField('Weapon', 'loot2', ClassFieldType.int),
        () => DbCmdEditClassField.values(
            entityId: 'Weapon',
            fieldId: 'loot2',
            newType: typeOf(ClassFieldType.listInline),
            newValueType: typeOf(ClassFieldType.reference, 'Loot'),
            newDefaultValue: ''),
        () => DbCmdEditTableCellValue.values(
            tableId: 'Weapons',
            fieldId: 'loot2',
            rowId: 'Sword',
            value: inlineOf([
              [100, 'Cc'],
              [200, 'Aa'],
            ])),
        () => DbCmdDeleteClassField.values(entityId: 'Loot', fieldId: 'amount'),
        () => _addField('Loot', 'chance', ClassFieldType.float, index: 1, defaultValue: '0.5'),
        () => DbCmdReorderClassField.values(entityId: 'Loot', fieldIndex: 0, indexDelta: 1),
      ]);
      expect(valueOf(model, 'Sword', 'loot2'), [
        {'vs': [0.5, 'Cc']},
        {'vs': [0.5, 'Aa']}
      ]);
      expect(valueOf(model, 'Sword', 'loot'), [
        {'vs': [0.5, 'Bb']}
      ]);
    });

    test('a whole feature can be built and removed', () {
      _expectSequenceWorks(model, [
        () => DbCmdAddNewClass.fromType(entityId: 'Quests', type: ClassMetaType.$group, index: 0, parentId: null),
        () => DbCmdAddNewClass.fromType(entityId: 'Quest', type: ClassMetaType.$class, index: 0, parentId: 'Quests'),
        () => _addField('Quest', 'reward', ClassFieldType.int),
        () => DbCmdEditClassField.values(entityId: 'Quest', fieldId: 'reward', newType: typeOf(ClassFieldType.reference, 'Item'), newDefaultValue: 'Potion'),
        () => DbCmdAddNewTable.fromType(entityId: 'QuestTable', type: TableMetaType.$table, index: 0, parentId: null),
        () => DbCmdEditTable.values(entityId: 'QuestTable', classId: 'Quest'),
        () => DbCmdAddDataRow.values(tableId: 'QuestTable', rowId: 'FirstQuest', index: 0),
        () => DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Potion', newId: 'Elixir'),
        () => DbCmdReorderMetaEntity.values(entityId: 'QuestTable', parentId: 'Data', index: 2),
        () => DbCmdDeleteTable.values(entityId: 'QuestTable'),
        () => DbCmdDeleteClass.values(entityId: 'Quest'),
        () => DbCmdDeleteClass.values(entityId: 'Quests'),
      ]);
    });
  });

  group('Undo after changes made by another user', () {
    /// Executes the own command, then the commands of another user, and returns the undo command.
    BaseDbCmd prepare(BaseDbCmd own, List<BaseDbCmd> others) {
      final undo = transfer(own.createUndoCmd(model));
      for (final command in [own, ...others]) {
        final result = transfer(command).execute(model);
        expect(result.success, isTrue, reason: result.error);
      }
      return undo;
    }

    test('undo of deletion does not affect new rows', () {
      final undo = prepare(DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Potion'), [
        DbCmdAddDataRow.values(tableId: 'Items', rowId: 'Added', index: 2),
        DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'level', rowId: 'Gem', value: simple(99)),
      ]);
      expect(undo.execute(model).success, isTrue);
      checkIntegrity(model);
      expect(rowIds(model, 'Items'), ['Potion', 'Scroll', 'Gem', 'Added']);
      expect(valueOf(model, 'Gem', 'level'), 99);
    });

    test('undo is rejected if it does not fit the model anymore', () {
      final cases = <(BaseDbCmd, List<BaseDbCmd>)>[
        // columns of the deleted row are different now
        (DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Potion'), [_addField('Item', 'extra', ClassFieldType.int)]),
        // the id is already used
        (
          DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Potion'),
          [DbCmdAddDataRow.values(tableId: 'Weapons', rowId: 'Potion', index: 0)]
        ),
        (DbCmdDeleteClass.values(entityId: 'IRare'), [_addClass('IRare')]),
        (DbCmdDeleteClassField.values(entityId: 'Weapon', fieldId: 'damage'), [_addField('Base', 'damage', ClassFieldType.int)]),
        // number of rows is different
        (
          DbCmdDeleteClassField.values(entityId: 'Weapon', fieldId: 'damage'),
          [DbCmdAddDataRow.values(tableId: 'Weapons', rowId: 'Added', index: 0)]
        ),
        // the edited items do not exist
        (
          DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'level', rowId: 'Gem', value: simple(1)),
          [DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Gem')]
        ),
        (
          DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'level', rowId: 'Gem', value: simple(1)),
          [DbCmdDeleteClassField.values(entityId: 'Base', fieldId: 'level')]
        ),
        // the previous value does not fit the new type
        (
          DbCmdEditTableCellValue.values(tableId: 'Others', fieldId: 'note', rowId: 'OtherA', value: simple('1')),
          [DbCmdEditClassField.values(entityId: 'Other', fieldId: 'note', newType: typeOf(ClassFieldType.int), newDefaultValue: '')]
        ),
        (
          DbCmdReorderDataRow.values(tableId: 'Items', indexFrom: 0, indexTo: 3),
          [DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Gem')]
        ),
        (
          DbCmdDeleteTable.values(entityId: 'Weapons'),
          [DbCmdEditMetaEntityId.values(entityId: 'Other', newValue: 'Weapons')]
        ),
      ];
      for (final (own, others) in cases) {
        model = buildModel();
        final undo = prepare(own, others);
        expectRejected(model, undo);
        checkIntegrity(model, reason: 'rejected undo of ${own.$type!.name}');
      }
    });

    test('a table can not be restored if its class is deleted or changed, or its rows exist already', () {
      expectRejected(
          model,
          prepare(DbCmdDeleteTable.values(entityId: 'Weapons'), [
            DbCmdDeleteClass.values(entityId: 'Weapon'),
          ]));

      model = buildModel();
      expectRejected(
          model,
          prepare(DbCmdDeleteTable.values(entityId: 'Weapons'), [
            _addField('Weapon', 'extra', ClassFieldType.int),
          ]));

      model = buildModel();
      expectRejected(
          model,
          prepare(DbCmdDeleteTable.values(entityId: 'Weapons'), [
            DbCmdAddDataRow.values(tableId: 'Items', rowId: 'Sword', index: 0),
          ]));
      checkIntegrity(model);
    });

    test('a table can not be restored if a class of its inline list is changed', () {
      expectRejected(model, prepare(DbCmdDeleteTable.values(entityId: 'Items'), [_addField('Loot', 'extra', ClassFieldType.int)]));
      checkIntegrity(model);
    });

    test('a table with invalid references can be restored', () {
      model.cache.getTableRow('Potion')!.row.values[2] = simple('not-found');
      expectWorks(model, DbCmdDeleteTable.values(entityId: 'Items'));
    });

    test('a class can not be restored if the classes it depends on are deleted', () {
      model = buildModel();
      final setup = [
        _addClass('Child'),
        DbCmdAddClassInterface.values(entityId: 'Child', index: 0, interfaceId: 'IRare'),
      ];
      for (final command in setup) //
        expect(command.execute(model).success, isTrue);
      expectRejected(model, prepare(DbCmdDeleteClass.values(entityId: 'Child'), [DbCmdDeleteClass.values(entityId: 'IRare')]));
      checkIntegrity(model);
    });
  });
}

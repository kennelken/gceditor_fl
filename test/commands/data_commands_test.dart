import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_group.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db/table_meta_group.dart';
import 'package:gceditor/model/db_cmd/base_db_cmd.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_copypaste.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_file_settings.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_description.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_project_settings.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_cell_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_row_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_fill_column.dart';
import 'package:gceditor/model/db_cmd/db_cmd_generate_enum_values_from_files.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_meta_entity.dart';
import 'package:gceditor/model/db_cmd/db_cmd_resize_column.dart';
import 'package:gceditor/model/db_cmd/db_cmd_resize_inner_cell.dart';
import 'package:gceditor/model/db_network/data_table_column.dart';
import 'package:gceditor/model/project_context.dart';
import 'package:gceditor/model/state/db_model_factory.dart';

import 'command_test_utils.dart';

void main() {
  late DbModel model;
  setUp(() => model = buildModel());

  test('Exceptions during the validation are reported as errors', () {
    // the same number of values as columns is expected, so the validation throws internally
    expectRejected(
        model,
        DbCmdEditTableCellValue.values(
            tableId: 'Items',
            fieldId: 'loot',
            rowId: 'Potion',
            value: inlineOf([
              [1]
            ])));
  });

  test('A table without a class does not affect the loading of the next tables', () {
    // an empty list is not distinguishable from an empty simple value in json, so the type has to be specified after loading
    final cell = model.cache.getTableRow('Scroll')!.row.values.last;
    expect(cell.listCellValues, isEmpty);
    expect(cell.simpleValue, isNull);
  });

  group('tables', () {
    test('can be added and deleted', () {
      expectWorks(model, DbCmdAddNewTable.fromType(entityId: 'NewTable', type: TableMetaType.$table, index: 1, parentId: 'Data'));
      expectWorks(model, DbCmdAddNewTable.fromType(entityId: 'NewGroup', type: TableMetaType.$group, index: null, parentId: null));
      expectWorks(model, DbCmdDeleteTable.values(entityId: 'Items')); // with rows
      expectRejected(model, DbCmdDeleteTable.values(entityId: 'Data'), 'is not empty');
      expectRejected(model, DbCmdDeleteTable.values(entityId: 'Item'));
      expectRejected(model, DbCmdAddNewTable.fromType(entityId: 'Weapons', type: TableMetaType.$table, index: 0, parentId: null));
      expectRejected(model, DbCmdAddNewTable.fromType(entityId: 'Weapon', type: TableMetaType.$table, index: 0, parentId: null));
      expectRejected(model, DbCmdAddNewTable.fromType(entityId: 'New', type: TableMetaType.$table, index: 9, parentId: null));
      expectRejected(model, DbCmdAddNewTable.fromType(entityId: 'New', type: TableMetaType.$table, index: 0, parentId: 'Weapons'));
      expectRejected(model, DbCmdAddNewTable.fromType(entityId: 'New', type: TableMetaType.$table, index: 0, parentId: 'Missing'));
    });

    test('class can be set for the first time and undone', () {
      expectWorks(model, DbCmdEditTable.values(entityId: 'Empty', classId: 'Item'));
      expect(model.cache.getTable<TableMetaEntity>('Empty')!.classId, 'Item');
    });

    test('class can be changed, the values are kept or converted', () {
      expectWorks(model, DbCmdEditTable.values(entityId: 'Items', classId: 'Weapon'));
      expect(valueOf(model, 'Potion', 'level'), 1);
      expect(valueOf(model, 'Potion', 'damage'), 1.5);
      // "level" is int in "Weapon" and string in "Other"
      expectWorks(model, DbCmdEditTable.values(entityId: 'Items', classId: 'Other'));
      expect(valueOf(model, 'Potion', 'level'), '1');
      expectWorks(model, DbCmdEditTable.values(entityId: 'Others', classId: 'Item'));
      expect([valueOf(model, 'OtherA', 'level'), valueOf(model, 'OtherB', 'level')], [12, 1]);
    });

    test('properties and invalid arguments', () {
      expectWorks(model, DbCmdEditTable.values(entityId: 'Items', exportList: true));
      expectWorks(model, DbCmdEditTable.values(entityId: 'Items', rowHeightMultiplier: 2));
      expectRejected(model, DbCmdEditTable.values(entityId: 'Items', rowHeightMultiplier: 0));
      expectRejected(model, DbCmdEditTable.values(entityId: 'Items', rowHeightMultiplier: 1000));
      expectRejected(model, DbCmdEditTable.values(entityId: 'Missing', exportList: true));
      expectRejected(model, DbCmdEditTable.values(entityId: 'Data', exportList: true));
      for (final classId in ['Missing', 'Kind', 'INamed', 'Classes']) //
        expectRejected(model, DbCmdEditTable.values(entityId: 'Items', classId: classId));
      expectRejected(model, DbCmdEditTable.values(entityId: 'Empty', dataColumns: [DataTableColumn.data('level', [])]));
    });

    test('column sizes', () {
      double? width() => model.cache.getTable<TableMetaEntity>('Weapons')!.columWidth['damage'];
      expectWorks(model, DbCmdResizeColumn.values(tableId: 'Weapons', fieldId: 'damage', width: 200, oldWidth: 150));
      expect(width(), 200);
      expect(DbCmdResizeColumn.values(tableId: 'Weapons', fieldId: 'damage', width: 300, oldWidth: 200).createUndoCmd(model).execute(model).success, isTrue);
      expect(width(), 200);
      expectWorks(model, DbCmdResizeColumn.values(tableId: 'Weapons', toResizeIds: true, width: 200, oldWidth: 200));
      expectWorks(model, DbCmdResizeInnerCell.values(tableId: 'Items', fieldId: 'loot', flexes: [0.3, 0.7], oldFlexes: [0.5, 0.5]));
      expect(model.cache.getTable<TableMetaEntity>('Items')!.columnInnerCellFlex['loot'], [closeTo(0.3, 0.001), closeTo(0.7, 0.001)]);

      expectRejected(model, DbCmdResizeColumn.values(tableId: 'Weapons', fieldId: 'missing', width: 200, oldWidth: 150));
      expectRejected(model, DbCmdResizeColumn.values(tableId: 'Weapons', width: 200, oldWidth: 150));
      expectRejected(model, DbCmdResizeColumn.values(tableId: 'Weapons', fieldId: 'damage', toResizeIds: true, width: 200, oldWidth: 150));
      expectRejected(model, DbCmdResizeColumn.values(tableId: 'Weapons', fieldId: 'damage', width: 1, oldWidth: 150));
      expectRejected(model, DbCmdResizeColumn.values(tableId: 'Empty', fieldId: 'damage', width: 200, oldWidth: 150));
      expectRejected(model, DbCmdResizeInnerCell.values(tableId: 'Items', fieldId: 'loot', flexes: [0.3, 0.3], oldFlexes: [0.5, 0.5]));
      expectRejected(model, DbCmdResizeInnerCell.values(tableId: 'Items', fieldId: 'loot', flexes: [0.3, 0.3, 0.4], oldFlexes: [0.5, 0.5]));
      expectRejected(model, DbCmdResizeInnerCell.values(tableId: 'Items', fieldId: 'level', flexes: [0.5, 0.5], oldFlexes: [0.5, 0.5]));
    });
  });

  group('rows', () {
    test('can be added with default and custom values and deleted', () {
      expectWorks(model, DbCmdAddDataRow.values(tableId: 'Items', rowId: 'NewRow', index: 1));
      expect(rowIds(model, 'Items'), ['Potion', 'NewRow', 'Scroll', 'Gem']);
      expect(valuesOf(model, 'NewRow'), [
        'none',
        1,
        '',
        'Aa',
        [
          {'vs': [5, 'Bb']}
        ],
        [],
        []
      ]);
      expectWorks(model, DbCmdAddDataRow.values(tableId: 'Others', rowId: 'NewOther', index: 2, tableRowValues: rowOf('NewOther', [simple('a'), simple('b')])));
      for (final id in ['Potion', 'NewRow', 'Scroll', 'Gem']) //
        expectWorks(model, DbCmdDeleteDataRow.values(tableId: 'Items', rowId: id));
    });

    test('invalid arguments are rejected', () {
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Items', rowId: 'Sword', index: 0), 'already exists'); // from another table
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Items', rowId: 'New', index: 4));
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Items', rowId: 'New', index: -1));
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Empty', rowId: 'New', index: 0), 'does not have a class');
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Data', rowId: 'New', index: 0));
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Missing', rowId: 'New', index: 0));
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Others', rowId: 'New', index: 0, tableRowValues: rowOf('New', [simple('a')])), 'length');
      expectRejected(model, DbCmdAddDataRow.values(tableId: 'Others', rowId: 'New', index: 0, tableRowValues: rowOf('New', [simple('a'), simple(1)])), 'Invalid value');
      expectRejected(model, DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Sword'));
      expectRejected(model, DbCmdDeleteDataRow.values(tableId: 'Missing', rowId: 'Sword'));
    });

    test('can be reordered to any position', () {
      for (var from = 0; from < 3; from++) {
        for (var to = 0; to <= 3; to++) {
          model = buildModel();
          final command = DbCmdReorderDataRow.values(tableId: 'Items', indexFrom: from, indexTo: to);
          if (from == to) //
            expectRejected(model, command);
          else if (to != from + 1) // it is the current position
            expectWorks(model, command);
        }
      }
      for (final (from, to) in [(-1, 0), (3, 0), (0, 4), (0, -1)]) //
        expectRejected(model, DbCmdReorderDataRow.values(tableId: 'Items', indexFrom: from, indexTo: to));
    });

    test('renaming updates the references', () {
      expectWorks(model, DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Potion', newId: 'Elixir'));
      expect([valueOf(model, 'Gem', 'next'), valueOf(model, 'Sword', 'next')], ['Elixir', 'Elixir']);
      expect(valueOf(model, 'Elixir', 'title'), 'Potion'); // just a text
      expectWorks(model, DbCmdEditTableRowId.values(tableId: 'Weapons', oldId: 'Sword', newId: 'Blade')); // referenced through a parent class
      expect(valueOf(model, 'Elixir', 'next'), 'Blade');
      for (final newId in ['Gem', 'Bow', 'Item', '1', '']) //
        expectRejected(model, DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Scroll', newId: newId));
      expectRejected(model, DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Blade', newId: 'New'));
    });

    test('cells', () {
      expectWorks(model, DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'level', rowId: 'Gem', value: simple(-1)));
      expectWorks(model, DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'tags', rowId: 'Gem', value: listOf([])));
      expectWorks(model, DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'prices', rowId: 'Scroll', value: dictionaryOf({'Aa': 5})));
      expectWorks(
          model,
          DbCmdEditTableCellValue.values(
              tableId: 'Items',
              fieldId: 'loot',
              rowId: 'Scroll',
              value: inlineOf([
                [1, 'Aa']
              ])));
      for (final value in [simple('1'), simple(1.5), simple(null), simple(2147483648), listOf([1])]) //
        expectRejected(model, DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'level', rowId: 'Gem', value: value));
      expectRejected(model, DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'missing', rowId: 'Gem', value: simple(1)));
      expectRejected(model, DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'level', rowId: 'Sword', value: simple(1)));
      expectRejected(model, DbCmdEditTableCellValue.values(tableId: 'Empty', fieldId: 'level', rowId: 'Sword', value: simple(1)));
    });

    test('a column can be filled, undo does not affect other columns', () {
      final command = DbCmdFillColumn.values(dataColumnsByTable: {
        'Items': [
          DataTableColumn.data('level', [simple(7), simple(8), simple(9)])
        ]
      });
      expectWorks(model, command);
      final undo = command.createUndoCmd(model);
      model.cache.getTableRow('Potion')!.row.values[0] = simple('changed by another user');
      expect(undo.execute(model).success, isTrue);
      expect(valueOf(model, 'Potion', 'title'), 'changed by another user');

      expectRejected(model, DbCmdFillColumn.values(dataColumnsByTable: {'Items': [DataTableColumn.data('level', [simple(7)])]}));
      expectRejected(model, DbCmdFillColumn.values(dataColumnsByTable: {'Missing': []}));
      expectRejected(model, DbCmdFillColumn.values(dataColumnsByTable: {'Data': []}));
      expectRejected(model, DbCmdFillColumn.values(dataColumnsByTable: null));
    });
  });

  group('copypaste', () {
    DbCmdCopyPaste paste(String? from, String? to, List<int>? fromIndices, List<int>? toIndices, {bool? cut, bool? replace, bool? delete}) =>
        DbCmdCopyPaste.values(fromTableId: from, toTableId: to, fromIndices: fromIndices, toIndices: toIndices, cut: cut, replace: replace, delete: delete)
            .prepareCommand(model);
    DbCmdCopyPaste external(List<List<dynamic>> values, List<String> columns, String to, List<int> toIndices, {bool? replace}) => DbCmdCopyPaste.values(
            fromTableId: null, toTableId: to, fromIndices: null, toIndices: toIndices, fromValues: values, fromColumns: columns, replace: replace)
        .prepareCommand(model);

    test('delete', () {
      expectWorks(model, paste('Items', null, [2, 0], null, delete: true));
      expect(rowIds(model, 'Items'), ['Scroll']);
      expectWorks(model, paste('Items', null, [0], null, delete: true));
      expect(rowIds(model, 'Items'), isEmpty);
    });

    test('copy inside of a table gives new ids and independent values', () {
      expectWorks(model, paste('Items', 'Items', [0, 2], [1, 2]));
      expect(rowIds(model, 'Items'), hasLength(5));
      final copyId = rowIds(model, 'Items')[1];
      expect(copyId, startsWith('Potion_'));
      expect(valuesOf(model, copyId), valuesOf(model, 'Potion'));
      // modifies the inner values in place
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Loot', index: 0, field: field('chance', ClassFieldType.int)));
      expect(valueOf(model, 'Potion', 'loot')[0], {'vs': [0, 10, 'Aa']});
    });

    test('copy and cut to a table of another class', () {
      expectWorks(model, paste('Items', 'Weapons', [0, 1], [0, 1]));
      expectWorks(model, paste('Items', 'Weapons', [0, 2], [1, 2], cut: true));
      expect(rowIds(model, 'Items'), ['Scroll']);
      expect(rowIds(model, 'Weapons').sublist(1, 3), ['Potion', 'Gem']);
      expect(valueOf(model, 'Potion', 'level'), 1);
      expect(valueOf(model, 'Potion', 'damage'), 1.5);
      expectWorks(model, paste('Weapons', 'Items', [1, 2], [0, 1], cut: true));
    });

    test('replace keeps the ids of the target rows', () {
      expectWorks(model, paste('Items', 'Items', [0], [1], replace: true));
      expect(rowIds(model, 'Items'), ['Potion', 'Scroll', 'Gem']);
      expect(valuesOf(model, 'Scroll'), valuesOf(model, 'Potion'));
      expectWorks(model, paste('Weapons', 'Items', [0, 1], [0, 2], replace: true));
      expect([valueOf(model, 'Potion', 'level'), valueOf(model, 'Gem', 'level')], [5, 6]);
    });

    test('replace in a table with a different order of columns', () {
      // "level" is the second column in "Items" and the first one in "Others"
      expectWorks(model, DbCmdEditClassField.values(entityId: 'Other', fieldId: 'level', newType: typeOf(ClassFieldType.int), newDefaultValue: '0'));
      expectWorks(model, paste('Items', 'Others', [2], [0], replace: true));
      expect(valuesOf(model, 'OtherA'), [3, 'first']);
    });

    test('cut and replace', () {
      expectWorks(model, paste('Weapons', 'Items', [0], [2], cut: true, replace: true));
      expect(rowIds(model, 'Weapons'), ['Bow']);
      expect(valueOf(model, 'Gem', 'title'), 'Sword');
    });

    test('rows of a class without fields', () {
      expectWorks(model, DbCmdEditTable.values(entityId: 'Others', classId: 'Loot'));
      expectWorks(model, DbCmdDeleteClassField.values(entityId: 'Loot', fieldId: 'amount'));
      expectWorks(model, DbCmdDeleteClassField.values(entityId: 'Loot', fieldId: 'kind'));
      expectWorks(model, paste('Others', 'Items', [0], [1], cut: true, replace: true));
      expectWorks(model, paste('Others', 'Items', [0], [0], cut: true));
      expect(rowIds(model, 'Others'), isEmpty);
    });

    test('paste from a spreadsheet', () {
      expectWorks(model, external([['NewA', '5', 'text'], ['Sword', 'abc', '']], ['level', 'title'], 'Items', [0, 1]));
      expect([valueOf(model, 'NewA', 'level'), valueOf(model, 'NewA', 'title')], [5, 'text']);
      expect(rowIds(model, 'Items')[1], startsWith('Sword_'));
      expect(valueOf(model, rowIds(model, 'Items')[1], 'level'), 0); // an invalid value
      expectWorks(model, external([['any', '77']], ['level'], 'Items', [0], replace: true));
      expect(valueOf(model, 'NewA', 'level'), 77);
      expect(valueOf(model, 'NewA', 'title'), 'text');
    });

    test('invalid numbers from a spreadsheet do not get into the model', () {
      expectWorks(model, external([['NewA', 'NaN'], ['NewB', '99999999999'], ['NewC', '']], ['level'], 'Items', [0, 1, 2]));
      expectWorks(model, external([['NewD', 'NaN'], ['NewE', 'Infinity']], ['damage'], 'Weapons', [0, 1]));
    });

    test('undo of delete keeps the references with an unusual format', () {
      final row = model.cache.getTableRow('Potion')!.row;
      row.values[2] = simple('iron-sword');
      row.values[4] = inlineOf([
        [1, 'not found']
      ]);
      row.values[5] = dictionaryOf({'not-found': 1.5});
      expectWorks(model, paste('Items', null, [0], null, delete: true));
    });

    test('repeating ids from a spreadsheet become unique', () {
      expectWorks(model, external([['Same', '1'], ['Same', '2'], ['Same', '3']], ['level'], 'Items', [0, 1, 2]));
      expect(rowIds(model, 'Items').toSet(), hasLength(6));
    });

    test('undo of delete restores the values of all types', () {
      const cells = {
        ClassFieldType.bool: 1,
        ClassFieldType.long: 99999999999,
        ClassFieldType.double: 1.25,
        ClassFieldType.color: 4278255360,
        ClassFieldType.date: '2020.01.02 03:04:05',
        ClassFieldType.duration: '1d 2h 5ms',
        ClassFieldType.vector2: 'x:1 y:2.5',
        ClassFieldType.vector4Int: 'x:1 y:2 z:3 w:4',
        ClassFieldType.rectangle: 'x:0 y:0 w:1 h:1',
        ClassFieldType.text: 'multi\nline "text"',
      };
      for (final MapEntry(key: type, :value) in cells.entries) {
        expectWorks(model, DbCmdAddClassField.values(entityId: 'Other', index: 0, field: field('f_${type.name}', type)));
        expectWorks(model, DbCmdEditTableCellValue.values(tableId: 'Others', fieldId: 'f_${type.name}', rowId: 'OtherA', value: simple(value)));
      }
      final before = valuesOf(model, 'OtherA');
      final command = paste('Others', null, [0], null, delete: true);
      final undo = transfer(command.createUndoCmd(model));
      expect(command.execute(model).success, isTrue);
      expect(undo.execute(model).success, isTrue);
      // the notation of vectors may change from "1" to "1.0"
      String normalize(List<dynamic> values) => values.join('|').replaceAll(RegExp(r'\.0(?=\D|$)'), '');
      expect(normalize(valuesOf(model, 'OtherA')), normalize(before));
    });

    test('invalid arguments are rejected', () {
      BaseDbCmd raw(String? from, String? to, List<int>? fromIndices, List<int>? toIndices, {bool? cut, bool? replace, bool? delete}) =>
          DbCmdCopyPaste.values(fromTableId: from, toTableId: to, fromIndices: fromIndices, toIndices: toIndices, cut: cut, replace: replace, delete: delete);
      expectRejected(model, raw('Items', null, [5], null, delete: true));
      expectRejected(model, raw('Items', null, [-1], null, delete: true));
      expectRejected(model, raw('Missing', null, [0], null, delete: true));
      expectRejected(model, raw('Items', 'Items', [0], [0], delete: true, replace: true));
      expectRejected(model, raw('Items', 'Items', [0], [1], cut: true));
      expectRejected(model, raw('Items', 'Items', [0], [1])); // idSuffixes are not prepared
      expectRejected(model, raw('Items', 'Weapons', [0], [1, 2], replace: true));
      expectRejected(model, raw('Items', 'Weapons', [0], [9], replace: true));
      expectRejected(model, raw('Items', 'Weapons', [], [], cut: true));
      expectRejected(model, raw('Items', 'Missing', [0], [0], cut: true));
      expectRejected(model, raw('Items', 'Weapons', [0, 1], [0, 0], cut: true));
      expectRejected(model, raw('Items', 'Weapons', [0], [9], cut: true));
      expectRejected(model, raw('Items', 'Weapons', [0], null, cut: true));
      expectRejected(model, raw('Items', 'Empty', [0], [0], cut: true));
      expectRejected(model, external([['NewA', '1', '2']], ['level'], 'Items', [0]));
    });
  });

  group('tree', () {
    test('items can be moved to any position of the same and of another group', () {
      List<String> idsOf(String? parentId) =>
          (parentId == null ? model.classes : model.cache.getClass<ClassMetaGroup>(parentId)!.entries).map((e) => e.id).toList();

      for (final entityId in ['Loot', 'IRare', 'Weapon', 'Other', 'Kind']) {
        for (final parentId in [null, 'Classes', 'Enums']) {
          final size = idsOf(parentId).length;
          for (var index = 0; index <= size; index++) {
            model = buildModel();
            final expected = idsOf(parentId);
            // the item is inserted before the item that is currently at the index
            expected.insert(index, 'marker');
            expected.remove(entityId);
            expected[expected.indexOf('marker')] = entityId;
            expectWorks(model, DbCmdReorderMetaEntity.values(entityId: entityId, parentId: parentId, index: index));
            expect(idsOf(parentId), expected, reason: '$entityId to $parentId[$index]');
          }
        }
      }
    });

    test('invalid moves are rejected', () {
      expectWorks(model, DbCmdAddNewTable.fromType(entityId: 'Inner', type: TableMetaType.$group, index: 0, parentId: 'Data'));
      DbCmdReorderMetaEntity move(String id, String? parentId, [int index = 0]) =>
          DbCmdReorderMetaEntity.values(entityId: id, parentId: parentId, index: index);
      expectRejected(model, move('Data', 'Inner')); // into its own child
      expectRejected(model, move('Data', 'Data'));
      expectRejected(model, move('Items', 'Classes')); // a table into a group of classes
      expectRejected(model, move('Item', 'Data'));
      expectRejected(model, move('Item', 'Base')); // not a group
      expectRejected(model, move('Item', 'Missing'));
      expectRejected(model, move('Missing', null));
      expectRejected(model, move('Item', null, 9));
      expectRejected(model, move('Item', null, -1));
    });

    test('renaming updates all the references', () {
      for (final (oldId, newId) in [('Item', 'Thing'), ('Kind', 'Type'), ('Loot', 'Drop'), ('INamed', 'ITitled'), ('Base', 'Root'), ('Items', 'Things'), ('Classes', 'Folder')]) //
        expectWorks(model, DbCmdEditMetaEntityId.values(entityId: oldId, newValue: newId));
      expect(model.cache.getTable<TableMetaGroup>('Data')!.entries.map((e) => (e as TableMetaEntity).classId), ['Thing', 'Weapon']);
      expect(valueOf(model, 'Sword', 'loot'), [
        {'vs': [1, 'Bb']}
      ]);
      for (final newId in ['Weapon', 'Weapons', '1', '']) //
        expectRejected(model, DbCmdEditMetaEntityId.values(entityId: 'Thing', newValue: newId));
      expectRejected(model, DbCmdEditMetaEntityId.values(entityId: 'Missing', newValue: 'New'));
    });

    test('descriptions', () {
      for (final id in ['Item', 'Kind', 'Items', 'Data', 'Classes']) //
        expectWorks(model, DbCmdEditMetaEntityDescription.values(entityId: id, newValue: 'text'));
      expectRejected(model, DbCmdEditMetaEntityDescription.values(entityId: 'Missing', newValue: 'text'));
    });
  });

  group('settings', () {
    test('every setting can be changed and undone', () {
      expectWorks(model, DbCmdEditProjectSettings.values(timezone: -3.5));
      expectWorks(model, DbCmdEditProjectSettings.values(saveDelay: 10));
      expectWorks(model, DbCmdEditProjectSettings.values(tooltipDelay: 1));
      expectWorks(model, DbCmdEditProjectSettings.values(autoGenerateEnumValues: false));
      expectWorks(model, DbCmdEditProjectSettings.values(appFilesPath: '../', appFilesPathExcludeRegex: ''));
      expectWorks(model, DbCmdEditProjectSettings.values(generators: [DbModelFactory.generator(GeneratorType.json), DbModelFactory.generator(GeneratorType.rust)]));
    });

    test('paths can be set for the first time, changed and reset', () {
      expectWorks(model, DbCmdEditProjectSettings.values(outputPath: 'out', historyPath: 'hist', authPath: 'auth.json')); // null -> value
      expect(model.settings.outputPath, 'out');
      expectWorks(model, DbCmdEditProjectSettings.values(outputPath: 'out2'));
      expectWorks(model, DbCmdEditProjectSettings.values(outputPath: '', historyPath: '', authPath: ''));
      expect(model.settings.outputPath, isNull);
    });

    test('invalid values are rejected', () {
      expectRejected(model, DbCmdEditProjectSettings.values(timezone: 0.3));
      expectRejected(model, DbCmdEditProjectSettings.values(saveDelay: 100));
      expectRejected(model, DbCmdEditProjectSettings.values(saveDelay: -1));
      expectRejected(model, DbCmdEditProjectSettings.values(tooltipDelay: 100));
      expectRejected(model, DbCmdEditProjectSettings.values(tooltipDelay: -1));
      expectRejected(model, DbCmdEditProjectSettings.values(appFilesPathExcludeRegex: '('));
      expectRejected(model, DbCmdEditProjectSettings.values(generators: [DbModelFactory.generator(GeneratorType.json)..fileName = 'a']));
      expectRejected(model, DbCmdEditProjectSettings.values(generators: [DbModelFactory.generator(GeneratorType.json)..fileExtension = '']));
    });
  });

  group('enum from files', () {
    late Directory folder;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('gceditor_commands_test');
      ProjectContext.projectFile = File('${folder.path}/project.json');
    });
    tearDown(() {
      ProjectContext.projectFile = null;
      folder.deleteSync(recursive: true);
    });

    DbCmdEditEnumFileSettings settings() => DbCmdEditEnumFileSettings.values(
        entityId: 'Kind', autoByFile: true, filePathRegex: r'(\w+)\.png', enumNameFromRegex: r'$1', pathValueFromRegex: r'$0');
    List<String> ids() => model.cache.getClass<ClassMetaEntityEnum>('Kind')!.values.map((e) => e.id).toList();

    test('settings and values', () {
      for (final name in ['b.png', 'a.png', 'Undefined.png', 'c.txt']) //
        File('${folder.path}/$name').createSync();
      expectWorks(model, settings());
      expectWorks(model, DbCmdGenerateEnumValuesFromFiles.values(entityId: 'Kind'));
      expect(ids().first, 'Undefined');
      expect(ids().toSet(), hasLength(4)); // the file "Undefined.png" does not conflict with the predefined value
      expect(ids(), containsAll(['a_', 'b_']));
    });

    test('values are kept if the files can not be scanned', () {
      expectWorks(model, settings());
      expectWorks(model, DbCmdEditProjectSettings.values(appFilesPath: './missing'));
      expectRejected(model, DbCmdGenerateEnumValuesFromFiles.values(entityId: 'Kind'));
      expect(ids(), ['Aa', 'Bb', 'Cc']);
    });

    test('invalid settings are rejected', () {
      expectRejected(model, DbCmdGenerateEnumValuesFromFiles.values(entityId: 'Item'));
      expectRejected(model, DbCmdGenerateEnumValuesFromFiles.values(entityId: 'Missing'));
      expectRejected(model, DbCmdEditEnumFileSettings.values(entityId: 'Missing', autoByFile: true));
      expectRejected(model, DbCmdEditEnumFileSettings.values(entityId: 'Kind', autoByFile: true)); // no regex
      expectRejected(model, DbCmdEditEnumFileSettings.values(entityId: 'Kind', autoByFile: true, filePathRegex: '(', enumNameFromRegex: r'$1'));
      expectRejected(model, DbCmdEditEnumFileSettings.values(entityId: 'Kind', autoByFile: true, filePathRegex: 'a', enumNameFromRegex: r'$1')); // no group
      expectRejected(model, DbCmdEditEnumFileSettings.values(entityId: 'Kind', filePathRegexExclude: '['));
    });
  });
}

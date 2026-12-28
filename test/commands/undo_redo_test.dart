import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_group.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db_cmd/base_db_cmd.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_copypaste.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_file_settings.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_description.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_project_settings.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_cell_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_row_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_fill_column.dart';
import 'package:gceditor/model/db_cmd/db_cmd_generate_enum_values_from_files.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_enum.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_meta_entity.dart';
import 'package:gceditor/model/db_cmd/db_cmd_resize_column.dart';
import 'package:gceditor/model/db_cmd/db_cmd_resize_inner_cell.dart';
import 'package:gceditor/model/db_network/data_table_column.dart';
import 'package:gceditor/model/project_context.dart';
import 'package:gceditor/model/state/db_model_factory.dart';

import 'command_test_utils.dart';

/// Every command type must be listed here: the switch is exhaustive on purpose, so a new type can not be added without a test.
/// Every command is applied to a fresh model, see [_buildModelWithLayout].
List<BaseDbCmd> _commandsOf(DbCmdType type, DbModel model) => switch (type) {
      DbCmdType.unknown => [],
      DbCmdType.addNewTable => [
          DbCmdAddNewTable.fromType(entityId: 'New', type: TableMetaType.$table, index: 2, parentId: 'Data'),
          DbCmdAddNewTable.fromType(entityId: 'New', type: TableMetaType.$group, index: null, parentId: null),
        ],
      DbCmdType.addNewClass => [
          DbCmdAddNewClass.fromType(entityId: 'New', type: ClassMetaType.$class, index: 3, parentId: 'Classes'),
          DbCmdAddNewClass.fromType(entityId: 'New', type: ClassMetaType.$enum, index: null, parentId: null),
        ],
      DbCmdType.addDataRow => [
          DbCmdAddDataRow.values(tableId: 'Items', rowId: 'New', index: 3),
          DbCmdAddDataRow.values(tableId: 'Others', rowId: 'New', index: 0, tableRowValues: rowOf('New', [simple(1), simple('a'), simple('b')])),
        ],
      DbCmdType.addEnumValue => [DbCmdAddEnumValue.values(entityId: 'Kind', index: 1, value: 'New', description: 'text')],
      DbCmdType.addClassField => [
          for (final classId in ['INamed', 'Base', 'Item', 'Weapon', 'Loot']) //
            DbCmdAddClassField.values(entityId: classId, index: 0, field: field('extra', ClassFieldType.float, defaultValue: '1.5')),
        ],
      DbCmdType.addClassInterface => [
          DbCmdAddClassInterface.values(entityId: 'Base', index: 0, interfaceId: 'IRare'),
          DbCmdAddClassInterface.values(entityId: 'Weapon', index: 0, interfaceId: null),
        ],
      DbCmdType.deleteClass => [DbCmdDeleteClass.values(entityId: 'Unused'), DbCmdDeleteClass.values(entityId: 'EmptyFolder')],
      DbCmdType.deleteTable => [DbCmdDeleteTable.values(entityId: 'Items'), DbCmdDeleteTable.values(entityId: 'Empty')],
      DbCmdType.deleteEnumValue => [DbCmdDeleteEnumValue.values(entityId: 'Kind', valueId: 'Bb')],
      DbCmdType.deleteClassField => [
          for (final (classId, fieldId) in [('INamed', 'title'), ('Base', 'level'), ('Item', 'loot'), ('Item', 'prices'), ('Weapon', 'damage'), ('Loot', 'kind')])
            DbCmdDeleteClassField.values(entityId: classId, fieldId: fieldId),
        ],
      DbCmdType.deleteClassInterface => [DbCmdDeleteClassInterface.values(entityId: 'Base', index: 0)],
      DbCmdType.deleteDataRow => [DbCmdDeleteDataRow.values(tableId: 'Items', rowId: 'Scroll')],
      DbCmdType.editMetaEntityId => [
          for (final id in ['Item', 'Loot', 'Kind', 'INamed', 'Items', 'Data']) DbCmdEditMetaEntityId.values(entityId: id, newValue: 'New'),
        ],
      DbCmdType.editMetaEntityDescription => [DbCmdEditMetaEntityDescription.values(entityId: 'Item', newValue: 'text')],
      DbCmdType.editEnumValue => [
          DbCmdEditEnumValue.values(entityId: 'Kind', valueId: 'Aa', newId: 'New', newDescription: 'text'),
          DbCmdEditEnumValue.values(entityId: 'Kind', newWidthRatio: 150),
        ],
      DbCmdType.editClassField => [
          DbCmdEditClassField.values(entityId: 'Weapon', fieldId: 'damage', newId: 'power'),
          DbCmdEditClassField.values(entityId: 'Item', fieldId: 'loot', newId: 'drop'),
          DbCmdEditClassField.values(entityId: 'Loot', fieldId: 'amount', newId: 'count', newType: typeOf(ClassFieldType.string)),
          DbCmdEditClassField.values(entityId: 'Item', fieldId: 'loot', newType: typeOf(ClassFieldType.int), newDefaultValue: '5'),
          DbCmdEditClassField.values(
              entityId: 'Item', fieldId: 'kind', newDescription: 'text', newDefaultValue: 'Bb', newIsUniqueValue: true, newToExportValue: false),
        ],
      DbCmdType.editClassInterface => [
          DbCmdEditClassInterface.values(entityId: 'Base', index: 0, interfaceId: 'IRare'),
          DbCmdEditClassInterface.values(entityId: 'Base', index: 0, interfaceId: null),
        ],
      DbCmdType.editClass => [
          DbCmdEditClass.values(entityId: 'Item', editParentClassId: true, parentClassId: null),
          DbCmdEditClass.values(entityId: 'Other', classType: ClassType.valueType, exportList: true),
        ],
      DbCmdType.editTable => [
          DbCmdEditTable.values(entityId: 'Empty', classId: 'Item'),
          DbCmdEditTable.values(entityId: 'Weapons', classId: 'Other'),
          DbCmdEditTable.values(entityId: 'Items', exportList: true, rowHeightMultiplier: 3),
        ],
      DbCmdType.editTableRowId => [DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Potion', newId: 'New')],
      DbCmdType.editTableCellValue => [
          DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'prices', rowId: 'Potion', value: dictionaryOf({'Cc': 9})),
          DbCmdEditTableCellValue.values(tableId: 'Items', fieldId: 'loot', rowId: 'Potion', value: inlineOf([])),
        ],
      DbCmdType.editProjectSettings => [
          DbCmdEditProjectSettings.values(
            timezone: 3,
            saveDelay: 5,
            tooltipDelay: 1,
            autoGenerateEnumValues: false,
            outputPath: 'out',
            historyPath: 'hist',
            authPath: 'auth',
            appFilesPath: '../',
            appFilesPathExcludeRegex: 'abc',
            generators: [DbModelFactory.generator(GeneratorType.java)],
          ),
        ],
      DbCmdType.reorderMetaEntity => [
          DbCmdReorderMetaEntity.values(entityId: 'Weapon', parentId: 'Classes', index: 0),
          DbCmdReorderMetaEntity.values(entityId: 'Loot', parentId: 'Classes', index: 4),
          DbCmdReorderMetaEntity.values(entityId: 'Items', parentId: null, index: 1),
        ],
      DbCmdType.reorderEnum => [
          DbCmdReorderEnum.values(entityId: 'Kind', indexFrom: 0, indexTo: 3),
          DbCmdReorderEnum.values(entityId: 'Kind', indexFrom: 2, indexTo: 0),
        ],
      DbCmdType.reorderClassField => [
          DbCmdReorderClassField.values(entityId: 'Item', fieldIndex: 2, indexDelta: -2),
          DbCmdReorderClassField.values(entityId: 'Loot', fieldIndex: 0, indexDelta: 1),
        ],
      DbCmdType.reorderClassInterface => [
          DbCmdReorderClassInterface.values(entityId: 'Other', indexFrom: 0, indexTo: 2),
          DbCmdReorderClassInterface.values(entityId: 'Other', indexFrom: 1, indexTo: 0),
        ],
      DbCmdType.reorderDataRow => [
          DbCmdReorderDataRow.values(tableId: 'Items', indexFrom: 0, indexTo: 3),
          DbCmdReorderDataRow.values(tableId: 'Items', indexFrom: 2, indexTo: 0),
        ],
      DbCmdType.resizeColumn => [
          DbCmdResizeColumn.values(tableId: 'Weapons', fieldId: 'damage', width: 222, oldWidth: 150),
          DbCmdResizeColumn.values(tableId: 'Weapons', toResizeIds: true, width: 333, oldWidth: 250),
        ],
      DbCmdType.resizeInnerCell => [DbCmdResizeInnerCell.values(tableId: 'Items', fieldId: 'loot', flexes: [0.8, 0.2], oldFlexes: [0.25, 0.75])],
      DbCmdType.copypaste => [
          for (final (from, to, fromIndices, toIndices, cut, replace, delete) in <(String, String?, List<int>, List<int>?, bool?, bool?, bool?)>[
            ('Items', null, [0, 2], null, null, null, true),
            ('Items', 'Items', [0, 1], [3, 4], null, null, null),
            ('Items', 'Weapons', [1, 2], [0, 1], true, null, null),
            ('Weapons', 'Items', [0], [1], null, true, null),
            ('Weapons', 'Items', [1], [2], true, true, null),
          ])
            DbCmdCopyPaste.values(
                    fromTableId: from, toTableId: to, fromIndices: fromIndices, toIndices: toIndices, cut: cut, replace: replace, delete: delete)
                .prepareCommand(model),
        ],
      DbCmdType.fillColumn => [
          DbCmdFillColumn.values(dataColumnsByTable: {
            'Items': [
              DataTableColumn.data('tags', [
                listOf(['a']),
                listOf([]),
                listOf(['b', 'c'])
              ])
            ],
            'Weapons': [
              DataTableColumn.data('level', [simple(1), simple(2)])
            ],
          }),
        ],
      DbCmdType.editEnumFileSettings => [
          DbCmdEditEnumFileSettings.values(
            entityId: 'Kind',
            autoByFile: true,
            filePathRegex: r'(\w+)\.png',
            filePathRegexExclude: 'a',
            fileContentRegexInclude: 'b',
            fileContentRegexExclude: 'c',
            enumNameFromRegex: r'$1',
            pathValueFromRegex: r'$0',
          ),
        ],
      DbCmdType.generateEnumValuesFromFiles => [DbCmdGenerateEnumValuesFromFiles.values(entityId: 'Kind')],
    };

/// Non-default sizes of all columns, otherwise the commands that lose them would not be noticed.
DbModel _buildModelWithLayout() {
  final model = buildModel();
  final items = model.cache.getTable<TableMetaEntity>('Items')!;
  items.columWidth = {'title': 110, 'level': 120, 'loot': 130};
  items.columnInnerCellFlex = {
    'loot': [0.25, 0.75]
  };
  final weapons = model.cache.getTable<TableMetaEntity>('Weapons')!;
  weapons.columWidth = {'damage': 150};
  weapons.idsColumnWidth = 250;
  model.cache.getClass<ClassMetaEntity>('Other')!.interfaces = [null, 'IRare'];
  for (final row in model.cache.getTable<TableMetaEntity>('Others')!.rows) //
    row.values.insert(0, simple(3));
  model.classes.addAll([
    ClassMetaEntity()
      ..id = 'Unused'
      ..fields = [field('abc', ClassFieldType.int)],
    ClassMetaGroup()..id = 'EmptyFolder',
  ]);
  final entity = model.cache.getClass<ClassMetaEntityEnum>('Kind')!;
  entity.filePathRegex = r'(\w+)\.txt';
  entity.enumNameFromRegex = r'$1';
  model.cache.invalidate();
  return model;
}

void main() {
  late Directory folder;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('gceditor_undo_test');
    ProjectContext.projectFile = File('${folder.path}/project.json');
    for (final name in ['one', 'two']) //
      File('${folder.path}/$name.txt').createSync();
  });
  tearDown(() {
    ProjectContext.projectFile = null;
    folder.deleteSync(recursive: true);
  });

  group('Execute, undo and redo of', () {
    for (final type in DbCmdType.values.where((e) => e != DbCmdType.unknown)) {
      test(type.name, () {
        final count = _commandsOf(type, _buildModelWithLayout()).length;
        expect(count, greaterThan(0));
        for (var i = 0; i < count; i++) {
          final model = _buildModelWithLayout();
          checkIntegrity(model);
          final command = _commandsOf(type, model)[i];
          expect(command.$type, type);
          final before = toNormalizedText(model, withLayout: true);
          // known limitation: proportions of the inner columns are not restored when a column of an inline class is deleted
          final isLayoutLost = command is DbCmdDeleteClassField && command.entityId == 'Loot';
          expectWorks(model, command, withLayout: !isLayoutLost);
          expect(toNormalizedText(model, withLayout: true), isNot(before), reason: 'variant $i does not change anything');
        }
      });
    }
  });
}

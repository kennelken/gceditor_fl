import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/enum_value.dart';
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
import 'package:gceditor/model/state/db_model_extensions.dart';

import 'command_test_utils.dart';

/// Creates random commands. Many of them are invalid on purpose.
class _CommandGenerator {
  final Random random;
  final DbModel model;
  var _nextId = 0;

  _CommandGenerator(this.random, this.model);

  T pick<T>(List<T> list) => list[random.nextInt(list.length)];
  int index(int length) => random.nextInt(length + 2) - (random.nextInt(10) == 0 ? 1 : 0);
  /// Sometimes returns an invalid id or an id of another item. Ids of rows and enum values are not used, because cells may contain
  /// such texts as invalid references, and renaming to this id would make them valid.
  String newId() => random.nextInt(8) == 0 ? pick(['Item', 'level', 'title', '1']) : 'id_${_nextId++}';

  // a row can be added with an invalid id or an id of a class, but can not be renamed back to it, so it is not possible to undo such renaming
  String newRowId() {
    final id = newId();
    return model.cache.getEntity(id) == null && DbModelUtils.validateId(id) ? id : 'row_${_nextId++}';
  }

  String newEntityId() {
    final id = newId();
    return model.cache.getTableRow(id) == null ? id : 'entity_${_nextId++}';
  }

  String get classId => model.cache.allClasses.isEmpty ? 'missing' : pick(model.cache.allClasses).id;
  String get enumId => model.cache.allEnums.isEmpty ? 'missing' : pick(model.cache.allEnums).id;
  String get anyId => pick([...model.cache.allClassesMetas.map((e) => e.id), ...model.cache.allTablesMetas.map((e) => e.id)]);
  String? get groupId => random.nextInt(3) == 0
      ? null
      : pick([...model.cache.allClassesMetas, ...model.cache.allTablesMetas].whereType<IMetaGroup>().map((e) => (e as IIdentifiable).id).toList());

  ClassFieldDescriptionDataInfo simpleType() {
    final type = pick(ClassFieldType.values.where((e) => e != ClassFieldType.undefined && e.isSimple()).toList());
    return typeOf(type, type == ClassFieldType.reference ? pick([classId, enumId]) : null);
  }

  ClassMetaFieldDescription newField() {
    final type = pick(ClassFieldType.values.where((e) => e != ClassFieldType.undefined).toList());
    return field(
      newId(),
      type,
      classId: type == ClassFieldType.reference ? pick([classId, enumId]) : null,
      key: type.hasKeyType() ? simpleType() : null,
      value: type.hasMultiValueType() ? typeOf(ClassFieldType.reference, classId) : (type.hasValueType() ? simpleType() : null),
    );
  }

  dynamic simpleValue(ClassFieldType type) => switch (type) {
        ClassFieldType.bool => random.nextInt(2),
        ClassFieldType.int || ClassFieldType.long => random.nextInt(1000) - 500,
        ClassFieldType.float || ClassFieldType.double => random.nextInt(1000) / 8,
        ClassFieldType.string || ClassFieldType.text => pick(['', 'text', '12', '1.5', 'NaN', '99999999999', 'Aa', 'multi\nline']),
        ClassFieldType.reference => pick(['', 'Aa', 'Bb', 'Potion', 'Sword']),
        _ => DbModelUtils.getDefaultValue(type).simpleValue,
      };

  DataTableCellValue cellValue(ClassMetaFieldDescription field) {
    final count = random.nextInt(3);
    final valueType = field.valueTypeInfo;
    return switch (field.typeInfo.type) {
      ClassFieldType.list || ClassFieldType.set => listOf(List.generate(count, (_) => simpleValue(valueType!.type))),
      ClassFieldType.dictionary =>
        dictionaryOf({for (var i = 0; i < count; i++) simpleValue(field.keyTypeInfo!.type): simpleValue(valueType!.type)}),
      ClassFieldType.listInline => inlineOf(List.generate(
          count, (_) => DbModelUtils.getListInlineColumns(model, valueType!)!.map((e) => simpleValue(e.typeInfo.type)).toList())),
      _ => simple(simpleValue(field.typeInfo.type)),
    };
  }

  BaseDbCmd next() {
    final entity = model.cache.getClass<ClassMetaEntity>(classId) ?? (ClassMetaEntity()..id = 'missing');
    final entityId = entity.id;
    final ownFields = entity.fields;
    final fieldId = ownFields.isEmpty ? 'missing' : pick(ownFields).id;
    final table = model.cache.allDataTables.isEmpty ? (TableMetaEntity()..id = 'missing') : pick(model.cache.allDataTables);
    final rowId = table.rows.isEmpty ? 'missing' : pick(table.rows).id;
    final tableFields = model.cache.getAllFieldsByClassId(table.classId) ?? [];
    final enumEntity = model.cache.allEnums.isEmpty ? (ClassMetaEntityEnum()..id = 'missing') : pick(model.cache.allEnums);
    final enumValue = enumEntity.values.isEmpty ? 'missing' : pick(enumEntity.values).id;

    switch (random.nextInt(32)) {
      case 0:
        return DbCmdAddNewClass.fromType(
            entityId: newEntityId(), type: pick([ClassMetaType.$class, ClassMetaType.$enum, ClassMetaType.$group]), index: index(3), parentId: groupId);
      case 1:
        return DbCmdAddNewTable.fromType(entityId: newEntityId(), type: pick([TableMetaType.$table, TableMetaType.$group]), index: index(3), parentId: groupId);
      case 2:
        return DbCmdDeleteClass.values(entityId: anyId);
      case 3:
        return DbCmdDeleteTable.values(entityId: anyId);
      case 4:
      case 5:
      case 6:
        // the application adds an int field and changes its type later
        return DbCmdAddClassField.values(entityId: entityId, index: index(ownFields.length), field: newField()..typeInfo = typeOf(ClassFieldType.int));
      case 7:
        return DbCmdDeleteClassField.values(entityId: entityId, fieldId: fieldId);
      case 8:
      case 9:
      case 10:
        final type = newField();
        return DbCmdEditClassField.values(
          entityId: entityId,
          fieldId: fieldId,
          newId: random.nextInt(4) == 0 ? newId() : null,
          newType: type.typeInfo,
          newKeyType: type.keyTypeInfo,
          newValueType: type.valueTypeInfo,
          newDefaultValue: random.nextInt(4) == 0 ? null : '',
        );
      case 11:
        return DbCmdEditClassField.values(entityId: entityId, fieldId: fieldId, newId: newId());
      case 12:
        return DbCmdReorderClassField.values(entityId: entityId, fieldIndex: index(ownFields.length), indexDelta: random.nextInt(5) - 2);
      case 13:
      case 14:
        return DbCmdEditClass.values(entityId: entityId, editParentClassId: true, parentClassId: random.nextInt(3) == 0 ? null : classId);
      case 15:
        return DbCmdEditClass.values(entityId: entityId, classType: pick([ClassType.referenceType, ClassType.valueType, ClassType.interface]));
      case 16:
        return DbCmdAddClassInterface.values(entityId: entityId, index: index(entity.interfaces.length), interfaceId: pick([classId, 'INamed', 'IRare', null]));
      case 17:
        return DbCmdEditClassInterface.values(entityId: entityId, index: index(entity.interfaces.length), interfaceId: pick([classId, 'INamed', 'IRare', null]));
      case 18:
        return pick<BaseDbCmd>([
          DbCmdDeleteClassInterface.values(entityId: entityId, index: index(entity.interfaces.length)),
          DbCmdReorderClassInterface.values(entityId: entityId, indexFrom: index(1), indexTo: index(2)),
        ]);
      case 19:
        return DbCmdEditTable.values(entityId: table.id, classId: classId);
      case 20:
      case 21:
        return DbCmdAddDataRow.values(tableId: table.id, rowId: newRowId(), index: index(table.rows.length));
      case 22:
        return DbCmdDeleteDataRow.values(tableId: table.id, rowId: rowId);
      case 23:
        return DbCmdReorderDataRow.values(tableId: table.id, indexFrom: index(table.rows.length), indexTo: index(table.rows.length));
      case 24:
        return DbCmdEditTableRowId.values(tableId: table.id, oldId: rowId, newId: newRowId());
      case 25:
        if (tableFields.isEmpty) //
          return DbCmdEditTableCellValue.values(tableId: table.id, fieldId: 'missing', rowId: rowId, value: simple(1));
        final field = pick(tableFields);
        return DbCmdEditTableCellValue.values(tableId: table.id, fieldId: field.id, rowId: rowId, value: cellValue(field));
      case 26:
        return pick<BaseDbCmd>([
          DbCmdAddEnumValue.values(entityId: enumEntity.id, index: index(enumEntity.values.length), value: newId()),
          DbCmdDeleteEnumValue.values(entityId: enumEntity.id, valueId: enumValue),
          DbCmdEditEnumValue.values(entityId: enumEntity.id, valueId: enumValue, newId: newId()),
          DbCmdReorderEnum.values(
              entityId: enumEntity.id, indexFrom: index(enumEntity.values.length), indexTo: index(enumEntity.values.length)),
        ]);
      case 27:
        return DbCmdEditMetaEntityId.values(entityId: anyId, newValue: newEntityId());
      case 28:
        return DbCmdReorderMetaEntity.values(entityId: anyId, parentId: groupId, index: index(3));
      case 29:
        return pick<BaseDbCmd>([
          DbCmdEditMetaEntityDescription.values(entityId: anyId, newValue: pick(['', 'text', 'multi\nline'])),
          DbCmdEditProjectSettings.values(
            timezone: random.nextInt(24) / 2,
            saveDelay: random.nextInt(80).toDouble(),
            outputPath: pick([null, '', 'out']),
            historyPath: pick([null, '', 'hist']),
          ),
          DbCmdEditEnumFileSettings.values(
              entityId: enumEntity.id, autoByFile: random.nextBool(), filePathRegex: pick([null, '', r'(\w+)\.png', '(']), enumNameFromRegex: pick([null, r'$1'])),
          DbCmdGenerateEnumValuesFromFiles.values(entityId: enumEntity.id, newValues: [EnumValue()..id = 'id_${_nextId++}', ...enumEntity.values]),
        ]);
      case 30:
        if (tableFields.isEmpty) //
          return DbCmdResizeColumn.values(tableId: table.id, toResizeIds: true, width: 50.0 + random.nextInt(300), oldWidth: 200);
        final field = pick(tableFields);
        final innerCells = DbModelUtils.getInnerCellsCount(model, field) ?? 1;
        return pick<BaseDbCmd>([
          DbCmdFillColumn.values(dataColumnsByTable: {
            table.id: [
              DataTableColumn.data(field.id, List.generate(max(0, table.rows.length - random.nextInt(8) ~/ 7), (_) => cellValue(field)))
            ]
          }),
          DbCmdResizeColumn.values(
              tableId: table.id, fieldId: field.id, width: 50.0 + random.nextInt(300), oldWidth: DbModelUtils.getTableColumnWidth(table, field)),
          DbCmdResizeInnerCell.values(
              tableId: table.id,
              fieldId: field.id,
              flexes: List.filled(max(1, innerCells), 1 / max(1, innerCells)),
              oldFlexes: List.filled(max(1, innerCells), 1 / max(1, innerCells))),
        ]);
      default:
        final toTable = pick([table, ...model.cache.allDataTables]);
        final mode = random.nextInt(5);
        final rows = List.generate(table.rows.length, (i) => i)..shuffle(random);
        final from = rows.take(1 + random.nextInt(3)).toList();
        final targetRows = List.generate(toTable.rows.length, (i) => i)..shuffle(random);
        final start = random.nextInt(toTable.rows.length + 1);
        return DbCmdCopyPaste.values(
          fromTableId: table.id,
          toTableId: mode == 0 ? null : toTable.id,
          fromIndices: from,
          toIndices: mode == 0 ? null : (mode >= 3 ? targetRows.take(from.length).toList() : List.generate(from.length, (i) => start + i)),
          delete: mode == 0 ? true : null,
          cut: mode == 1 || mode == 3 ? true : null,
          replace: mode >= 3 ? true : null,
        ).prepareCommand(model);
    }
  }
}

/// Moving an item right after itself does not change anything, so there is nothing to undo.
bool _isEmptyMove(BaseDbCmd command) => switch (command) {
      DbCmdReorderDataRow(:final indexFrom, :final indexTo) ||
      DbCmdReorderEnum(:final indexFrom, :final indexTo) ||
      DbCmdReorderClassInterface(:final indexFrom, :final indexTo) =>
        indexTo == indexFrom + 1,
      _ => false,
    };

void main() {
  /// References to deleted entities are allowed, but the commands must never corrupt the structure of the model.
  /// To reproduce a failure set the reported seed in this list.
  final seeds = List.generate(40, (i) => i);

  test('Random sequences of commands keep the model consistent and can be undone', () {
    final executed = <String, int>{};

    for (final seed in seeds) {
      final model = buildModel();
      // Known limitation: default values are stored as text and are not updated when an inline class or an enum is modified.
      // An outdated default value is rejected by the validation, so undo of some commands is not possible then.
      for (final entity in model.cache.allClasses) {
        for (final field in entity.fields) //
          field.defaultValue = '';
      }
      model.cache.invalidate();
      final generator = _CommandGenerator(Random(seed), model);
      final commands = <BaseDbCmd>[];
      final undoCommands = <BaseDbCmd>[];
      final states = <String>[];
      final log = <String>[];
      String describe() => 'seed $seed:\n${log.skip(max(0, log.length - 12)).join('\n')}';

      for (var step = 0; step < 60; step++) {
        final command = transfer(generator.next());
        if (_isEmptyMove(command)) //
          continue;
        log.add(jsonEncode(command.toJson()..remove('id')));

        var isValid = false;
        try {
          isValid = command.validate(model).success;
        } catch (_) {}

        if (!isValid) {
          final before = toText(model);
          expect(command.execute(model).success, isFalse, reason: describe());
          expectSameText(toText(model), before, 'a rejected command has modified the model, ${describe()}');
          log.removeLast();
          continue;
        }

        states.add(toNormalizedText(model));
        commands.add(transfer(command));
        undoCommands.add(transfer(command.createUndoCmd(model)));
        final result = command.execute(model);
        expect(result.success, isTrue, reason: '${result.error}\n${describe()}');
        checkIntegrity(model, reason: describe());
        executed.update(command.$type!.name, (value) => value + 1, ifAbsent: () => 1);
      }

      states.add(toNormalizedText(model));

      // walk through the history like a user who presses undo and redo
      var position = commands.length;
      void step(bool redo) {
        final index = redo ? position : position - 1;
        position += redo ? 1 : -1;
        final name = '${redo ? 'redo' : 'undo'} of ${index + 1} of ${commands.length}, seed $seed: ${log[index]}';
        final result = transfer(redo ? commands[index] : undoCommands[index]).execute(model);
        expect(result.success, isTrue, reason: '$name: ${result.error}');
        checkIntegrity(model, reason: name);
        expectSameText(toNormalizedText(model), states[position], '$name gives a wrong state');
      }

      while (position > 0) //
        step(false);
      while (position < commands.length) //
        step(true);
      final random = Random(seed);
      for (var i = 0; i < 40 && commands.isNotEmpty; i++) //
        step(position == 0 || (position < commands.length && random.nextInt(3) == 0));
    }

    // the generator is useful only if it produces valid commands of (almost) every type
    expect(executed.length, greaterThanOrEqualTo(31), reason: 'types of the executed commands: $executed');
  });
}

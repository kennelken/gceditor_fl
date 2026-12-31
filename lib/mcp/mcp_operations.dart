import 'dart:convert';

import 'package:gceditor/mcp/mcp_error.dart';
import 'package:gceditor/mcp/mcp_project.dart';
import 'package:gceditor/mcp/mcp_schemas.dart';
import 'package:gceditor/mcp/mcp_types.dart';
import 'package:gceditor/mcp/mcp_values.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/class_meta_group.dart';
import 'package:gceditor/model/db/data_table_row.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/generator_csharp.dart';
import 'package:gceditor/model/db/generator_gdscript.dart';
import 'package:gceditor/model/db/generator_json.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db/table_meta_group.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_file_settings.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_description.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_meta_entity_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_project_settings.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_cell_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_row_id.dart';
import 'package:gceditor/model/db_cmd/db_cmd_generate_enum_values_from_files.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_data_row.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_meta_entity.dart';
import 'package:gceditor/model/db_network/data_table_column.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:gceditor/model/state/db_model_factory.dart';

/// Translates the arguments of the tools into the commands of the application.
extension McpOperations on McpProject {
  // ---- classes

  void createClass(JsonMap args) {
    final id = args['id'] as String;
    final parentId = _emptyToNull(args['parent']);
    final classType = ClassType.values.byName(args['class_type'] as String? ?? ClassType.referenceType.name);
    if (parentId != null && classType != ClassType.referenceType) //
      throw McpError('Class "$id": "${classType.name}" can not have a parent class');

    final entity = ClassMetaEntity()
      ..id = id
      ..description = args['description'] as String? ?? ''
      ..classType = classType
      ..exportList = args['export_list'] as bool?;
    final groupId = _emptyToNull(args['group']);
    execute(DbCmdAddNewClass.values(classMeta: entity, parentId: groupId, index: _classGroupSize(groupId)), structural: true);

    if (parentId != null) //
      _setParent(id, parentId);
    _setInterfaces(id, _strings(args['interfaces']));
    addFields(id, _maps(args['fields']));
  }

  void updateClass(JsonMap args) {
    final id = args['id'] as String;
    final entity = getClass(id);
    final classType = args['class_type'] == null ? null : ClassType.values.byName(args['class_type'] as String);

    // drop the parent first and set it last, because it is only allowed for some class types
    if (args.containsKey('parent') && _emptyToNull(args['parent']) == null && entity.parent != null) //
      _setParent(id, null);
    if (classType != null && classType != entity.classType || args['export_list'] != null)
      execute(DbCmdEditClass.values(entityId: id, classType: classType, exportList: args['export_list'] as bool?), structural: true);
    if (args['interfaces'] != null) //
      _setInterfaces(id, _strings(args['interfaces']));
    if (_emptyToNull(args['parent']) case final parentId? when parentId != getClass(id).parent) //
      _setParent(id, parentId);
  }

  void _setParent(String id, String? parentId) {
    if (parentId == id) //
      throw McpError('Class "$id" can not be a parent of itself');
    if (parentId != null && getClass(id).classType != ClassType.referenceType) //
      throw McpError('Class "$id": "${getClass(id).classType.name}" can not have a parent class');
    execute(DbCmdEditClass.values(entityId: id, editParentClassId: true, parentClassId: parentId), structural: true);
  }

  void _setInterfaces(String id, List<String> interfaces) {
    for (var i = getClass(id).interfaces.length - 1; i >= 0; i--) {
      if (!interfaces.contains(getClass(id).interfaces[i])) //
        execute(DbCmdDeleteClassInterface.values(entityId: id, index: i), structural: true);
    }
    for (final interfaceId in interfaces) {
      final entity = getClass(id);
      if (entity.interfaces.contains(interfaceId)) //
        continue;
      if (model.cache.getImplementingClasses(entity).contains(getClass(interfaceId))) //
        throw McpError('Class "$id" can not implement "$interfaceId", because "$interfaceId" is derived from "$id"');
      execute(DbCmdAddClassInterface.values(entityId: id, index: entity.interfaces.length, interfaceId: interfaceId), structural: true);
    }
  }

  void addFields(String classId, List<JsonMap> fields, {int? index}) {
    for (var i = 0; i < fields.length; i++) {
      final args = fields[i];
      final type = McpTypes.parse(model, args['type'] as String);
      final field = ClassMetaFieldDescription()
        ..id = args['id'] as String
        ..description = args['description'] as String? ?? ''
        ..typeInfo = type.type
        ..keyTypeInfo = type.key
        ..valueTypeInfo = type.value
        ..isUniqueValue = args['unique'] as bool? ?? false
        ..toExport = args['export'] as bool? ?? true;
      if (type.type.type.hasMultiValueType()) //
        _checkInlineClass(type.value!.classId!);
      field.defaultValue = McpValues.toDefaultValue(model, field, args['default']);

      execute(
        DbCmdAddClassField.values(entityId: classId, index: index == null ? getClass(classId).fields.length : index + i, field: field),
        structural: true,
      );

      // the command above does not validate the type, so rely on the validation of the edit command
      final validation = DbCmdEditClassField.values(
        entityId: classId,
        fieldId: field.id,
        newType: type.type,
        newKeyType: type.key,
        newValueType: type.value,
        newDefaultValue: field.defaultValue,
      ).validate(model);
      if (!validation.success) //
        throw McpError('$classId.${field.id}: ${validation.error}');
    }
  }

  void _checkInlineClass(String classId) {
    final entity = getClass(classId);
    if (entity.parent != null || entity.interfaces.isNotEmpty || entity.classType == ClassType.interface) //
      throw McpError('Class "$classId" can not be used in listInline: it must not be an interface or have a parent or interfaces');
    if (entity.fields.isEmpty) //
      throw McpError('Class "$classId" can not be used in listInline: it has no fields');
    final complexField = entity.fields.where((e) => !e.typeInfo.type.isSimple()).firstOrNull;
    if (complexField != null) //
      throw McpError('Class "$classId" can not be used in listInline: field "${complexField.id}" has type "${McpTypes.format(complexField)}"');
  }

  void updateField(JsonMap args) {
    final classId = args['class_id'] as String;
    final fieldId = args['id'] as String;
    final entity = getClass(classId);
    final field = entity.fields.where((e) => e.id == fieldId).firstOrNull;
    if (field == null) {
      final inherited = model.cache.getField(fieldId, entity);
      throw McpError(inherited == null
          ? 'Class "$classId" does not have field "$fieldId". Fields: ${entity.fields.map((e) => e.id).join(', ')}'
          : 'Field "$fieldId" is declared in "${model.cache.getFieldOwner(inherited)!.id}", update it there');
    }

    final type = args['type'] == null ? null : McpTypes.parse(model, args['type'] as String);
    if (type != null && type.type.type.hasMultiValueType()) //
      _checkInlineClass(type.value!.classId!);
    final newField = ClassMetaFieldDescription()
      ..id = fieldId
      ..typeInfo = type?.type ?? field.typeInfo
      ..keyTypeInfo = type == null ? field.keyTypeInfo : type.key
      ..valueTypeInfo = type == null ? field.valueTypeInfo : type.value;

    String? defaultValue;
    Map<String, List<DataTableColumn>>? valuesByTable;
    if (args.containsKey('default')) {
      defaultValue = McpValues.toDefaultValue(model, newField, args['default']);
      // the command resets the existing listInline cells to the new default
      if (type == null && field.typeInfo.type.hasMultiValueType()) {
        valuesByTable = {
          for (final table in DbModelUtils.getAllTablesUsingClass(model, entity))
            table.id: DbModelUtils.getDataColumns(model, table, columnsIds: [fieldId])
        };
      }
    } else if (type != null && DbModelUtils.parseDefaultValueByField(model, newField, field.defaultValue, silent: true) == null) {
      defaultValue = ''; // the current default does not fit the new type
    }

    execute(
      DbCmdEditClassField.values(
        entityId: classId,
        fieldId: fieldId,
        newId: _changed(args['new_id'], fieldId),
        newDescription: args['description'] as String?,
        newIsUniqueValue: args['unique'] as bool?,
        newToExportValue: args['export'] as bool?,
        newType: type?.type,
        newKeyType: type?.key,
        newValueType: type?.value,
        newDefaultValue: defaultValue,
        valuesByTable: valuesByTable,
      ),
      structural: true,
    );

    if (args['index'] case final int index) {
      final fields = getClass(classId).fields;
      if (index >= fields.length) //
        throw McpError('Invalid index $index: class "$classId" has ${fields.length} own fields');
      final currentIndex = fields.indexWhere((e) => e.id == (args['new_id'] ?? fieldId));
      if (index != currentIndex)
        execute(DbCmdReorderClassField.values(entityId: classId, fieldIndex: currentIndex, indexDelta: index - currentIndex), structural: true);
    }
  }

  void deleteFields(String classId, List<String> fieldIds) {
    for (final fieldId in fieldIds) {
      if (!getClass(classId).fields.any((e) => e.id == fieldId)) //
        throw McpError('Class "$classId" does not declare field "$fieldId". Fields: ${getClass(classId).fields.map((e) => e.id).join(', ')}');
      execute(DbCmdDeleteClassField.values(entityId: classId, fieldId: fieldId), structural: true);
    }
  }

  // ---- enums

  void createEnum(JsonMap args) {
    final id = args['id'] as String;
    final entity = ClassMetaEntityEnum()
      ..id = id
      ..description = args['description'] as String? ?? '';
    final groupId = _emptyToNull(args['group']);
    execute(DbCmdAddNewClass.values(classMeta: entity, parentId: groupId, index: _classGroupSize(groupId)), structural: true);
    _addEnumValues(id, _maps(args['values']));
    _setEnumFiles(id, args['from_files'] as Map?);
  }

  void updateEnum(JsonMap args) {
    final id = args['id'] as String;
    getEnum(id);
    for (final valueId in _strings(args['delete_values'])) //
      execute(DbCmdDeleteEnumValue.values(entityId: id, valueId: valueId));
    for (final value in _maps(args['update_values'])) {
      execute(DbCmdEditEnumValue.values(
        entityId: id,
        valueId: value['id'] as String,
        newId: _changed(value['new_id'], value['id'] as String),
        newDescription: value['description'] as String?,
      ));
    }
    _addEnumValues(id, _maps(args['add_values']));
    _setEnumFiles(id, args['from_files'] as Map?);
    if (args['rescan'] == true && args['from_files'] == null) {
      if (!getEnum(id).autoByFile) //
        throw McpError('Enum "$id" is not filled from files. Set from_files first');
      scanEnum(id);
    }
  }

  void _addEnumValues(String id, List<JsonMap> values) {
    for (final value in values) {
      execute(DbCmdAddEnumValue.values(
        entityId: id,
        index: getEnum(id).values.length,
        value: value['id'] as String,
        description: value['description'] as String?,
      ));
    }
  }

  void _setEnumFiles(String id, Map? args) {
    if (args == null) //
      return;
    final enabled = args['enabled'] as bool? ?? true;
    execute(DbCmdEditEnumFileSettings.values(
      entityId: id,
      autoByFile: enabled,
      filePathRegex: args['path_regex'] as String?,
      filePathRegexExclude: args['exclude_path_regex'] as String?,
      fileContentRegexInclude: args['include_content_regex'] as String?,
      fileContentRegexExclude: args['exclude_content_regex'] as String?,
      enumNameFromRegex: args['name_template'] as String?,
      pathValueFromRegex: args['path_template'] as String?,
    ));
    if (enabled) //
      scanEnum(id);
  }

  void scanEnum(String id) => execute(DbCmdGenerateEnumValuesFromFiles.values(entityId: id, silent: true), structural: true);

  // ---- tables

  void createTable(JsonMap args) {
    final id = args['id'] as String;
    final tableClass = getClass(args['class_id'] as String);
    if (tableClass.classType == ClassType.interface) //
      throw McpError('A table can not hold rows of interface "${tableClass.id}"');

    final entity = TableMetaEntity()
      ..id = id
      ..description = args['description'] as String? ?? ''
      ..classId = tableClass.id
      ..exportList = args['export_list'] as bool?;
    final groupId = _emptyToNull(args['group']);
    execute(DbCmdAddNewTable.values(tableMeta: entity, parentId: groupId, index: _tableGroupSize(groupId)));
    addRows(id, _maps(args['rows']));
  }

  void updateTable(JsonMap args) {
    final id = args['id'] as String;
    getTable(id);
    execute(DbCmdEditTable.values(entityId: id, classId: args['class_id'] as String?, exportList: args['export_list'] as bool?), structural: true);
  }

  /// Returns ids of the added rows.
  List<String> addRows(String tableId, List<JsonMap> rows, {int? index}) {
    if (rows.isEmpty) //
      return [];
    final result = <String>[];
    final fields = getTableFields(getTable(tableId));
    _checkNewRowIds(tableId, rows.map((e) => e['id'] as String?).nonNulls.toList());

    for (var i = 0; i < rows.length; i++) {
      final rowId = rows[i]['id'] as String? ?? DbModelUtils.getRandomId();
      final values = (rows[i]['values'] as Map?) ?? {};
      McpValues.checkFieldNames(values.keys, fields, 'Row "$rowId"');

      final row = DataTableRow()..id = rowId;
      for (final field in fields) {
        row.values.add(values.containsKey(field.id)
            ? _inRow(rowId, () => McpValues.fromJson(model, field, values[field.id]))
            : DbModelUtils.parseDefaultValueByFieldOrDefault(model, field, field.defaultValue));
      }
      execute(DbCmdAddDataRow.values(
        tableId: tableId,
        rowId: rowId,
        index: index == null ? getTable(tableId).rows.length : index + i,
        tableRowValues: row,
      ));
      result.add(rowId);
    }
    return result;
  }

  /// Returns the number of modified cells.
  int updateRows(String tableId, List<JsonMap> rows) {
    var changedCells = 0;
    final fields = getTableFields(getTable(tableId));

    for (final args in rows) {
      final rowId = args['id'] as String;
      final row = getTable(tableId).rows.where((e) => e.id == rowId).firstOrNull;
      if (row == null) {
        final actualTable = model.cache.getTableByRowId(rowId);
        throw McpError('Table "$tableId" does not have row "$rowId"${actualTable == null ? '' : ', it is in table "${actualTable.id}"'}');
      }
      final values = (args['values'] as Map?) ?? {};
      McpValues.checkFieldNames(values.keys, fields, 'Row "$rowId"');

      for (var i = 0; i < fields.length; i++) {
        if (!values.containsKey(fields[i].id)) //
          continue;
        final value = _inRow(rowId, () => McpValues.fromJson(model, fields[i], values[fields[i].id]));
        if (_sameJson(value.toJson(), row.values[i].toJson())) //
          continue;
        execute(DbCmdEditTableCellValue.values(tableId: tableId, fieldId: fields[i].id, rowId: rowId, value: value));
        changedCells++;
      }

      if (args['index'] case final int index) {
        final tableRows = getTable(tableId).rows;
        if (index >= tableRows.length) //
          throw McpError('Invalid index $index: table "$tableId" has ${tableRows.length} rows');
        final currentIndex = tableRows.indexOf(row);
        // the command takes the position to insert before
        if (index != currentIndex)
          execute(DbCmdReorderDataRow.values(tableId: tableId, indexFrom: currentIndex, indexTo: index > currentIndex ? index + 1 : index));
      }

      if (_changed(args['new_id'], rowId) case final newId?) {
        _checkNewRowIds(tableId, [newId]);
        execute(DbCmdEditTableRowId.values(tableId: tableId, oldId: rowId, newId: newId));
      }
    }
    return changedCells;
  }

  void deleteRows(String tableId, List<String> rowIds) {
    getTable(tableId);
    for (final rowId in rowIds) //
      execute(DbCmdDeleteDataRow.values(tableId: tableId, rowId: rowId));
  }

  /// Reports all the conflicts at once, so the agent can choose a naming scheme instead of fixing the ids one by one.
  void _checkNewRowIds(String tableId, List<String> rowIds) {
    const maxReported = 20;
    final errors = <String>[];
    final used = <String>{};
    for (final rowId in rowIds) {
      final table = model.cache.getTableByRowId(rowId);
      if (!DbModelUtils.validateId(rowId)) {
        errors.add('"$rowId" is invalid: use letters, digits and "_", at least 2 characters, do not start with a digit');
      } else if (table != null) {
        errors.add('"$rowId" already exists in table "${table.id}"');
      } else if (!used.add(rowId)) {
        errors.add('"$rowId" is repeated in this call');
      }
    }
    if (errors.isEmpty) //
      return;

    final tableClass = getTable(tableId).classId;
    throw McpError('${errors.length} row id(s) can not be used in table "$tableId":\n'
        '${errors.take(maxReported).map((e) => '- $e').join('\n')}\n'
        '${errors.length > maxReported ? '... and ${errors.length - maxReported} more\n' : ''}'
        'Row ids must be unique across ALL tables of the project, not only within a table. '
        'Prefix all ids of this table with the entity name, e.g. "${tableClass}_${rowIds.first}", and update the references to them. '
        'The rows that already exist can be renamed by update_rows with new_id, it updates the references automatically.');
  }

  // ---- tree

  void createGroup(JsonMap args) {
    final id = args['id'] as String;
    final parentId = _emptyToNull(args['group']);
    final description = args['description'] as String? ?? '';
    if (args['kind'] == 'classes') {
      final group = ClassMetaGroup()
        ..id = id
        ..description = description;
      execute(DbCmdAddNewClass.values(classMeta: group, parentId: parentId, index: _classGroupSize(parentId)));
    } else {
      final group = TableMetaGroup()
        ..id = id
        ..description = description;
      execute(DbCmdAddNewTable.values(tableMeta: group, parentId: parentId, index: _tableGroupSize(parentId)));
    }
  }

  void editEntity(JsonMap args) {
    var id = args['id'] as String;
    if (model.cache.getEntity(id) == null) //
      throw McpError('"$id" is not an id of a class, enum, table or group');

    if (args['description'] != null) //
      execute(DbCmdEditMetaEntityDescription.values(entityId: id, newValue: args['description'] as String));

    if (args.containsKey('group') || args['index'] != null) {
      final entity = model.cache.getEntity(id)!;
      final currentParentId = (model.cache.getParent(entity) as IIdentifiable?)?.id;
      final parentId = args.containsKey('group') ? _emptyToNull(args['group']) : currentParentId;
      final size = entity is ClassMeta ? _classGroupSize(parentId) : _tableGroupSize(parentId);
      final currentIndex = model.cache.getIndex(entity)!;
      final sameParent = parentId == currentParentId;
      final index = args['index'] as int? ?? (sameParent ? size - 1 : size);
      if (index > (sameParent ? size - 1 : size)) //
        throw McpError('Invalid index $index');

      // the command takes the position to insert before
      if (!sameParent || index != currentIndex)
        execute(DbCmdReorderMetaEntity.values(entityId: id, parentId: parentId, index: sameParent && index > currentIndex ? index + 1 : index));
    }

    if (_changed(args['new_id'], id) case final newId?) {
      execute(DbCmdEditMetaEntityId.values(entityId: id, newValue: newId), structural: true);
      id = newId;
    }
  }

  void deleteEntities(List<String> ids) {
    var pending = ids.toSet().toList();
    // the entities may depend on each other, so repeat until there is no progress
    while (pending.isNotEmpty) {
      final failed = <String>[];
      final errors = <String>[];
      for (final id in pending) {
        try {
          _deleteEntity(id);
        } on McpError catch (e) {
          failed.add(id);
          errors.add('$id: ${e.message}');
        }
      }
      if (failed.length == pending.length) //
        throw McpError('Can not delete:\n${errors.join('\n')}');
      pending = failed;
    }
  }

  void _deleteEntity(String id) {
    final entity = model.cache.getEntity(id);
    if (entity is TableMeta) {
      execute(DbCmdDeleteTable.values(entityId: id));
      return;
    }
    if (entity is! ClassMeta) //
      throw McpError('"$id" is not an id of a class, enum, table or group');
    final child = model.cache.allClasses.where((e) => e.parent == id).firstOrNull;
    if (child != null) //
      throw McpError('it is a parent of class "${child.id}"');
    execute(DbCmdDeleteClass.values(entityId: id));
  }

  // ---- settings

  void updateSettings(JsonMap args) {
    final generators = args['generators'] == null ? null : _maps(args['generators']).map(_buildGenerator).toList();
    if (generators != null) {
      final files = <String>{};
      for (final generator in generators) {
        if (!files.add('${generator.fileName}.${generator.fileExtension}')) //
          throw McpError('Several generators write to the same file "${generator.fileName}.${generator.fileExtension}"');
      }
    }

    execute(DbCmdEditProjectSettings.values(
      timezone: (args['time_zone'] as num?)?.toDouble(),
      generators: generators,
      autoGenerateEnumValues: args['auto_generate_enum_values'] as bool?,
      outputPath: args['output_path'] as String?,
      historyPath: args['history_path'] as String?,
      appFilesPath: args['app_files_path'] as String?,
      appFilesPathExcludeRegex: args['app_files_exclude_regex'] as String?,
    ));
  }

  static const _generatorOptions = {
    GeneratorType.json: {'indentation'},
    GeneratorType.csharp: {'namespace', 'prefix', 'prefix_interface', 'postfix', 'embed_data'},
    GeneratorType.java: {'namespace', 'prefix', 'prefix_interface', 'postfix', 'embed_data'},
    GeneratorType.gdscript: {'prefix', 'postfix', 'embed_data'},
    GeneratorType.rust: {'prefix', 'postfix', 'use_bevy_math', 'use_glam', 'use_serde', 'use_fory', 'use_global_root', 'embed_data'},
  };

  BaseGenerator _buildGenerator(JsonMap args) {
    final type = GeneratorType.values.byName(args['type'] as String);
    final unsupported = args.keys.toSet().difference({'type', 'file_name', 'file_extension', ..._generatorOptions[type]!});
    if (unsupported.isNotEmpty) //
      throw McpError('Generator "${type.name}" does not support ${unsupported.join(', ')}');

    final result = DbModelFactory.generator(type);
    String option(String name, String defaultValue) => args[name] as String? ?? defaultValue;

    result.fileName = option('file_name', result.fileName);
    result.fileExtension = option('file_extension', result.fileExtension);
    switch (result) {
      case final GeneratorJson generator:
        generator.indentation = option('indentation', generator.indentation);
      case final GeneratorCsharp generator: // and java
        generator.namespace = option('namespace', generator.namespace);
        generator.prefix = option('prefix', generator.prefix);
        generator.prefixInterface = option('prefix_interface', generator.prefixInterface);
        generator.postfix = option('postfix', generator.postfix);
        generator.embedData = args['embed_data'] as bool? ?? generator.embedData;
      case final GeneratorGdscript generator:
        generator.prefix = option('prefix', generator.prefix);
        generator.postfix = option('postfix', generator.postfix);
        generator.embedData = args['embed_data'] as bool? ?? generator.embedData;
      case final GeneratorRust generator:
        generator.prefix = option('prefix', generator.prefix);
        generator.postfix = option('postfix', generator.postfix);
        generator.useBevyMath = args['use_bevy_math'] as bool? ?? generator.useBevyMath;
        generator.useGlam = args['use_glam'] as bool? ?? generator.useGlam;
        generator.useSerde = args['use_serde'] as bool? ?? generator.useSerde;
        generator.useFory = args['use_fory'] as bool? ?? generator.useFory;
        generator.useGlobalRoot = args['use_global_root'] as bool? ?? generator.useGlobalRoot;
        generator.embedData = args['embed_data'] as bool? ?? generator.embedData;
    }
    return result;
  }

  // ---- helpers

  int _classGroupSize(String? groupId) {
    if (groupId == null) //
      return model.classes.length;
    final group = model.cache.getClass(groupId);
    if (group is! ClassMetaGroup) //
      throw McpError('Group of classes "$groupId" does not exist. Use create_group with kind "classes"');
    return group.entries.length;
  }

  int _tableGroupSize(String? groupId) {
    if (groupId == null) //
      return model.tables.length;
    final group = model.cache.getTable(groupId);
    if (group is! TableMetaGroup) //
      throw McpError('Group of tables "$groupId" does not exist. Use create_group with kind "tables"');
    return group.entries.length;
  }

  static T _inRow<T>(String rowId, T Function() action) {
    try {
      return action();
    } on McpError catch (e) {
      throw McpError('Row "$rowId", ${e.message}');
    }
  }

  static bool _sameJson(dynamic a, dynamic b) => a.runtimeType == b.runtimeType && jsonEncode(a) == jsonEncode(b);

  static String? _emptyToNull(Object? value) => value == null || value == '' ? null : value as String;
  static String? _changed(Object? newValue, String oldValue) => newValue == oldValue ? null : newValue as String?;
  static List<String> _strings(Object? value) => (value as List?)?.cast<String>().toList() ?? [];
  static List<JsonMap> _maps(Object? value) => (value as List?)?.map((e) => (e as Map).cast<String, Object?>()).toList() ?? [];
}

import 'package:collection/collection.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db_network/data_table_column.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:json_annotation/json_annotation.dart';

import 'base_db_cmd.dart';
import 'db_cmd_result.dart';

part 'db_cmd_edit_class.g.dart';

@JsonSerializable()
class DbCmdEditClass extends BaseDbCmd {
  late final String entityId;
  late final String? parentClassId;
  late final bool? editParentClassId;
  late final ClassType? classType;
  late final bool? exportList;

  Map<String, List<DataTableColumn>>? valuesByTable;

  DbCmdEditClass.values({
    String? id,
    required this.entityId,
    this.parentClassId,
    this.editParentClassId,
    this.valuesByTable,
    this.classType,
    this.exportList,
  }) : super.withId(id) {
    $type = DbCmdType.editClass;
  }

  DbCmdEditClass();

  factory DbCmdEditClass.fromJson(Map<String, dynamic> json) => _$DbCmdEditClassFromJson(json);
  @override
  Map<String, dynamic> toJson() => _$DbCmdEditClassToJson(this);

  @override
  DbCmdResult doExecute(DbModel dbModel) {
    final entity = dbModel.cache.getClass(entityId)! as ClassMetaEntity;

    final dataColumnsByTable = valuesByTable ?? <String, List<DataTableColumn>>{};

    if (editParentClassId == true || classType == ClassType.interface) {
      final allTablesUsingClass = DbModelUtils.getAllTablesUsingClass(dbModel, entity);
      for (final table in allTablesUsingClass) {
        dataColumnsByTable[table.id] = DbModelUtils.getDataColumns(dbModel, table, prioritizedValues: dataColumnsByTable[table.id]);
      }

      entity.parent = parentClassId;
      if (classType == ClassType.interface) {
        entity.parent = null;
      }

      dbModel.cache.invalidate();

      for (final table in allTablesUsingClass) {
        DbModelUtils.resetRowsToDefault(dbModel, table);
      }
    }

    if (classType != null) {
      entity.classType = classType!;
    }

    DbModelUtils.applyManyDataColumns(dbModel, dataColumnsByTable);

    if (exportList != null) {
      entity.exportList = exportList!;
    }

    return DbCmdResult.success();
  }

  @override
  DbCmdResult validate(DbModel dbModel) {
    final entity = dbModel.cache.getClass(entityId);
    if (entity == null) //
      return DbCmdResult.fail('Entity with id "$entityId" does not exist');

    if (entity is! ClassMetaEntity) //
      return DbCmdResult.fail('Entity with id "$entityId" is not a class');

    final newClassType = classType ?? entity.classType;
    final newParentClassId = editParentClassId == true ? parentClassId : entity.parent;
    if (newClassType == ClassType.valueType && newParentClassId != null) //
      return DbCmdResult.fail('"${newClassType.name}" type can not have a parent class');

    if (classType != null) {
      if (classType == ClassType.valueType) {
        final allSubclasses = dbModel.cache.getImplementingClasses(entity);
        if (allSubclasses.isNotEmpty) //
          return DbCmdResult.fail('"${classType!.name}" type can not have subclasses');
      }

      if (classType == ClassType.interface) {
        final firstChildClass = dbModel.cache.allClasses.firstWhereOrNull((c) => c.parent == entity.id);
        if (firstChildClass != null) //
          return DbCmdResult.fail('Can\'t change the classType to "${classType!.name}" because it is used as parent in "${firstChildClass.id}"');

        final firstChildTable = dbModel.cache.allDataTables.firstWhereOrNull((c) => c.classId == entity.id);
        if (firstChildTable != null) //
          return DbCmdResult.fail('Can\'t change the classType to "${classType!.name}" because it is used as parent in "${firstChildTable.id}"');

        final fieldsUsingInline = DbModelUtils.getFieldsUsingInlineClass(dbModel, entity);
        if (fieldsUsingInline.isNotEmpty) //
          return DbCmdResult.fail(
              'Can\'t change the classType to "${classType!.name}" because it is used in inline lists in: ${fieldsUsingInline.map((e) => '"${e.$1.id}.${e.$2.id}"').join(', ')}');
      }

      if (classType != ClassType.interface) {
        final firstParentClass = dbModel.cache.allClasses.firstWhereOrNull((c) => c.interfaces.any((element) => element == entity.id));
        if (firstParentClass != null) //
          return DbCmdResult.fail(
              'Can\'t change the classType to "${classType!.name}" because it is used as an interface in "${firstParentClass.id}"');
      }
    }

    if (editParentClassId == true) {
      final inlineClassUsages = DbModelUtils.getFieldsUsingInlineClass(dbModel, entity);
      if (inlineClassUsages.isNotEmpty) //
        return DbCmdResult.fail('Classes used as listInline can not have parent classes');

      if (parentClassId != null) {
        final newParentEntity = dbModel.cache.getClass(parentClassId);

        if (newClassType == ClassType.interface) //
          return DbCmdResult.fail('Can\'t set a parent class of an interface');

        if (newParentEntity == null) //
          return DbCmdResult.fail('Entity with id "$parentClassId" does not exist');

        if (newParentEntity is! ClassMetaEntity) //
          return DbCmdResult.fail('Entity with id "$parentClassId" is not a class');

        if (newParentEntity.classType == ClassType.interface) //
          return DbCmdResult.fail('Can\'t set an interface "$parentClassId" as a parent class');

        if (newParentEntity == entity) //
          return DbCmdResult.fail('Class "$entityId" can not be a parent of itself');

        if (dbModel.cache.getImplementingClasses(entity).contains(newParentEntity))
          return DbCmdResult.fail('Specified parent "$parentClassId" is incorrect because it is a child of entity "$entityId"');

        final parentFields = dbModel.cache.getAllFields(newParentEntity);
        final currentParent = dbModel.cache.getClass<ClassMetaEntity>(entity.parent);
        final currentParentFields = currentParent == null ? <ClassMetaFieldDescription>{} : dbModel.cache.getAllFields(currentParent).toSet();
        for (var subclass in [entity, ...dbModel.cache.getImplementingClasses(entity)]) {
          for (var field in dbModel.cache.getAllFields(subclass).where((f) => !currentParentFields.contains(f))) {
            if (parentFields.any((f) => f != field && f.id == field.id)) // the same field can be inherited through several interfaces
              return DbCmdResult.fail('Specified parent "$parentClassId" already contains field "${field.id}" of "${subclass.id}"');
          }
        }

        if (newParentEntity.classType != ClassType.referenceType) //
          return DbCmdResult.fail('Inheritance is not supported for class type "${newParentEntity.classType.name}"');
      }
    }

    return DbCmdResult.success();
  }

  @override
  BaseDbCmd createUndoCmd(DbModel dbModel) {
    final entity = dbModel.cache.getClass(entityId) as ClassMetaEntity;

    // the parent class is removed when a class is turned into an interface
    final changesParent = editParentClassId == true || classType == ClassType.interface;

    final dataColumnsByTable = <String, List<DataTableColumn>>{};
    if (changesParent) {
      for (final table in DbModelUtils.getAllTablesUsingClass(dbModel, entity)) {
        dataColumnsByTable[table.id] = DbModelUtils.getDataColumns(dbModel, table);
      }
    }

    return DbCmdEditClass.values(
      entityId: entityId,
      editParentClassId: changesParent ? true : null,
      parentClassId: changesParent ? entity.parent : null,
      valuesByTable: changesParent ? dataColumnsByTable : null,
      classType: classType != null ? entity.classType : null,
      exportList: exportList != null ? (entity.exportList == true) : null,
    );
  }
}

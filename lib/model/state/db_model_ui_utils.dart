import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:gceditor/components/table/primitives/data_table_cell_view.dart';
import 'package:gceditor/consts/consts.dart';
import 'package:gceditor/consts/loc.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/state/client_find_state.dart';
import 'package:gceditor/model/state/client_problems_state.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:gceditor/model/state/service/client_navigation_service.dart';
import 'package:gceditor/model/state/style_state.dart';

/// Flutter-dependent helpers for [DbModel]. Keep them out of [DbModelUtils], which has to stay usable from pure Dart.
class DbModelUiUtils {
  static double getTableIdsColumnWidth(TableMetaEntity table) => DbModelUtils.getTableIdsColumnWidth(table, scale: kScale);

  static double getTableColumnWidth(TableMetaEntity table, ClassMetaFieldDescription field) =>
      DbModelUtils.getTableColumnWidth(table, field, scale: kScale);

  static void selectAll(TextEditingController controller) {
    controller.selection = TextSelection(baseOffset: 0, extentOffset: controller.text.length);
  }

  static void selectAllIfDefaultId(TextEditingController controller) {
    if (DbModelUtils.isDefaultId(controller.text)) {
      selectAll(controller);
    }
  }

  static void selectAllIfDefault(TextEditingController controller, String? defaultValue) {
    if (controller.text == defaultValue) {
      selectAll(controller);
    }
  }

  static double getTableRowsHeight(
    DbModel model, {
    ClassMetaEntity? classEntity,
    required TableMetaEntity table,
  }) {
    final thisClass = model.cache.getClass(table.classId) as ClassMetaEntity?;
    return (model.cache.hasBigCells(thisClass) ? kStyle.kDataTableRowListHeight : kStyle.kDataTableRowHeight) * (table.rowHeightMultiplier ?? 1.0);
  }

  static double getTableWidth(DbModel model, TableMetaEntity table, bool withIds, {String? upToFieldId}) {
    final classEntity = model.cache.getClass<ClassMetaEntity>(table.classId);
    if (classEntity == null) //
      return 0;

    var result = 0.0;
    for (final field in model.cache.getAllFields(classEntity)) {
      if (field.id == upToFieldId) //
        break;
      result += getTableColumnWidth(table, field);
    }

    if (withIds) //
      result += getTableIdsColumnWidth(table);

    return result;
  }

  static DataTableCellValue? getValueByCoordinates(DbModel model, DataTableValueCoordinates coordinates) {
    final allFields = model.cache.getAllFieldsByClassId(coordinates.table.classId)!;
    final fieldIndex = allFields.indexOf(coordinates.field!);
    final rows = coordinates.table.rows;
    final row = rows.length > coordinates.rowIndex ? rows[coordinates.rowIndex] : null;
    if (fieldIndex <= -1 || row == null) //
      return null;

    final value = coordinates.table.rows[coordinates.rowIndex].values[allFields.indexOf(coordinates.field!)];
    return value;
  }

  static Color getDataCellColor(
    DataTableValueCoordinates coordinates,
    ClientProblemsState clientProblems,
    ClientFindState findState,
    ClientNavigationService navigationService,
  ) {
    final problem = clientProblems.problems.firstWhereOrNull((e) => coordinates.fitsProblem(e));
    final findResult = !findState.visible ? null : findState.getResults()?.firstWhereOrNull((e) => coordinates.fitsFindResult(e.tableItem));
    final isSelected = (navigationService.longLastingNavigationData?.fitsFindResult(findResult) ?? false) ||
        (navigationService.longLastingNavigationData?.fitsProblem(problem) ?? false);

    return (findResult?.color() ?? problem?.color)?.withAlpha(isSelected ? kFindResultBackgroundAlphaSelected : kFindResultBackgroundAlpha) ??
        kColorTransparent;
  }

  static InputDecoration getDataCellInputDecoration(
    DataTableValueCoordinates coordinates,
    ClientProblemsState clientProblems,
    ClientFindState findState,
    ClientNavigationService navigationService,
  ) {
    final problem = clientProblems.problems.firstWhereOrNull((e) => coordinates.fitsProblem(e));
    final findResult = !findState.visible ? null : findState.getResults()?.firstWhereOrNull((e) => coordinates.fitsFindResult(e.tableItem));
    final isSelected = (navigationService.longLastingNavigationData?.fitsFindResult(findResult) ?? false) ||
        (navigationService.longLastingNavigationData?.fitsProblem(problem) ?? false);

    return findResult?.inputDecoration(isSelected) ?? problem?.inputDecoration(isSelected) ?? kStyle.kInputTextStylePropertiesTransparent;
  }

  static InputDecoration getMetaFieldInputDecoration(
    MetaValueCoordinates coordinates,
    ClientFindState findState,
    ClientNavigationService navigationService, {
    InputDecoration? defaultInputDecoration,
    FindResultFieldDefinitionValueType? fieldValueType,
  }) {
    final findResult = !findState.visible ? null : findState.getResults()?.firstWhereOrNull((e) => coordinates.fitsFindResult(e.metaItem));
    final isSelected = coordinates.fitsFindResult(navigationService.longLastingFindResult?.metaItem);

    return findResult?.inputDecoration(isSelected) ?? defaultInputDecoration ?? kStyle.kInputTextStyleProperties;
  }

  static Color getMetaFieldColor(
    MetaValueCoordinates coordinates,
    ClientFindState findState,
    ClientNavigationService navigationService,
    Color color,
  ) {
    final findResult = !findState.visible ? null : findState.getResults()?.firstWhereOrNull((e) => coordinates.fitsFindResult(e.metaItem));
    final isSelected = coordinates.fitsFindResult(navigationService.longLastingFindResult?.metaItem);

    return findResult?.color().withAlpha(isSelected ? kFindResultBackgroundAlphaSelected : kFindResultBackgroundAlpha) ?? color;
  }

  static BoxDecoration getDataTableIdBoxDecoration(
    DataTableValueCoordinates? coordinates,
    ClientFindState findState,
    ClientNavigationService navigationService,
  ) {
    if (coordinates == null) //
      return kStyle.kDataTableEmptyIdBoxDecoration;
    final findResult = !findState.visible ? null : findState.getResults()?.firstWhereOrNull((e) => coordinates.fitsFindResult(e.tableItem));
    final isSelected = navigationService.longLastingNavigationData?.fitsFindResult(findResult) ?? false;

    return findResult?.boxDecoration(isSelected) ?? (kStyle.kDataTableIdBoxDecoration);
  }

  static String getClassChainString(DbModel model, String? classId) {
    if (classId == null || classId.isEmpty) return 'undefined';
    final targetClass = model.cache.getClass<ClassMetaEntity>(classId);
    if (targetClass == null) return classId;
    final parentClasses = model.cache.getParentClasses(targetClass);
    if (parentClasses.isEmpty) return classId;
    return '${parentClasses.map((p) => p.id).join(' > ')} > $classId';
  }

  static String formatDataInfo(DbModel model, ClassFieldDescriptionDataInfo info) {
    if (info.type == ClassFieldType.reference) {
      return Loc.get.tooltipTypeReferenceTo(getClassChainString(model, info.classId));
    }
    return info.type.name;
  }

  static String formatFieldTypeString(DbModel model, ClassMetaFieldDescription field) {
    final type = field.typeInfo.type;
    if (type == ClassFieldType.reference) {
      return Loc.get.tooltipTypeReferenceTo(getClassChainString(model, field.typeInfo.classId));
    } else if (type == ClassFieldType.list) {
      final elemStr = field.valueTypeInfo != null ? formatDataInfo(model, field.valueTypeInfo!) : 'undefined';
      return Loc.get.tooltipTypeListOf(elemStr);
    } else if (type == ClassFieldType.set) {
      final elemStr = field.valueTypeInfo != null ? formatDataInfo(model, field.valueTypeInfo!) : 'undefined';
      return Loc.get.tooltipTypeSetOf(elemStr);
    } else if (type == ClassFieldType.dictionary) {
      final keyStr = field.keyTypeInfo != null ? formatDataInfo(model, field.keyTypeInfo!) : 'undefined';
      final valueStr = field.valueTypeInfo != null ? formatDataInfo(model, field.valueTypeInfo!) : 'undefined';
      return Loc.get.tooltipTypeDictionaryOf(keyStr, valueStr);
    } else if (type == ClassFieldType.listInline) {
      final inlineClassName = field.valueTypeInfo?.classId ?? 'undefined';
      final inlineClassChain = getClassChainString(model, inlineClassName);
      final buffer = StringBuffer(Loc.get.tooltipTypeListInlineOf(inlineClassChain));
      final inlineColumns = field.valueTypeInfo != null && field.valueTypeInfo!.classId != null
          ? model.cache.getAllFieldsByClassId(field.valueTypeInfo!.classId!)
          : null;
      if (inlineColumns != null && inlineColumns.isNotEmpty) {
        buffer.writeln();
        buffer.write('${Loc.get.tooltipColumnsLabel}:');
        for (var col in inlineColumns) {
          final colTypeStr = formatFieldTypeString(model, col);
          buffer.writeln();
          buffer.write('  • ${col.id}: $colTypeStr');
        }
      }
      return buffer.toString();
    } else {
      return type.name;
    }
  }

  static String getColumnHeaderTooltip(
    DbModel model,
    ClassMetaFieldDescription field, {
    String? customTitle,
    ClassFieldDescriptionDataInfo? customTypeInfo,
  }) {
    final buffer = StringBuffer();
    buffer.write('${Loc.get.tooltipColumnLabel}: ${customTitle ?? field.id}');
    final ownerClass = model.cache.getFieldOwner(field);
    if (ownerClass != null) {
      buffer.writeln();
      buffer.write('${Loc.get.tooltipDefinedInLabel}: ${ownerClass.id}');
    }
    buffer.writeln();
    if (customTypeInfo != null) {
      buffer.write('${Loc.get.tooltipTypeLabel}: ${formatDataInfo(model, customTypeInfo)}');
    } else {
      buffer.write('${Loc.get.tooltipTypeLabel}: ${formatFieldTypeString(model, field)}');
    }
    if (field.description.isNotEmpty) {
      buffer.writeln();
      buffer.writeln();
      buffer.write('${Loc.get.tooltipDescriptionLabel}: ${field.description}');
    }
    return buffer.toString();
  }
}

class MetaValueCoordinates {
  String? classId;
  String? tableId;
  String? enumId;
  String? fieldId;
  String? parentClass;
  FindResultFieldDefinitionValueType? fieldValueType;

  MetaValueCoordinates({
    this.classId,
    this.tableId,
    this.enumId,
    this.fieldId,
    this.parentClass,
    this.fieldValueType,
  });

  bool fitsFindResult(FindResultItemMetaItem? item) {
    if (item == null || //
        parentClass != item.parentClass ||
        fieldValueType != item.fieldValueType) return false;
    return (classId != null && classId == item.classId) && fieldId == item.fieldId && enumId == item.enumId || //
        (tableId != null && tableId == item.tableId);
  }
}

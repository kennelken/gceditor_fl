// ignore_for_file: unused_catch_stack

import 'dart:convert';

import 'package:darq/darq.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:gceditor/utils/multi_dimensional_map.dart';

class DbModelProblem {
  String? tableId;
  String? classId;
  int? rowIndex;
  int? fieldIndex;
  String? fieldId;
  int? innerListRowIndex;
  int? innerListColumnIndex;
  ProblemSeverity severity;
  ProblemType type;
  String? value;
  Object? exception;
  String? details;

  DbModelProblem({
    required this.severity,
    required this.type,
    this.tableId,
    this.classId,
    this.rowIndex,
    this.fieldIndex,
    this.fieldId,
    this.innerListRowIndex,
    this.innerListColumnIndex,
    this.value,
    this.exception,
    this.details,
  }) {
    if (exception != null) {
      final left = value != null && value!.isNotEmpty ? '$value ' : '';
      value = "$left<Exception> $exception";
    }
  }
}

enum ProblemSeverity {
  warning,
  error,
}

enum ProblemType {
  invalidReference,
  invalidValue,
  notUniqueValue,
  repeatingSetValue,
  repeatingDictionaryKey,
  unsupportedInheritance,
  unsupportedInterface,
  unsupportedValueType,
  unsupportedReferenceType,
  unsupportedDictionaryKeyType,
  unsupportedRecursiveValueType,
}

/// Types with fractions have no `Eq` and `Hash` in Rust, so they cannot be keys of a `HashMap`.
const _unhashableRustKeyTypes = {
  ClassFieldType.float,
  ClassFieldType.double,
  ClassFieldType.color,
  ClassFieldType.vector2,
  ClassFieldType.vector3,
  ClassFieldType.vector4,
  ClassFieldType.rectangle,
};

/// Dictionary fields for which no compiling Rust code can be generated.
Iterable<(ClassMetaEntity, ClassMetaFieldDescription)> findUnsupportedRustDictionaryKeys(DbModel model) sync* {
  for (final classEntity in model.cache.allClasses) {
    for (final field in classEntity.fields) {
      if (field.typeInfo.type == ClassFieldType.dictionary && _unhashableRustKeyTypes.contains(field.keyTypeInfo!.type)) //
        yield (classEntity, field);
    }
  }
}

/// Fields through which a value type holds itself, directly or through other value types. A C# struct can not.
/// A collection of the type is fine: it only refers to its items.
Iterable<(ClassMetaEntity, ClassMetaFieldDescription)> findRecursiveValueTypeFields(DbModel model) sync* {
  ClassMetaEntity? heldValueType(ClassMetaFieldDescription field) {
    if (field.typeInfo.type != ClassFieldType.reference) return null;
    final entity = model.cache.getEntity(field.typeInfo.classId!);
    return entity is ClassMetaEntity && entity.classType == ClassType.valueType ? entity : null;
  }

  bool holds(ClassMetaEntity from, ClassMetaEntity target, Set<String> visited) {
    if (from.id == target.id) return true;
    if (!visited.add(from.id)) return false;
    return model.cache.getAllFields(from).map(heldValueType).any((held) => held != null && holds(held, target, visited));
  }

  for (final classEntity in model.cache.allClasses) {
    if (classEntity.classType != ClassType.valueType) continue;
    for (final field in classEntity.fields) {
      final held = heldValueType(field);
      if (held != null && holds(held, classEntity, {})) //
        yield (classEntity, field);
    }
  }
}

List<DbModelProblem> computeProblems(String modelJson) {
  var result = <DbModelProblem>[];

  final model = DbModel.fromJson(jsonDecode(modelJson));

  _computeAndAppendInvalidReferences(model, result);
  _computeAndAppendInvalidValues(model, result);
  _computeAndAppendDuplicateUniqueValues(model, result);
  _computeAndAppendRepeatingSetValues(model, result);
  _computeAndAppendRepeatingDictionaryKeys(model, result);
  _computeAndAppendGeneratorProblems(model, result);

  result = result.orderByDescending((p) => p.severity.index).toList();

  return result;
}

void _computeAndAppendInvalidReferences(DbModel model, List<DbModelProblem> result) {
  for (var table in model.cache.allDataTables) {
    final allFields = model.cache.getAllFieldsByClassId(table.classId);
    if (allFields == null) //
      continue;

    for (var i = 0; i < allFields.length; i++) {
      final field = allFields[i];

      for (var j = 0; j < table.rows.length; j++) {
        try {
          final row = table.rows[j];
          final value = row.values[i];

          switch (field.typeInfo.type) {
            case ClassFieldType.reference:
              if (!DbModelUtils.validateReferenceExists(model, field.typeInfo, value.simpleValue))
                result.add(
                  DbModelProblem(
                    severity: ProblemSeverity.error,
                    type: ProblemType.invalidReference,
                    tableId: table.id,
                    rowIndex: j,
                    fieldIndex: i,
                    fieldId: field.id,
                    value: value.simpleValue?.toString(),
                  ),
                );
              break;

            case ClassFieldType.list:
            case ClassFieldType.set:
              if (field.valueTypeInfo!.type == ClassFieldType.reference) {
                final list = value.listCellValues!;
                for (var k = 0; k < list.length; k++) {
                  final listValue = list[k];
                  if (listValue is! String || !DbModelUtils.validateReferenceExists(model, field.valueTypeInfo!, listValue))
                    result.add(
                      DbModelProblem(
                        severity: ProblemSeverity.error,
                        type: ProblemType.invalidReference,
                        tableId: table.id,
                        rowIndex: j,
                        fieldIndex: i,
                        fieldId: field.id,
                        innerListRowIndex: k,
                        innerListColumnIndex: 0,
                        value: listValue?.toString(),
                      ),
                    );
                }
              }
              break;

            case ClassFieldType.listInline:
              final list = value.listInlineCellValues()!;
              for (var k = 0; k < list.length; k++) {
                final listValue = list[k];
                final values = DbModelUtils.getListInlineColumnsWithValues(model, field.valueTypeInfo!, listValue.values)!;

                var innerColumnIndex = -1;
                for (var t in values) {
                  innerColumnIndex++;
                  if (t.$1.typeInfo.type == ClassFieldType.reference) {
                    if (!DbModelUtils.validateReferenceExists(model, t.$1.typeInfo, t.$2))
                      result.add(
                        DbModelProblem(
                          severity: ProblemSeverity.error,
                          type: ProblemType.invalidReference,
                          tableId: table.id,
                          rowIndex: j,
                          fieldIndex: i,
                          fieldId: field.id,
                          innerListRowIndex: k,
                          innerListColumnIndex: innerColumnIndex,
                          value: t.$2?.toString(),
                        ),
                      );
                  }
                }
              }
              break;

            case ClassFieldType.dictionary:
              final list = value.dictionaryCellValues()!;
              for (var k = 0; k < list.length; k++) {
                final listValue = list[k];

                final values = [(field.keyTypeInfo!, listValue.key, 0), (field.valueTypeInfo!, listValue.value, 1)];
                for (var t in values) {
                  if (t.$1.type == ClassFieldType.reference) {
                    if (!DbModelUtils.validateReferenceExists(model, t.$1, t.$2))
                      result.add(
                        DbModelProblem(
                          severity: ProblemSeverity.error,
                          type: ProblemType.invalidReference,
                          tableId: table.id,
                          rowIndex: j,
                          fieldIndex: i,
                          fieldId: field.id,
                          innerListRowIndex: k,
                          innerListColumnIndex: t.$3,
                          value: t.$2?.toString(),
                        ),
                      );
                  }
                }
              }
              break;

            case ClassFieldType.undefined:
            case ClassFieldType.bool:
            case ClassFieldType.int:
            case ClassFieldType.long:
            case ClassFieldType.float:
            case ClassFieldType.double:
            case ClassFieldType.string:
            case ClassFieldType.text:
            case ClassFieldType.date:
            case ClassFieldType.duration:
            case ClassFieldType.color:
            case ClassFieldType.vector2:
            case ClassFieldType.vector2Int:
            case ClassFieldType.vector3:
            case ClassFieldType.vector3Int:
            case ClassFieldType.vector4:
            case ClassFieldType.vector4Int:
            case ClassFieldType.rectangle:
            case ClassFieldType.rectangleInt:
              break;
          }
        } catch (e, stacktrace) {
          result.add(
            DbModelProblem(
              severity: ProblemSeverity.error,
              type: ProblemType.invalidReference,
              tableId: table.id,
              rowIndex: j,
              fieldIndex: i,
              fieldId: field.id,
              exception: e,
            ),
          );
        }
      }
    }
  }
}

void _computeAndAppendInvalidValues(DbModel model, List<DbModelProblem> result) {
  for (var table in model.cache.allDataTables) {
    final allFields = model.cache.getAllFieldsByClassId(table.classId);
    if (allFields == null) //
      continue;

    for (var i = 0; i < allFields.length; i++) {
      final field = allFields[i];

      for (var j = 0; j < table.rows.length; j++) {
        try {
          final row = table.rows[j];
          final value = row.values[i];

          switch (field.typeInfo.type) {
            case ClassFieldType.reference:
              if (!DbModelUtils.validateSimpleValue(field.typeInfo.type, value.simpleValue))
                result.add(
                  DbModelProblem(
                    severity: ProblemSeverity.error,
                    type: ProblemType.invalidValue,
                    tableId: table.id,
                    rowIndex: j,
                    fieldIndex: i,
                    fieldId: field.id,
                    value: value.simpleValue?.toString(),
                  ),
                );
              break;

            case ClassFieldType.list:
            case ClassFieldType.set:
              if (field.valueTypeInfo!.type == ClassFieldType.reference) {
                final list = value.listCellValues!;
                for (var k = 0; k < list.length; k++) {
                  final listValue = list[k];
                  if (!DbModelUtils.validateSimpleValue(field.valueTypeInfo!.type, listValue))
                    result.add(
                      DbModelProblem(
                        severity: ProblemSeverity.error,
                        type: ProblemType.invalidValue,
                        tableId: table.id,
                        rowIndex: j,
                        fieldIndex: i,
                        fieldId: field.id,
                        innerListRowIndex: k,
                        innerListColumnIndex: 0,
                        value: listValue?.toString(),
                      ),
                    );
                }
              }
              break;

            case ClassFieldType.listInline:
              final list = value.listInlineCellValues()!;
              for (var k = 0; k < list.length; k++) {
                final listValue = list[k];
                final values = DbModelUtils.getListInlineColumnsWithValues(model, field.valueTypeInfo!, listValue.values)!;

                var innerColumnIndex = -1;
                for (var t in values) {
                  innerColumnIndex++;
                  if (!DbModelUtils.validateSimpleValue(t.$1.typeInfo.type, t.$2))
                    result.add(
                      DbModelProblem(
                        severity: ProblemSeverity.error,
                        type: ProblemType.invalidValue,
                        tableId: table.id,
                        rowIndex: j,
                        fieldIndex: i,
                        fieldId: field.id,
                        innerListRowIndex: k,
                        innerListColumnIndex: innerColumnIndex,
                        value: t.$2?.toString(),
                      ),
                    );
                }
              }
              break;

            case ClassFieldType.dictionary:
              final list = value.dictionaryCellValues()!;
              for (var k = 0; k < list.length; k++) {
                final listValue = list[k];

                final values = [(field.keyTypeInfo!, listValue.key, 0), (field.valueTypeInfo!, listValue.value, 1)];
                for (var t in values) {
                  if (!DbModelUtils.validateSimpleValue(t.$1.type, t.$2))
                    result.add(
                      DbModelProblem(
                        severity: ProblemSeverity.error,
                        type: ProblemType.invalidValue,
                        tableId: table.id,
                        rowIndex: j,
                        fieldIndex: i,
                        fieldId: field.id,
                        innerListRowIndex: k,
                        innerListColumnIndex: t.$3,
                        value: t.$2?.toString(),
                      ),
                    );
                }
              }
              break;

            case ClassFieldType.bool:
            case ClassFieldType.int:
            case ClassFieldType.long:
            case ClassFieldType.float:
            case ClassFieldType.double:
            case ClassFieldType.string:
            case ClassFieldType.text:
            case ClassFieldType.date:
            case ClassFieldType.duration:
            case ClassFieldType.color:
            case ClassFieldType.vector2:
            case ClassFieldType.vector2Int:
            case ClassFieldType.vector3:
            case ClassFieldType.vector3Int:
            case ClassFieldType.vector4:
            case ClassFieldType.vector4Int:
            case ClassFieldType.rectangle:
            case ClassFieldType.rectangleInt:
              if (!DbModelUtils.validateSimpleValue(field.typeInfo.type, value.simpleValue))
                result.add(
                  DbModelProblem(
                    severity: ProblemSeverity.error,
                    type: ProblemType.invalidValue,
                    tableId: table.id,
                    rowIndex: j,
                    fieldIndex: j,
                    fieldId: field.id,
                    value: value.simpleValue?.toString(),
                  ),
                );
              break;

            case ClassFieldType.undefined:
              break;
          }
        } catch (e, stacktrace) {
          result.add(
            DbModelProblem(
              severity: ProblemSeverity.error,
              type: ProblemType.invalidReference,
              tableId: table.id,
              rowIndex: j,
              fieldIndex: i,
              fieldId: field.id,
              exception: e,
            ),
          );
        }
      }
    }
  }
}

void _computeAndAppendDuplicateUniqueValues(DbModel model, List<DbModelProblem> result) {
  final allValues = MultidimensionalMap2<ClassMetaFieldDescription, dynamic, List<DbModelProblem>>();

  for (var table in model.cache.allDataTables) {
    final allFields = model.cache.getAllFieldsByClassId(table.classId);
    if (allFields == null) //
      continue;

    for (var i = 0; i < allFields.length; i++) {
      final field = allFields[i];
      if (!field.isUniqueValue) //
        continue;

      for (var j = 0; j < table.rows.length; j++) {
        try {
          final row = table.rows[j];

          final value = row.values[i].simpleValue;
          if (allValues.get(field, value) == null) //
            allValues.set(field, value, []);

          allValues.get(field, value)!.add(
                DbModelProblem(
                  severity: ProblemSeverity.warning,
                  type: ProblemType.notUniqueValue,
                  tableId: table.id,
                  rowIndex: j,
                  fieldIndex: i,
                  fieldId: field.id,
                  value: value.toString(),
                ),
              );
        } catch (e, stacktrace) {
          result.add(
            DbModelProblem(
              severity: ProblemSeverity.error,
              type: ProblemType.invalidReference,
              tableId: table.id,
              rowIndex: j,
              fieldIndex: i,
              fieldId: field.id,
              exception: e,
            ),
          );
        }
      }
    }
  }

  final map = allValues.depth0();
  for (final field in map.keys) {
    for (final value in map[field]!.keys) {
      if (map[field]![value]!.length > 1) {
        result.addAll(map[field]![value]!);
      }
    }
  }
}

void _computeAndAppendRepeatingSetValues(DbModel model, List<DbModelProblem> result) {
  for (var table in model.cache.allDataTables) {
    final allFields = model.cache.getAllFieldsByClassId(table.classId);
    if (allFields == null) //
      continue;

    for (var i = 0; i < allFields.length; i++) {
      final field = allFields[i];
      if (field.typeInfo.type != ClassFieldType.set) //
        continue;

      for (var j = 0; j < table.rows.length; j++) {
        try {
          final row = table.rows[j];

          final values = row.values[i].listCellValues!;

          final allValues = <dynamic, List<DbModelProblem>>{};

          for (var k = 0; k < values.length; k++) {
            final value = values[k];
            if (!allValues.containsKey(value)) //
              allValues[value] = [];

            allValues[value]!.add(
              DbModelProblem(
                severity: ProblemSeverity.warning,
                type: ProblemType.repeatingSetValue,
                tableId: table.id,
                rowIndex: j,
                fieldIndex: i,
                fieldId: field.id,
                innerListRowIndex: k,
                innerListColumnIndex: 0,
                value: value?.toString() ?? '',
              ),
            );
          }

          for (final value in allValues.keys) {
            if (allValues[value]!.length > 1) {
              result.addAll(allValues[value]!);
            }
          }
        } catch (e, stacktrace) {
          result.add(
            DbModelProblem(
              severity: ProblemSeverity.error,
              type: ProblemType.invalidReference,
              tableId: table.id,
              rowIndex: j,
              fieldIndex: i,
              fieldId: field.id,
              exception: e,
            ),
          );
        }
      }
    }
  }
}

void _computeAndAppendRepeatingDictionaryKeys(DbModel model, List<DbModelProblem> result) {
  for (var table in model.cache.allDataTables) {
    final allFields = model.cache.getAllFieldsByClassId(table.classId);
    if (allFields == null) //
      continue;

    for (var i = 0; i < allFields.length; i++) {
      final field = allFields[i];
      if (field.typeInfo.type != ClassFieldType.dictionary) //
        continue;

      for (var j = 0; j < table.rows.length; j++) {
        try {
          final row = table.rows[j];

          final keys = row.values[i].dictionaryCellValues()!.map((e) => e.key).toList();

          final allValues = <dynamic, List<DbModelProblem>>{};

          for (var k = 0; k < keys.length; k++) {
            final value = keys[k];
            if (!allValues.containsKey(value)) //
              allValues[value] = [];

            allValues[value]!.add(
              DbModelProblem(
                severity: ProblemSeverity.error,
                type: ProblemType.repeatingDictionaryKey,
                tableId: table.id,
                rowIndex: j,
                fieldIndex: i,
                fieldId: field.id,
                innerListRowIndex: k,
                innerListColumnIndex: 0,
                value: value?.toString() ?? '',
              ),
            );
          }

          for (final value in allValues.keys) {
            if (allValues[value]!.length > 1) {
              result.addAll(allValues[value]!);
            }
          }
        } catch (e, stacktrace) {
          result.add(
            DbModelProblem(
              severity: ProblemSeverity.error,
              type: ProblemType.invalidReference,
              tableId: table.id,
              rowIndex: j,
              fieldIndex: i,
              fieldId: field.id,
              exception: e,
            ),
          );
        }
      }
    }
  }
}

void _computeAndAppendGeneratorProblems(DbModel model, List<DbModelProblem> result) {
  final generators = model.settings.generators;
  if (generators == null || generators.isEmpty) return;

  final hasGodot = generators.any((g) => g.$type == GeneratorType.gdscript);
  final hasRust = generators.any((g) => g.$type == GeneratorType.rust);

  final hasCsharp = generators.any((g) => g.$type == GeneratorType.csharp);

  if (hasCsharp) {
    for (final (classEntity, field) in findRecursiveValueTypeFields(model)) {
      result.add(
        DbModelProblem(
          severity: ProblemSeverity.error,
          type: ProblemType.unsupportedRecursiveValueType,
          details: 'C#',
          classId: classEntity.id,
          fieldId: field.id,
          value: 'A value type can not hold itself in C#, directly or through other value types',
        ),
      );
    }
  }

  if (!hasGodot && !hasRust) return;

  if (hasRust) {
    for (final (classEntity, field) in findUnsupportedRustDictionaryKeys(model)) {
      result.add(
        DbModelProblem(
          severity: ProblemSeverity.error,
          type: ProblemType.unsupportedDictionaryKeyType,
          details: 'Rust',
          classId: classEntity.id,
          fieldId: field.id,
          value: 'Rust cannot use ${field.keyTypeInfo!.type.name} as a dictionary key',
        ),
      );
    }
  }

  for (final classEntity in model.cache.allClasses) {
    final isInterface = classEntity.classType == ClassType.interface;
    final implementsInterfaces = classEntity.interfaces.any((i) => i != null && i.isNotEmpty);
    if (isInterface || implementsInterfaces) {
      final ifaceList = implementsInterfaces ? classEntity.interfaces.where((i) => i != null && i.isNotEmpty).join(', ') : 'interface';
      if (hasGodot) {
        result.add(
          DbModelProblem(
            severity: ProblemSeverity.error,
            type: ProblemType.unsupportedInterface,
            details: 'GDScript',
            classId: classEntity.id,
            value: 'GDScript does not support interfaces ($ifaceList)',
          ),
        );
      }
    }

    if (hasGodot && classEntity.classType == ClassType.valueType) {
      result.add(
        DbModelProblem(
          severity: ProblemSeverity.warning,
          type: ProblemType.unsupportedValueType,
          details: 'GDScript',
          classId: classEntity.id,
          value: 'Value type will be replaced with reference type (RefCounted) in GDScript',
        ),
      );
    }

    if (hasRust && classEntity.classType == ClassType.referenceType) {
      result.add(
        DbModelProblem(
          severity: ProblemSeverity.warning,
          type: ProblemType.unsupportedReferenceType,
          details: 'Rust',
          classId: classEntity.id,
          value: 'Reference type will be replaced with value type (struct) in Rust',
        ),
      );
    }
  }
}

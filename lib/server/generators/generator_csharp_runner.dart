// ignore_for_file: unnecessary_brace_in_string_interps

import 'dart:math';

import 'package:darq/darq.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_dictionary_item.dart';
import 'package:gceditor/model/db/data_table_cell_list_inline_item.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/generator_csharp.dart';
import 'package:gceditor/model/state/custom_data_classes.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:gceditor/utils/utils.dart';

import 'generators_common.dart';

class GeneratorCsharpRunner extends BaseGeneratorRunner<GeneratorCsharp> with OutputFolderSaver, FilesComparer {
  static final _newLineRegExp = RegExp(r'[\r\n]+');
  static const _indent = '    ';
  static const _defaultNewLine = '\n';
  static const _itemsListSuffix = 'ItemsList';

  static const _paramNamespaceStart = 'namespaceStart';
  static const _paramNamespaceEnd = 'namespaceEnd';

  static const _paramPrefix = 'prefix';
  static const _paramPrefixInterface = 'prefixInterface';
  static const _paramPostfix = 'postfix';
  static const _paramClasses = 'classes';
  static const _paramItemsLists = 'paramItemsLists';
  static const _paramDate = 'date';
  static const _paramUser = 'user';
  static const _paramJsonParser = 'json';
  static const _paramHeaderComments = 'headerComments';
  static const _paramJsonImports = 'jsonImports';

  static const _paramClass = 'class';
  static const _paramParentClass = 'parentClass';
  static const _paramParentInterfaces = 'parentInterfaces';
  static const _paramClassDescription = 'classDescription';
  static const _paramPropertiesBody = 'propertiesBody';
  static const _paramEnumBody = '_enumBody';
  static const _methodCloneBody = 'cloneBody';

  static const _paramListStructEquals = 'llistStructEquals';
  static const _paramListStructGetHashCode = 'listStructGetHashCode';
  static const _paramPropertyAccessLevel = 'propertyAccessLevel';
  static const _paramPropertyType = 'propertyType';
  static const _paramPropertyName = 'propertyName';
  static const _paramPropertySummary = 'propertySummary';
  static const _paramCloneProperty = 'cloneProperty';

  static const _paramListInstantiate = 'listInstantiate';
  static const _paramClassName = 'className';
  static const _paramAssignValueListProperties = 'assignValueListProperties';
  static const _paramParseFunction = 'parseFunction';
  static const _paramAssignValueCases = 'assignValueCases';
  static const _paramTableNames = 'tableNames';
  static const _paramMaxStructDepth = 'maxStructDepth';

  static const _paramItemsListPropertiesList = 'itemsListPropertiesBody';
  static const _paramItemsListConstructorList = 'itemsListConstructorBody';
  static const _paramEntryName = 'entryName';
  static const _paramMetaEntityType = 'metaEntityType';
  static const _paramListItemsListsAssignment = 'listItemsListsAssignment';
  static const _paramListItemsListsDeclarations = 'listItemsListsDeclarations';
  static const _paramTablesListDeclarations = 'tablesListDeclarations';
  static const _paramTablesListAssignment = 'tablesListAssignment';
  static const _paramFastListActivatorCases = 'fastListActivatorCases';
  static const _paramTrimExcessCases = 'trimExcessCases';
  static const _paramTableClassMap = 'tableClassMap';
  static const _paramGetPathByEnumOverloads = 'getPathByEnumOverloads';
  static const _paramExtensionsClass = 'extensionsClass';
  static const _paramParentTypesBody = 'parentTypesBody';

  @override
  Future<GeneratorResult> execute(String outputFolder, DbModel model, GeneratorCsharp data, GeneratorAdditionalInformation additionalInfo) async {
    try {
      final result = _rootTemplate.format(
        {
          _paramNamespaceStart: _getNamespaceStart(data),
          _paramNamespaceEnd: _getNamespaceEnd(data),
          _paramDate: additionalInfo.date,
          _paramUser: additionalInfo.user,
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramClasses: _getClasses(model, data),
          _paramItemsLists: _getItemsLists(model, data),
          _paramHeaderComments: data.embedData
              ? '//\n// Usage:\n// var config = ${data.prefix}Root${data.postfix}.Create();\n// use \'config\' as a source of config data'
              : '//\n// Dependencies:\n// When used in Unity, https://www.newtonsoft.com/json is required for this parser to work\n//\n// Usage:\n// var config = ${data.prefix}Root${data.postfix}.Parse(JSON_TEXT_FILE_GENERATED_BY_GCEDITOR)\n// Example:\n// var config = ${data.prefix}Root${data.postfix}.Parse(_config.text)\n// use \'config\' as a source of config data',
          _paramJsonImports: data.embedData
              ? ''
              : '''#if UNITY_5_3_OR_NEWER
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
#else
using System.Text.Json;
using System.Text.Json.Serialization;
#endif
''',
          _paramJsonParser: data.embedData
              ? _getEmbeddedCsharpCreateSection(model, data, additionalInfo)
              : _parserTemplate.format(
                  {
                    _paramPrefix: data.prefix,
                    _paramPrefixInterface: data.prefixInterface,
                    _paramPostfix: data.postfix,
                    _paramListInstantiate: _getListInstantiate(model, data),
                    _paramAssignValueCases: _getAssignValuesCases(model, data),
                    _paramTableNames: model.cache.allDataTables.map((t) => '"${t.id}"').join(', '),
                    _paramMaxStructDepth: _getMaxStructDepth(model, 3),
                    _paramTableClassMap: _getTableClassMap(model, data),
                    _paramExtensionsClass: _getExtensionsClass(model, data),
                  },
                ),
          _paramListItemsListsAssignment: _getListItemsListAssignment(model, data),
          _paramListItemsListsDeclarations: _getListItemsListsDeclarations(model, data),
          _paramTablesListDeclarations: _getTablesListDeclarations(model, data),
          _paramTablesListAssignment: _getTablesListAssignment(model, data),
          _paramFastListActivatorCases: _getFastListActivatorCases(model, data),
          _paramTrimExcessCases: _getTrimExcessCases(model, data),
          _paramGetPathByEnumOverloads: _getPathByEnumOverloads(model, data),
        },
      );

      final previousResult = await readFromFile(
        outputFolder: outputFolder,
        fileName: data.fileName,
        fileExtension: data.fileExtension,
      );

      if (!codeChanged(result, previousResult)) //
        return GeneratorResult.success();

      final saveError = await saveToFile(
        outputFolder: outputFolder,
        fileName: data.fileName,
        fileExtension: data.fileExtension,
        data: result,
      );

      if (saveError != null) //
        return GeneratorResult.error(saveError);
      // ignore: unused_catch_stack
    } catch (e, callstack) {
      return GeneratorResult.error(e.toString());
    }

    return GeneratorResult.success();
  }

  String _getNamespaceStart(GeneratorCsharp data) {
    if (data.namespace.isEmpty) //
      return '';
    return '''

namespace ${data.namespace}
{''';
  }

  String _getNamespaceEnd(GeneratorCsharp data) {
    if (data.namespace.isEmpty) //
      return '';
    return '\n}';
  }

  String _getClasses(DbModel model, GeneratorCsharp data) {
    final classesDefinitions = <String>[];

    for (var i = 0; i < model.cache.allEnums.length; i++) {
      final enumEntity = model.cache.allEnums[i];

      final enumDefinition = _enumTemplate.format(
        {
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramClass: enumEntity.id,
          _paramEnumBody: _getEnumValues(enumEntity),
          _paramClassDescription: _makeSummary(enumEntity.description.isNotEmpty ? enumEntity.description : '', 1),
        },
      );

      classesDefinitions.add(enumDefinition);
    }

    for (var i = 0; i < model.cache.allClasses.length; i++) {
      final classEntity = model.cache.allClasses[i];

      final classDefinition = _getClassTemplateByClassType(classEntity.classType).format(
        {
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramClass: classEntity.id,
          _paramParentClass: _getParentClass(classEntity, data),
          _paramParentInterfaces: _getParentInterfaces(classEntity, data),
          _paramClassDescription: _makeSummary(classEntity.description.isNotEmpty ? classEntity.description : '', 1),
          _paramPropertiesBody: _getClassProperties(model, data, classEntity),
          _methodCloneBody: _getCloneProperties(model, classEntity),
          _paramListStructGetHashCode: _getListStructGetHashCode(model, classEntity),
          _paramListStructEquals: _getListStructEquals(model, classEntity),
          _paramParentTypesBody: _getParentTypesBody(model, data, classEntity),
        },
      );

      classesDefinitions.add(classDefinition);
    }

    return classesDefinitions.join(_defaultNewLine * 2);
  }

  String _getItemsLists(DbModel model, GeneratorCsharp data) {
    final classesDefinitions = <String>[];

    for (var i = 0; i < model.cache.allClasses.length; i++) {
      final classEntity = model.cache.allClasses[i];
      if (classEntity.exportList != true) //
        continue;

      final thisAndParentClasses = model.cache.getImplementingClasses(classEntity).concat([classEntity]).map((e) => e.id).toSet();

      // Every row of every table: a class can have several tables.
      final allItems = [
        for (final table in model.cache.allDataTables.where((t) => thisAndParentClasses.contains(t.classId)))
          for (final row in table.rows) (classId: table.classId, rowId: row.id),
      ];

      final classDefinition = _classItemsListTemplate.format(
        {
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramClass: classEntity.id,
          _paramMetaEntityType: MetaEntityType.Class.name,
          _paramItemsListPropertiesList: allItems
              .map((row) => _paramItemsListPropertyEntryTemplate.format({
                    _paramPrefix: data.prefix,
                    _paramPrefixInterface: data.prefixInterface,
                    _paramPostfix: data.postfix,
                    _paramClassName: row.classId,
                    _paramEntryName: row.rowId,
                  }))
              .join(),
          _paramItemsListConstructorList: allItems
              .map((row) => _paramItemsListConstructorEntryTemplate.format({
                    _paramPrefix: data.prefix,
                    _paramPrefixInterface: data.prefixInterface,
                    _paramPostfix: data.postfix,
                    _paramClassName: row.classId,
                    _paramEntryName: row.rowId,
                  }))
              .join(),
        },
      );

      classesDefinitions.add(classDefinition);
    }

    for (var i = 0; i < model.cache.allDataTables.length; i++) {
      final tableEntity = model.cache.allDataTables[i];
      if (tableEntity.exportList != true) //
        continue;

      final classDefinition = _classItemsListTemplate.format(
        {
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramClass: tableEntity.id,
          _paramMetaEntityType: MetaEntityType.Table.name,
          _paramItemsListPropertiesList: tableEntity.rows
              .map((e) => _paramItemsListPropertyEntryTemplate.format({
                    _paramPrefix: data.prefix,
                    _paramPrefixInterface: data.prefixInterface,
                    _paramPostfix: data.postfix,
                    _paramClassName: tableEntity.classId,
                    _paramEntryName: e.id,
                  }))
              .join(),
          _paramItemsListConstructorList: tableEntity.rows
              .map((e) => _paramItemsListConstructorEntryTemplate.format({
                    _paramPrefix: data.prefix,
                    _paramPrefixInterface: data.prefixInterface,
                    _paramPostfix: data.postfix,
                    _paramClassName: tableEntity.classId,
                    _paramEntryName: e.id,
                  }))
              .join(),
        },
      );

      classesDefinitions.add(classDefinition);
    }

    return classesDefinitions.join(_defaultNewLine * 2);
  }

  String _getClassTemplateByClassType(ClassType classType) {
    switch (classType) {
      case ClassType.undefined:
      case ClassType.referenceType:
        return _classTemplate;

      case ClassType.valueType:
        return _structTemplate;

      case ClassType.interface:
        return _interfaceTemplate;
    }
  }

  String _getParentClass(ClassMetaEntity classEntity, GeneratorCsharp data) {
    switch (classEntity.classType) {
      case ClassType.referenceType:
        return ': ${classEntity.parent != null ? '${data.prefix}${classEntity.parent}${data.postfix}' : 'Base${data.prefix}Item${data.postfix}'},';

      case ClassType.undefined:
      case ClassType.valueType:
      case ClassType.interface:
        return '';
    }
  }

  String _getParentInterfaces(ClassMetaEntity classEntity, GeneratorCsharp data) {
    final additionalInterfaces = <String>[
      ...classEntity.interfaces //
          .where((e) => e != null)
          .map((e) => '${data.prefixInterface}$e${data.postfix}'),
    ];

    switch (classEntity.classType) {
      case ClassType.referenceType:
        additionalInterfaces.add('IIdentifiable');
        break;

      case ClassType.valueType:
        additionalInterfaces.add('IEquatable<${data.prefix}${classEntity.id}${data.postfix}>');
        break;

      case ClassType.undefined:
      case ClassType.interface:
        additionalInterfaces.add('IIdentifiable');
        break;
    }

    final interfaces = additionalInterfaces.join(', ');
    if (interfaces.isEmpty) return '';

    switch (classEntity.classType) {
      case ClassType.referenceType:
      case ClassType.valueType:
        return ', $interfaces';

      case ClassType.undefined:
      case ClassType.interface:
        return ' : $interfaces';
    }
  }

  String _getClassProperties(DbModel model, GeneratorCsharp data, ClassMetaEntity classEntity) {
    final items = <String>[];

    final inheritedInterfaceFields = <ClassMetaFieldDescription>[];
    switch (classEntity.classType) {
      case ClassType.undefined:
      case ClassType.interface:
        break;

      case ClassType.referenceType:
      case ClassType.valueType:
        inheritedInterfaceFields.addAll(
          classEntity.interfaces //
              .where((e) => e != null)
              .selectMany((e, index) => model.cache.getAllFieldsByClassId(e!)!),
        );
        break;
    }

    final allFields = [...classEntity.fields, ...inheritedInterfaceFields];

    for (final field in allFields) {
      items.add(
        _classPropertyTemplate.format(
          {
            _paramPropertyAccessLevel: _getPropertyAccessLevel(classEntity, data),
            _paramPropertyType: _getPropertyType(field, data),
            _paramPropertyName: field.id,
            _paramPropertySummary: _makeWholeSummary(field.description, 2),
          },
        ),
      );
    }

    return items.join();
  }

  String _getCloneProperties(DbModel model, ClassMetaEntity classEntity) {
    final allFields = model.cache.getAllFields(classEntity);

    final items = <String>[];
    for (final field in allFields) {
      items.add(
        _copyRowTemplate.format(
          {
            _paramPropertyName: field.id,
            _paramCloneProperty: _getCloneProperty(field),
          },
        ),
      );
    }

    return items.join();
  }

  String _getEnumValues(ClassMetaEntityEnum enumEntity) {
    final allValues = enumEntity.values;

    final items = <String>[];
    for (final value in allValues) {
      items.add(
        _enumRowTemplate.format(
          {
            _paramPropertyName: value.id,
            _paramPropertySummary: _makeWholeSummary(value.description, 2),
          },
        ),
      );
    }

    return items.join();
  }

  String _getPathByEnumOverloads(DbModel model, GeneratorCsharp data) {
    final sb = StringBuffer();
    for (final enumEntity in model.cache.allEnums) {
      if (enumEntity.autoByFile) {
        final typeName = '${data.prefix}${enumEntity.id}${data.postfix}';
        sb.writeln('        public string GetPathByEnum($typeName value)');
        sb.writeln('        {');
        sb.writeln('            if (PathByEnum != null && PathByEnum.TryGetValue("${enumEntity.id}", out var enumMap))');
        sb.writeln('            {');
        sb.writeln('                if (enumMap.TryGetValue(value.ToString(), out var pathValue))');
        sb.writeln('                    return pathValue;');
        sb.writeln('            }');
        sb.writeln('            throw new ArgumentOutOfRangeException(nameof(value), value, "Path not found in JSON data for enum value");');
        sb.writeln('        }');
        sb.writeln();
      }
    }
    return sb.toString();
  }

  String _getExtensionsClass(DbModel model, GeneratorCsharp data) {
    final sb = StringBuffer();
    final extClassName = '${data.prefix}Extensions${data.postfix}';
    final rootClassName = '${data.prefix}Root${data.postfix}';
    final baseItemName = 'Base${data.prefix}Item${data.postfix}';

    sb.writeln('    public static class $extClassName');
    sb.writeln('    {');

    // ICloneable extensions
    sb.writeln('        public static List<T> Clone<T>(this IEnumerable<ICloneable<T>> source)');
    sb.writeln('        {');
    sb.writeln('            var result = new List<T>();');
    sb.writeln('            foreach (var i in source)');
    sb.writeln('                result.Add(i.Clone());');
    sb.writeln('            return result;');
    sb.writeln('        }');
    sb.writeln('');
    sb.writeln('        public static List<T> Clone<T>(this IEnumerable<ICloneable<T>> source, Action<T> modify)');
    sb.writeln('        {');
    sb.writeln('            var result = new List<T>();');
    sb.writeln('            foreach (var i in source)');
    sb.writeln('            {');
    sb.writeln('                var item = i.Clone();');
    sb.writeln('                modify(item);');
    sb.writeln('                result.Add(item);');
    sb.writeln('            }');
    sb.writeln('            return result;');
    sb.writeln('        }');
    sb.writeln('');
    sb.writeln('        public static List<T> Clone<T>(this List<T> source)');
    sb.writeln('        {');
    sb.writeln('            var result = new List<T>(source.Count);');
    sb.writeln('            foreach (var item in source)');
    sb.writeln('            {');
    sb.writeln('                if (item is $baseItemName modelItem && !modelItem.IsGlobal)');
    sb.writeln('                {');
    sb.writeln('                    result.Add((modelItem as ICloneable<T>).Clone());');
    sb.writeln('                }');
    sb.writeln('                else');
    sb.writeln('                {');
    sb.writeln('                    result.Add(item);');
    sb.writeln('                }');
    sb.writeln('            }');
    sb.writeln('            return result;');
    sb.writeln('        }');
    sb.writeln('');
    sb.writeln('        public static HashSet<T> Clone<T>(this HashSet<T> source)');
    sb.writeln('        {');
    sb.writeln('            return new HashSet<T>(source);');
    sb.writeln('        }');
    sb.writeln('');
    sb.writeln('        public static Dictionary<TKey, TValue> Clone<TKey, TValue>(this Dictionary<TKey, TValue> source)');
    sb.writeln('        {');
    sb.writeln('            return new Dictionary<TKey, TValue>(source);');
    sb.writeln('        }');

    for (final enumEntity in model.cache.allEnums) {
      if (enumEntity.autoByFile) {
        sb.writeln('');
        final typeName = '${data.prefix}${enumEntity.id}${data.postfix}';
        sb.writeln('        public static string Path(this $typeName value, $rootClassName root = null)');
        sb.writeln('        {');
        sb.writeln('            return (root ?? $rootClassName.Instance)?.GetPathByEnum(value) ?? "";');
        sb.writeln('        }');
      }
    }

    sb.writeln('    }');
    return sb.toString();
  }

  String _getListStructGetHashCode(DbModel model, ClassMetaEntity classEntity) {
    final allFields = model.cache.getAllFields(classEntity);

    final items = <String>[];
    for (final field in allFields) {
      items.add(',${_defaultNewLine}${_indent * 4}${field.id}');
    }

    return items.join();
  }

  String _getListStructEquals(DbModel model, ClassMetaEntity classEntity) {
    final allFields = model.cache.getAllFields(classEntity);

    final items = <String>[
      _structEqualsTemplate.format({_paramPropertyName: 'Id'}),
      _structEqualsTemplate.format({_paramPropertyName: 'IsGlobal'}),
    ];
    for (final field in allFields) {
      items.add(
        _structEqualsTemplate.format(
          {
            _paramPropertyName: field.id,
          },
        ),
      );
    }

    return items.join();
  }

  String _getPropertyAccessLevel(ClassMetaEntity classEntity, GeneratorCsharp data) {
    switch (classEntity.classType) {
      case ClassType.undefined:
      case ClassType.interface:
        return '';

      case ClassType.referenceType:
      case ClassType.valueType:
        return 'public ';
    }
  }

  String _getPropertyType(ClassMetaFieldDescription field, GeneratorCsharp data) {
    switch (field.typeInfo.type) {
      case ClassFieldType.bool:
      case ClassFieldType.int:
      case ClassFieldType.long:
      case ClassFieldType.float:
      case ClassFieldType.double:
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
      case ClassFieldType.reference:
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
        return _getSimplePropertyType(field.typeInfo, data);

      case ClassFieldType.list:
        return 'List<${_getSimplePropertyType(field.valueTypeInfo!, data)}>';

      case ClassFieldType.listInline:
        return 'List<${_getSimplePropertyType(field.valueTypeInfo!, data)}>';

      case ClassFieldType.set:
        return 'HashSet<${_getSimplePropertyType(field.valueTypeInfo!, data)}>';

      case ClassFieldType.dictionary:
        return 'Dictionary<${_getSimplePropertyType(field.keyTypeInfo!, data)}, ${_getSimplePropertyType(field.valueTypeInfo!, data)}>';
    }
  }

  String _getSimplePropertyType(ClassFieldDescriptionDataInfo type, GeneratorCsharp data) {
    switch (type.type) {
      case ClassFieldType.bool:
        return 'bool';

      case ClassFieldType.int:
        return 'int';

      case ClassFieldType.long:
        return 'long';

      case ClassFieldType.float:
        return 'float';

      case ClassFieldType.double:
        return 'double';

      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return 'string';

      case ClassFieldType.reference:
        return '${data.prefix}${type.classId!}${data.postfix}';

      case ClassFieldType.list:
      case ClassFieldType.listInline:
      case ClassFieldType.set:
      case ClassFieldType.dictionary:
        throw Exception('"${type.type.name}" is not a simple type');

      case ClassFieldType.date:
        return 'DateTime';

      case ClassFieldType.duration:
        return 'TimeSpan';

      case ClassFieldType.color:
        return 'Color';

      case ClassFieldType.vector2:
        return 'Vector2';

      case ClassFieldType.vector2Int:
        return 'Vector2Int';

      case ClassFieldType.vector3:
        return 'Vector3';

      case ClassFieldType.vector3Int:
        return 'Vector3Int';

      case ClassFieldType.vector4:
        return 'Vector4';

      case ClassFieldType.vector4Int:
        return 'Vector4Int';

      case ClassFieldType.rectangle:
        return 'Rectangle';

      case ClassFieldType.rectangleInt:
        return 'RectangleInt';
    }
  }

  String _makeSummary(String source, int indentDepth) {
    final lines = source.split(_newLineRegExp).map((e) => '${_indent * indentDepth}/// ${e.trim()}');
    return lines.join(_defaultNewLine);
  }

  String _makeWholeSummary(String summary, int indentDepth) {
    if (summary.isEmpty) return '';

    return '''

${_makeSummary('<summary>', indentDepth)}
${_makeSummary(summary, indentDepth)}
${_makeSummary('</summary>', indentDepth)}''';
  }

  String _getListInstantiate(DbModel model, GeneratorCsharp data) {
    final items = <String>[];
    for (final classEntity in model.cache.allClasses) {
      switch (classEntity.classType) {
        case ClassType.undefined:
        case ClassType.interface:
          break;

        case ClassType.referenceType:
        case ClassType.valueType:
          items.add(
            _getNewInstanceRowTemplate.format(
              {
                _paramClassName: classEntity.id,
                _paramPrefix: data.prefix,
                _paramPrefixInterface: data.prefixInterface,
                _paramPostfix: data.postfix,
              },
            ),
          );
          break;
      }
    }

    return items.join();
  }

  String _getAssignValuesCases(DbModel model, GeneratorCsharp data) {
    final items = <String>[];

    final allClassesSortedByDepth = model.cache.allClasses.orderByDescending((e) => model.cache.getParentClasses(e).length).toList();
    for (final classEntity in allClassesSortedByDepth) {
      switch (classEntity.classType) {
        case ClassType.undefined:
        case ClassType.interface:
          break;

        case ClassType.referenceType:
        case ClassType.valueType:
          items.add(
            _assignValueCaseTemplate.format(
              {
                _paramClassName: '${data.prefix}${classEntity.id}${data.postfix}',
                _paramAssignValueListProperties: _getAssignValueListProperties(model, data, classEntity),
              },
            ),
          );
          break;
      }
    }

    return items.join();
  }

  String _getAssignValueListProperties(DbModel model, GeneratorCsharp data, ClassMetaEntity classEntity) {
    final items = <String>[];
    for (final field in model.cache.getAllFields(classEntity)) {
      items.add(
        _assignValueRowTemplate.format(
          {
            _paramClassName: '${data.prefix}${classEntity.id}${data.postfix}',
            _paramPropertyName: field.id,
            _paramParseFunction: _getAssignValueFunction(model, data, classEntity, field).format({
              _paramPrefix: data.prefix,
              _paramPostfix: data.postfix,
            }),
          },
        ),
      );
    }

    return items.join();
  }

  String _getAssignValueFunction(DbModel model, GeneratorCsharp data, ClassMetaEntity classEntity, ClassMetaFieldDescription field) {
    final value = 'valuesById["${field.id}"]';

    switch (field.typeInfo.type) {
      case ClassFieldType.bool:
      case ClassFieldType.int:
      case ClassFieldType.long:
      case ClassFieldType.float:
      case ClassFieldType.double:
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
      case ClassFieldType.reference:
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
        return _getAssignSimpleValueFunction(model, data, field.typeInfo, value);

      case ClassFieldType.list:
        return 'ParseList(${value}, v => ${_getAssignSimpleValueFunction(model, data, field.valueTypeInfo!, 'v')}, emptyCollectionFactory, context)';

      case ClassFieldType.listInline:
        return 'ParseListInline(${value}, vs => ({${_paramPrefix}}${field.valueTypeInfo!.classId}{${_paramPostfix}})AssignValues(GetNewInstance("${field.valueTypeInfo!.classId}", null, instance.Id, context), objectsByIds, vs, emptyCollectionFactory, context), emptyCollectionFactory, context)';

      case ClassFieldType.set:
        return 'ParseHashSet(${value}, v => ${_getAssignSimpleValueFunction(model, data, field.valueTypeInfo!, 'v')}, emptyCollectionFactory, context)';

      case ClassFieldType.dictionary:
        return 'ParseDictionary(${value}, k => ${_getAssignSimpleValueFunction(model, data, field.keyTypeInfo!, 'k')}, v => ${_getAssignSimpleValueFunction(model, data, field.valueTypeInfo!, 'v')}, emptyCollectionFactory, context)';
    }
  }

  String _getAssignSimpleValueFunction(
    DbModel model,
    GeneratorCsharp data,
    ClassFieldDescriptionDataInfo type,
    String value,
  ) {
    switch (type.type) {
      case ClassFieldType.bool:
        return 'ParseBool(${value}, context)';

      case ClassFieldType.int:
        return 'ParseInt(${value}, context)';

      case ClassFieldType.long:
        return 'ParseLong(${value}, context)';

      case ClassFieldType.float:
        return 'ParseFloat(${value}, context)';

      case ClassFieldType.double:
        return 'ParseDouble(${value}, context)';

      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return 'ParseString(${value}, context)';

      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(type.classId!);
        final genericType = '${data.prefix}${type.classId}${data.postfix}';
        if (classEntity is ClassMetaEntityEnum) //
          return 'ParseEnum<${genericType}>(${value}, context)';
        return 'ParseReference<${genericType}>(${value}, objectsByIds, context)';

      case ClassFieldType.date:
        return 'ParseDate(${value}, context)';

      case ClassFieldType.duration:
        return 'ParseDuration(${value}, context)';

      case ClassFieldType.color:
        return 'ParseColor(${value}, context)';

      case ClassFieldType.vector2:
        return 'ParseVector2(${value}, context)';

      case ClassFieldType.vector2Int:
        return 'ParseVector2Int(${value}, context)';

      case ClassFieldType.vector3:
        return 'ParseVector3(${value}, context)';

      case ClassFieldType.vector3Int:
        return 'ParseVector3Int(${value}, context)';

      case ClassFieldType.vector4:
        return 'ParseVector4(${value}, context)';

      case ClassFieldType.vector4Int:
        return 'ParseVector4Int(${value}, context)';

      case ClassFieldType.rectangle:
        return 'ParseRectangle(${value}, context)';

      case ClassFieldType.rectangleInt:
        return 'ParseRectangleInt(${value}, context)';

      case ClassFieldType.list:
      case ClassFieldType.listInline:
      case ClassFieldType.set:
      case ClassFieldType.dictionary:
        throw Exception('Unexpected type "${type.type.name}"');
    }
  }

  String _getCloneProperty(ClassMetaFieldDescription field) {
    switch (field.typeInfo.type) {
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
      case ClassFieldType.reference:
      case ClassFieldType.color:
      case ClassFieldType.vector2:
      case ClassFieldType.vector2Int:
      case ClassFieldType.vector3:
      case ClassFieldType.vector3Int:
      case ClassFieldType.vector4:
      case ClassFieldType.vector4Int:
      case ClassFieldType.rectangle:
      case ClassFieldType.rectangleInt:
        return '';

      case ClassFieldType.list:
      case ClassFieldType.listInline:
      case ClassFieldType.set:
      case ClassFieldType.dictionary:
        return '.Clone()';
    }
  }

  String _getListItemsListAssignment(DbModel model, GeneratorCsharp data) {
    final classes = model.cache.allClasses.where((e) => e.exportList == true).map((e) => _listItemsListAssignmentRowTemplate.format({
          _paramClassName: e.id,
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramMetaEntityType: MetaEntityType.Class.name,
        }));

    final tables = model.cache.allDataTables.where((e) => e.exportList == true).map((e) => _listItemsListAssignmentRowTemplate.format({
          _paramClassName: e.id,
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramMetaEntityType: MetaEntityType.Table.name,
        }));

    return classes.concat(tables).join();
  }

  String _getListItemsListsDeclarations(DbModel model, GeneratorCsharp data) {
    final classes = model.cache.allClasses.where((e) => e.exportList == true).map((e) => _listItemsListDeclarationRowTemplate.format({
          _paramClassName: e.id,
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramMetaEntityType: MetaEntityType.Class.name,
        }));

    final tables = model.cache.allDataTables.where((e) => e.exportList == true).map((e) => _listItemsListDeclarationRowTemplate.format({
          _paramClassName: e.id,
          _paramPrefix: data.prefix,
          _paramPrefixInterface: data.prefixInterface,
          _paramPostfix: data.postfix,
          _paramMetaEntityType: MetaEntityType.Table.name,
        }));

    final result = classes.concat(tables).join();
    return '$result${result.isNotEmpty ? _defaultNewLine : ''}';
  }

  String _getTablesListDeclarations(DbModel model, GeneratorCsharp data) {
    final result = model.cache.allDataTables
        .map((e) => _tablesListDeclarationRowTemplate.format({
              _paramPrefix: data.prefix,
              _paramPostfix: data.postfix,
              _paramClassName: e.classId,
              _paramEntryName: e.id,
            }))
        .join();
    return '$result${result.isNotEmpty ? _defaultNewLine : ''}';
  }

  String _getTablesListAssignment(DbModel model, GeneratorCsharp data) {
    return model.cache.allDataTables
        .map((e) => _tablesListAssignmentRowTemplate.format({
              _paramPrefix: data.prefix,
              _paramPostfix: data.postfix,
              _paramClassName: e.classId,
              _paramEntryName: e.id,
            }))
        .join();
  }

  String _getTableClassMap(DbModel model, GeneratorCsharp data) {
    final items = <String>[];
    for (final table in model.cache.allDataTables) {
      items.add('                "${table.id}" => "${table.classId}",\n');
    }
    return items.join();
  }

  String _getFastListActivatorCases(DbModel model, GeneratorCsharp data) {
    final items = <String>[];

    for (final classEntity in model.cache.allClasses) {
      switch (classEntity.classType) {
        case ClassType.undefined:
        case ClassType.interface:
          items.add(
            _listActivatorCaseTemplate.format({
              _paramClassName: '${data.prefixInterface}${classEntity.id}${data.postfix}',
            }),
          );
          break;

        case ClassType.referenceType:
        case ClassType.valueType:
          items.add(
            _listActivatorCaseTemplate.format({
              _paramClassName: '${data.prefix}${classEntity.id}${data.postfix}',
            }),
          );
          break;
      }
    }

    items.add(
      _listActivatorCaseTemplate.format({
        _paramClassName: 'Base${data.prefix}Item${data.postfix}',
      }),
    );

    items.add(
      _listActivatorCaseTemplate.format({
        _paramClassName: 'IIdentifiable',
      }),
    );

    return items.join();
  }

  String _getTrimExcessCases(DbModel model, GeneratorCsharp data) {
    final items = <String>[];

    for (final classEntity in model.cache.allClasses) {
      switch (classEntity.classType) {
        case ClassType.undefined:
        case ClassType.interface:
          items.add(
            _trimExcessCaseTemplate.format({
              _paramClassName: '${data.prefixInterface}${classEntity.id}${data.postfix}',
            }),
          );
          break;

        case ClassType.referenceType:
        case ClassType.valueType:
          items.add(
            _trimExcessCaseTemplate.format({
              _paramClassName: '${data.prefix}${classEntity.id}${data.postfix}',
            }),
          );
          break;
      }
    }

    items.add(
      _trimExcessCaseTemplate.format({
        _paramClassName: 'Base${data.prefix}Item${data.postfix}',
      }),
    );

    items.add(
      _trimExcessCaseTemplate.format({
        _paramClassName: 'IIdentifiable',
      }),
    );

    return items.join();
  }

  Set<ClassMetaEntity> _getAllInterfaces(DbModel model, ClassMetaEntity classEntity) {
    final result = <ClassMetaEntity>{};

    void collectFrom(ClassMetaEntity entity) {
      final ifaces = model.cache.getParentInterfaces(entity);
      for (final iface in ifaces) {
        result.add(iface);
      }
    }

    collectFrom(classEntity);

    if (classEntity.classType != ClassType.valueType) {
      final parentClasses = model.cache.getParentClasses(classEntity);
      for (final parent in parentClasses) {
        collectFrom(parent);
      }
    }

    return result;
  }

  String _getParentTypesBody(DbModel model, GeneratorCsharp data, ClassMetaEntity classEntity) {
    final typeNames = <String>{};

    // 1. Current class
    typeNames.add('${data.prefix}${classEntity.id}${data.postfix}');

    // 2. Parent classes (if reference type)
    if (classEntity.classType != ClassType.valueType) {
      final parentClasses = model.cache.getParentClasses(classEntity);
      for (final parent in parentClasses) {
        typeNames.add('${data.prefix}${parent.id}${data.postfix}');
      }
    }

    // 3. All interfaces (direct and inherited from parent classes and parent interfaces)
    final allInterfaces = _getAllInterfaces(model, classEntity);
    for (final iface in allInterfaces) {
      typeNames.add('${data.prefixInterface}${iface.id}${data.postfix}');
    }

    // 4. BaseItem (only for reference types)
    if (classEntity.classType != ClassType.valueType) {
      typeNames.add('Base${data.prefix}Item${data.postfix}');
    }

    // 5. IIdentifiable
    typeNames.add('IIdentifiable');

    return typeNames.map((t) => '            typeof($t),').join(_defaultNewLine);
  }

  int _getMaxStructDepth(DbModel model, int maxAllowedDepth) {
    var depth = 0;
    for (var classEntry in model.cache.allClasses) {
      depth = max(depth, _getStructDepth(model, classEntry.id, 0, maxAllowedDepth));
    }
    return depth;
  }

  int _getStructDepth(DbModel model, String classId, int depth, int maxAllowedDepth) {
    if (depth >= maxAllowedDepth) return depth;

    final classEntity = model.cache.getEntity(classId);
    if (classEntity is ClassMetaEntity && classEntity.classType == ClassType.valueType) {
      depth++;
      final allFields = model.cache.getAllFieldsByClassId(classEntity.id);
      if (allFields != null) {
        final thisDepth = depth;
        for (final field in allFields) {
          if (field.typeInfo.classId != null) //
            depth = max(depth, _getStructDepth(model, field.typeInfo.classId!, thisDepth, maxAllowedDepth));
          if (field.keyTypeInfo?.classId != null) //
            depth = max(depth, _getStructDepth(model, field.keyTypeInfo!.classId!, thisDepth, maxAllowedDepth));
          if (field.valueTypeInfo?.classId != null) //
            depth = max(depth, _getStructDepth(model, field.valueTypeInfo!.classId!, thisDepth, maxAllowedDepth));
        }
      }
    }

    return depth;
  }

  final String _rootTemplate = //
      '''// This file was autogenerated via gceditor https://github.com/kennelken/gceditor_fl
// {${_paramDate}}
// by {${_paramUser}}
{${_paramHeaderComments}}

#pragma warning disable 0414, 0168, 0219, 1998, 0109, all
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;

{${_paramJsonImports}}#if UNITY_5_3_OR_NEWER
using UnityEngine;
using Rectangle = UnityEngine.Rect;
using RectangleInt = UnityEngine.RectInt;
#elif GODOT4_0_OR_GREATER
using Godot;
using Rectangle = Godot.Rect2;
using RectangleInt = Godot.Rect2I;
using Vector2Int = Godot.Vector2I;
using Vector3Int = Godot.Vector3I;
using Vector4Int = Godot.Vector4I;
#else
using System.Drawing;
using System.Numerics;
using RectangleInt = System.Drawing.Rectangle;
using Rectangle = System.Drawing.RectangleF;
#endif

{${_paramNamespaceStart}}
#region Interfaces
    public interface ICloneable<out T>
    {
        T Clone();
    }
#endregion
    public interface IIdentifiable
    {
        string Id { get; }
        bool IsGlobal { get; }
        bool IsValueType { get; }
        IReadOnlyList<Type> ParentTypes { get; }
    }

#region Root
    /// <summary>
    /// Autogenerated via gceditor
    /// </summary>
    public partial class {${_paramPrefix}}Root{${_paramPostfix}}
    {
        public string CreatedBy;
        public string CreationTime;

        private EmptyCollectionFactory _emptyCollectionFactory;

        public Dictionary<string, IIdentifiable> AllItems { get; internal set; }
        public Dictionary<Type, object> AllItemsByType { get; internal set; }

        public ItemsLists Lists { get; internal set; }
        public TablesList Tables { get; internal set; }
        public Dictionary<string, Dictionary<string, string>> PathByEnum { get; set; }
        public static {${_paramPrefix}}Root{${_paramPostfix}} Instance { get; private set; }

        public T Get<T>(string id) where T : IIdentifiable
        {
            if (AllItems.TryGetValue(id, out var item))
            {
                if (item is T value)
                    return value;

                throw new Exception(\$"Item with id='{id}' is not {typeof(T)}");
            }
            throw new Exception(\$"Could not find item with id '{id}'");
        }

        public List<T> Get<T>(IEnumerable<string> ids) where T : IIdentifiable
        {
            var result = new List<T>();
            foreach (var id in ids)
            {
                if (AllItems.TryGetValue(id, out var item))
                {
                    if (item is T value)
                    {
                        result.Add(value);
                    }
                    else
                    {
                        throw new Exception(\$"Item with id='{id}' is not {typeof(T)}");
                    }
                }
                else
                {
                    throw new Exception(\$"Could not find item with id '{id}'");
                }
            }
            return result;
        }

        public T GetOrDefault<T>(string id, T defaultValue = default) where T : IIdentifiable
        {
            if (AllItems.TryGetValue(id, out var item))
            {
                if (item is T value)
                    return value;

                throw new Exception(\$"Item with id='{id}' is not {typeof(T)}");
            }
            return defaultValue;
        }

        public List<T> GetOrDefault<T>(IEnumerable<string> ids) where T : IIdentifiable
        {
            var result = new List<T>();
            foreach (var id in ids)
            {
                if (AllItems.TryGetValue(id, out var item))
                {
                    if (item is T value)
                    {
                        result.Add(value);
                    }
                    else
                    {
                        throw new Exception(\$"Item with id='{id}' is not {typeof(T)}");
                    }
                }
            }
            return result;
        }

        public IReadOnlyList<T> GetAll<T>() where T : IIdentifiable
        {
            if (!AllItemsByType.TryGetValue(typeof(T), out var items))
            {
                items = _emptyCollectionFactory.List<T>();
                AllItemsByType[typeof(T)] = items;
            }
            return items as List<T>;
        }

        public IReadOnlyList<IIdentifiable> GetAll(Type type)
        {
            return GetAll<IIdentifiable>();
        }

        /// <summary>
        /// Supposed to be called only once when the model is parsed
        /// </summary>
        internal void Initialize(List<IIdentifiable> items)
        {
            Instance = this;
            _emptyCollectionFactory = new EmptyCollectionFactory();

            AllItems = new Dictionary<string, IIdentifiable>();
            AllItemsByType = new Dictionary<Type, object>();

            foreach (var item in items)
            {
                AllItems[item.Id] = item;

                foreach (var type in item.ParentTypes)
                {
                    if (!AllItemsByType.TryGetValue(type, out var listItemsByType))
                    {
                        listItemsByType = FastListFactory.CreateList(type);
                        AllItemsByType.Add(type, listItemsByType);
                    }
                    (listItemsByType as IList).Add(item);
                }
            }

            Lists = new ItemsLists(AllItems);

            AllItems.TrimExcess();
            AllItemsByType.TrimExcess();
            foreach (var list in AllItemsByType.Values)
            {
                FastListFactory.TrimExcess(list);
            }
        }

{${_paramGetPathByEnumOverloads}}    }

    public class ItemsLists
    {{${_paramListItemsListsDeclarations}}
        public ItemsLists(Dictionary<string, IIdentifiable> allItems)
        {{${_paramListItemsListsAssignment}}
        }
    }

    public class TablesList
    {{${_paramTablesListDeclarations}}
        public TablesList(Dictionary<string, List<IIdentifiable>> tables)
        {{${_paramTablesListAssignment}}
        }
    }
#endregion

#region Classes definitions
    public abstract partial class Base{${_paramPrefix}}Item{${_paramPostfix}} : IIdentifiable
    {
        public string Id { get; set; }
        public bool IsGlobal { get; set; }
        public virtual bool IsValueType => false;
        public abstract IReadOnlyList<Type> ParentTypes { get; }

        public virtual void OnParsed({${_paramPrefix}}Root{${_paramPostfix}} root, CacheRoot cache) {}
    }

{${_paramClasses}}
#endregion

#region Items lists
{${_paramItemsLists}}
#endregion

#region Empty Collections
    internal class EmptyCollectionFactory
    {
        private Dictionary<Type, object> _lists = new Dictionary<Type, object>();
        public List<T> List<T>()
        {
            if (!_lists.TryGetValue(typeof(T), out var list))
            {
                list = new List<T>();
                _lists[typeof(T)] = list;
            }
            return list as List<T>;
        }

        private Dictionary<Type, object> _hashsets = new Dictionary<Type, object>();
        public HashSet<T> HashSet<T>()
        {
            if (!_hashsets.TryGetValue(typeof(T), out var hashSet))
            {
                hashSet = new HashSet<T>();
                _hashsets[typeof(T)] = hashSet;
            }
            return hashSet as HashSet<T>;
        }

        private Dictionary<Type, Dictionary<Type, object>> _dictionaries = new Dictionary<Type, Dictionary<Type, object>>();
        public Dictionary<TKey, TValue> Dictionary<TKey, TValue>()
        {
            if (!_dictionaries.TryGetValue(typeof(TKey), out var dict))
            {
                dict = new Dictionary<Type, object>();
                _dictionaries[typeof(TKey)] = dict;
            }
            if (!dict.TryGetValue(typeof(TValue), out var dicts))
            {
                dicts = new Dictionary<TKey, TValue>();
                dict.Add(typeof(TValue), dicts);
            }
            return dicts as Dictionary<TKey, TValue>;
        }
    }
#endregion

    internal static class FastListFactory
    {
        public static object CreateList(Type type)
        {
            return type.Name switch
            {
{${_paramFastListActivatorCases}}                _ => throw new ArgumentException(\$"Unknown type {type.FullName}")
            };
        }

        public static void TrimExcess(object list)
        {
            switch (list)
            {
{${_paramTrimExcessCases}}                default: throw new ArgumentException(\$"Unexpected class {list?.GetType().FullName}");
            }
        }
    }

#region Geometry classes
#if !GODOT4_0_OR_GREATER
    #if UNITY_5_3_OR_NEWER
    #else
    public struct Vector2Int
    {
        public int X;
        public int Y;

        public Vector2Int(int x, int y)
        {
            X = x;
            Y = y;
        }
    }

    public struct Vector3Int
    {
        public int X;
        public int Y;
        public int Z;

        public Vector3Int(int x, int y, int z)
        {
            X = x;
            Y = y;
            Z = z;
        }
    }

    public struct RectInt
    {
        public Vector2Int Position;
        public Vector2Int Size;

        public RectInt(Vector2Int position, Vector2Int size)
        {
            Position = position;
            Size = size;
        }
    }
    #endif

    public struct Vector4Int
    {
        public int X;
        public int Y;
        public int Z;
        public int W;

        public Vector4Int(int x, int y, int z, int w)
        {
            X = x;
            Y = y;
            Z = z;
            W = w;
        }
    }
#endif
#endregion

{${_paramJsonParser}}

    public class CacheRoot
    {
        private Dictionary<object, object> _caches = new Dictionary<object, object>();

        public CacheRootItem<TKey, TValue> Get<TKey, TValue>(object key, Func<TKey, TValue> getCache, Action<CacheRootItem<TKey, TValue>> onCreated = null)
        {
            if (!_caches.TryGetValue(key, out var result))
            {
                var res = new CacheRootItem<TKey, TValue>(getCache);
                onCreated?.Invoke(res);
                _caches[key] = res;
                result = res;
            }
            return result as CacheRootItem<TKey, TValue>;
        }
    }

    public class CacheRootItem<TKey, TValue>
    {
        private readonly Dictionary<TKey, TValue> _values = new();
        private readonly Func<TKey, TValue> _getValue;

        private Func<ICollection<TKey>> _warmupKeys;
        private bool _warmedup;

        private Action _populateFunction;
        private bool _populated;

        public CacheRootItem(Func<TKey, TValue> getValue)
        {
            _getValue = getValue;
        }

        public CacheRootItem<TKey, TValue> WithWarmup(Func<ICollection<TKey>> keys, bool now = false)
        {
            _warmedup = false;
            _warmupKeys = keys;

            if (now)
            {
                WarmupIfNeeded();
            }

            return this;
        }

        public CacheRootItem<TKey, TValue> WithPopulate<TPopulate>(Func<ICollection<TPopulate>> source, Func<TPopulate, TKey> key, Func<TPopulate, TValue> value, bool now = false)
        {
            _populated = false;
            _populateFunction = () =>
            {
                foreach (var src in source.Invoke())
                {
                    _values[key(src)] = value(src);
                }
            };

            if (now)
            {
                PopulateIfNeeded();
            }
            return this;
        }

        private void WarmupIfNeeded()
        {
            if (_warmupKeys == null || _warmedup)
                return;

            foreach (var key in _warmupKeys.Invoke())
            {
                DoGet(key);
            }
            _warmedup = true;
        }

        private void PopulateIfNeeded()
        {
            if (_populateFunction == null || _populated)
                return;

            _populateFunction.Invoke();
            _populated = true;
        }

        public TValue this[TKey key] => Get(key);

        public TValue Get(TKey key)
        {
            PopulateIfNeeded();
            WarmupIfNeeded();

            return DoGet(key);
        }

        protected TValue DoGet(TKey key)
        {
            if (!_values.TryGetValue(key, out var value))
            {
                value = _getValue(key);
                _values[key] = value;
            }
            return value;
        }

        public void Clear(bool full = false)
        {
            _values.Clear();
            _warmedup = false;
            _populated = false;

            if (full)
            {
                _warmupKeys = null;
                _populateFunction = null;
            }
        }
    }
#pragma warning restore 0414, 0168, 0219, 1998, 0109, all{${_paramNamespaceEnd}}''';

  final String _enumTemplate = '''    /// <summary>
{${_paramClassDescription}}
    /// </summary>
    public enum {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}
    {{${_paramEnumBody}}
    }''';

  final String _classTemplate = '''    /// <summary>
{${_paramClassDescription}}
    /// </summary>
    public partial class {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} {${_paramParentClass}} ICloneable<{${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}>{${_paramParentInterfaces}}
    {{${_paramPropertiesBody}}

        private static readonly Type[] _parentTypes = new Type[]
        {
{${_paramParentTypesBody}}
        };
        public override IReadOnlyList<Type> ParentTypes => _parentTypes;

        /// <summary>
        /// Clone of the item. Warning: references to the model entities are not copied!
        /// </summary>
        public new {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} Clone()
        {
            {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} result = new {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}
            {
                Id = Id,
                IsGlobal = IsGlobal,{${_methodCloneBody}}
            };
            CloneCustom(result);
            return result;
        }

        public override string ToString()
        {
            return \$"{{{${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}}} {{Id: {Id}}}";
        }

        public override void OnParsed({${_paramPrefix}}Root{${_paramPostfix}} root, CacheRoot cache)
        {
            base.OnParsed(root, cache);
            OnParsedImplementation(root, cache);
        }

        partial void CloneCustom({${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} to);
        partial void OnParsedImplementation({${_paramPrefix}}Root{${_paramPostfix}} root, CacheRoot cache);
    }''';

  final String _interfaceTemplate = '''    /// <summary>
{${_paramClassDescription}}
    /// </summary>
    public partial interface {${_paramPrefixInterface}}{${_paramClass}}{${_paramPostfix}}{${_paramParentInterfaces}}
    {{${_paramPropertiesBody}}
    }''';

  final String _classItemsListTemplate =
      '''    public partial class {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}{${_paramMetaEntityType}}${_itemsListSuffix}
    {{${_paramItemsListPropertiesList}}

        public {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}{${_paramMetaEntityType}}${_itemsListSuffix}(Dictionary<string, IIdentifiable> allItems)
        {{${_paramItemsListConstructorList}}
        }
    }''';

  final String _paramItemsListPropertyEntryTemplate = '''

        public {${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}} {${_paramEntryName}} { get; }''';
  final String _paramItemsListConstructorEntryTemplate = '''

            if (allItems.TryGetValue("{${_paramEntryName}}", out var {${_paramEntryName}}Value)) {${_paramEntryName}} = ({${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}}){${_paramEntryName}}Value;''';

  final String _structTemplate = '''    /// <summary>
{${_paramClassDescription}}
    /// </summary>
    public partial struct {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} : IIdentifiable, ICloneable<{${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}>{${_paramParentInterfaces}}
    {
        public string Id { get; set; }
        public bool IsGlobal { get; set; }
        public readonly bool IsValueType => true;

        private static readonly Type[] _parentTypes = new Type[]
        {
{${_paramParentTypesBody}}
        };
        public readonly IReadOnlyList<Type> ParentTypes => _parentTypes;{${_paramPropertiesBody}}

        /// <summary>
        /// Deep clone of the item
        /// </summary>
        public {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} Clone()
        {
            return this;
        }

        public bool Equals({${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} other)
        {
            return true{${_paramListStructEquals}};
        }

        public override bool Equals(object obj)
        {
            return obj is {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} other && Equals(other);
        }

        public override int GetHashCode()
        {
            return HashCode.Combine(Id, IsGlobal{${_paramListStructGetHashCode}});
        }

        public static bool operator ==({${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} a, {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} b)
        {
            return a.Equals(b);
        }

        public static bool operator !=({${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} a, {${_paramPrefix}}{${_paramClass}}{${_paramPostfix}} b)
        {
            return !(a == b);
        }

        public override string ToString()
        {
            return \$"{{{${_paramPrefix}}{${_paramClass}}{${_paramPostfix}}}} {{Id: {Id}}}";
        }
    }''';

  final String _structEqualsTemplate = '''

                   && {${_paramPropertyName}} == other.{${_paramPropertyName}}''';
  final String _classPropertyTemplate = '''{${_paramPropertySummary}}
        {${_paramPropertyAccessLevel}}{${_paramPropertyType}} {${_paramPropertyName}} { get; set; }''';

  final String _copyRowTemplate = '''${_defaultNewLine}                {${_paramPropertyName}} = {${_paramPropertyName}}{${_paramCloneProperty}},''';
  final String _enumRowTemplate = '''{${_paramPropertySummary}}
        {${_paramPropertyName}},''';

  final _getNewInstanceRowTemplate = '''

                case "{${_paramClassName}}":
                    return new {${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}} { Id = id, IsGlobal = isGlobal };
  ''';

  final String _assignValueCaseTemplate = '''

                    case {${_paramClassName}} {${_paramClassName}}:{${_paramAssignValueListProperties}}
                        return {${_paramClassName}};
''';

  final String _assignValueRowTemplate = '''

                        if (HasField(valuesById, "{${_paramPropertyName}}", instance, context))
                            {${_paramClassName}}.{${_paramPropertyName}} = {${_paramParseFunction}};''';

  final String _listItemsListAssignmentRowTemplate = '''

            {${_paramClassName}} = new {${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}}{${_paramMetaEntityType}}${_itemsListSuffix}(allItems);''';

  final String _listItemsListDeclarationRowTemplate = '''

        public {${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}}{${_paramMetaEntityType}}${_itemsListSuffix} {${_paramClassName}} { get; }''';

  final String _tablesListDeclarationRowTemplate = '''

        public List<{${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}}> {${_paramEntryName}} { get; }''';
  final String _tablesListAssignmentRowTemplate = '''

            var {${_paramEntryName}}List = tables["{${_paramEntryName}}"];
            {${_paramEntryName}} = new List<{${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}}>({${_paramEntryName}}List.Count);
            foreach (var item in {${_paramEntryName}}List)
                {${_paramEntryName}}.Add(({${_paramPrefix}}{${_paramClassName}}{${_paramPostfix}})item);''';

  final String _listActivatorCaseTemplate = '''
                "{${_paramClassName}}" => (object)new List<{${_paramClassName}}>(),
''';

  final String _trimExcessCaseTemplate = '''
                case List<{${_paramClassName}}> l: l.TrimExcess(); break;
''';

  final String _parserTemplate = //
      '''#region JSON
    public class ParserContext
    {
        public Action<ErrorData> OnError { get; set; }

        /// <summary>What is being read, to tell where a problem is.</summary>
        public string Location { get; set; }

        public ParserContext(Action<ErrorData> onError = null)
        {
            OnError = onError ?? {${_paramPrefix}}Root{${_paramPostfix}}.DefaultOnError;
        }

        public void LogError(string message, IIdentifiable entity = null, Exception exception = null)
        {
            if (!string.IsNullOrEmpty(Location))
                message = \$"{Location}: {message}";
            OnError?.Invoke(new ErrorData(entity, exception, message));
        }
    }

    public partial class {${_paramPrefix}}Root{${_paramPostfix}}
    {
        public static void DefaultOnError(ErrorData error)
        {
            var message = error?.Message ?? error?.Exception?.Message;
#if UNITY_5_3_OR_NEWER
            Debug.LogError(message);
#elif GODOT4_0_OR_GREATER
            GD.PrintErr(message);
#else
            Console.Error.WriteLine(\$"[ERROR] {message}");
#endif
        }

        public static {${_paramPrefix}}Root{${_paramPostfix}} Parse(string jsonText, {${_paramPrefix}}Root{${_paramPostfix}} root = null, Action<ErrorData> onError = null, ParserContext context = null)
        {
            context ??= new ParserContext(onError);
            if (onError != null && context.OnError == null)
                context.OnError = onError;

            context.Location = null;
            _inlineItemsCounter.Clear();

            if (string.IsNullOrEmpty(jsonText))
            {
                context.LogError("jsonText is null or empty");
                return root;
            }

            EmptyCollectionFactory emptyCollectionFactory = new EmptyCollectionFactory();

            var objectsByIds = new Dictionary<string, IIdentifiable>();
            var valuesByIds = new Dictionary<string, Dictionary<string, object>>();
            var tables = new Dictionary<string, List<IIdentifiable>>();

            JsonRoot jsonRoot;
            try
            {
#if UNITY_5_3_OR_NEWER
                jsonRoot = JsonConvert.DeserializeObject<JsonRoot>(jsonText);
#else
                jsonRoot = JsonSerializer.Deserialize<JsonRoot>(jsonText, new JsonSerializerOptions { IncludeFields = true, TypeInfoResolver = JsonRootSourceGenerationContext.Default });
#endif
            }
            catch (Exception ex)
            {
                context.LogError(\$"Failed to deserialize json: {ex.Message}", null, ex);
                return root;
            }

            if (jsonRoot == null || jsonRoot.tables == null)
            {
                context.LogError("Deserialized json root or tables is null");
                return root;
            }

            foreach (var tableName in new string[] {{${_paramTableNames}} })
            {
                if (!jsonRoot.tables.TryGetValue(tableName, out var rows) || rows == null)
                {
                    context.LogError(\$"The table '{tableName}' is missing");
                    jsonRoot.tables[tableName] = new List<Dictionary<string, object>>();
                }
            }

            foreach (var tableEntry in jsonRoot.tables)
            {
                var className = GetTableClass(tableEntry.Key, context);
                if (className == null)
                    continue;

                var listItems = tableEntry.Value;
                if (listItems == null)
                    continue;

                var tableItems = new List<IIdentifiable>(listItems.Count);
                for (var i = 0; i < listItems.Count; i++)
                {
                    var item = listItems[i];
                    if (item == null)
                    {
                        context.LogError(\$"Row {i} of the table '{tableEntry.Key}' is not an object");
                        continue;
                    }

                    var instance = GetNewInstance(className, item, null, context);
                    if (instance == null)
                        continue;

                    objectsByIds[instance.Id] = instance;
                    valuesByIds[instance.Id] = item;
                    tableItems.Add(instance);
                }
                tableItems.TrimExcess();
                tables[tableEntry.Key] = tableItems;
            }
            tables.TrimExcess();

            var allStructs = new List<string>();
            var allClasses = new List<string>();
            foreach (var kvp in objectsByIds)
            {
                if (kvp.Value.IsValueType)
                    allStructs.Add(kvp.Key);
                else
                    allClasses.Add(kvp.Key);
            }

            var maxStructDepth = {${_paramMaxStructDepth}};
            for (var i = 0; i < maxStructDepth; i++)
            {
                foreach (var objectId in allStructs)
                    objectsByIds[objectId] = AssignValues(objectsByIds[objectId], objectsByIds, valuesByIds[objectId], emptyCollectionFactory, context);
            }
            foreach (var objectId in allClasses)
                objectsByIds[objectId] = AssignValues(objectsByIds[objectId], objectsByIds, valuesByIds[objectId], emptyCollectionFactory, context);

            context.Location = null;
            // The tables were filled before the values were assigned, and a struct there is a copy.
            foreach (var tableItems in tables.Values)
                for (var i = 0; i < tableItems.Count; i++)
                    tableItems[i] = objectsByIds[tableItems[i].Id];

            try
            {
                root ??= new {${_paramPrefix}}Root{${_paramPostfix}}();
                root.CreatedBy = jsonRoot.generationUser;
                root.CreationTime = jsonRoot.generationDate;
                root.Initialize(new List<IIdentifiable>(objectsByIds.Values));
                root.Tables = new TablesList(tables);
                root.PathByEnum = jsonRoot.pathByEnum ?? new Dictionary<string, Dictionary<string, string>>();

                var cache = new CacheRoot();

                foreach (var objectId in allClasses)
                    (objectsByIds[objectId] as Base{${_paramPrefix}}Item{${_paramPostfix}})?.OnParsed(root, cache);
            }
            catch (Exception ex)
            {
                context.LogError(\$"Error during post-parse initialization: {ex.Message}", null, ex);
            }

            _inlineItemsCounter.Clear();

            return root;
        }

#if UNITY_5_3_OR_NEWER
#else
        [JsonSerializable(typeof(JsonRoot)), JsonSourceGenerationOptions(WriteIndented = true)]
        internal partial class JsonRootSourceGenerationContext : JsonSerializerContext
        {
        }
#endif

        public class JsonRoot
        {
            public string generationDate;
            public string generationUser;
            public Dictionary<string, List<Dictionary<string, object>>> tables;
            public Dictionary<string, Dictionary<string, string>> pathByEnum;
        }

        private static IIdentifiable GetNewInstance(string className, Dictionary<string, object> item, string ownerId = null, ParserContext context = null)
        {
#if UNITY_5_3_OR_NEWER
            var id = item?.GetValueOrDefault("id") as string ?? GetInlineRowId(ownerId);
#else
            var id = item != null && item.TryGetValue("id", out var idValue) && ((JsonElement)idValue).ValueKind == JsonValueKind.String ? ((JsonElement)idValue).GetString() : GetInlineRowId(ownerId);
#endif
            var isGlobal = item?.ContainsKey("id") == true;

            switch (className)
            {{${_paramListInstantiate}}
                default:
                    context?.LogError(\$"Can not create a new instance of an unexpected class '{className}'");
                    return null;
            }
        }

        private static string GetTableClass(string tableId, ParserContext context)
        {
            var className = tableId switch
            {
{${_paramTableClassMap}}                _ => null
            };
            if (className == null)
            {
                context?.LogError(\$"Unknown table '{tableId}'");
            }
            return className;
        }

        private static Dictionary<string, int> _inlineItemsCounter = new();
        private static string GetInlineRowId(string ownerId)
        {
            _inlineItemsCounter.TryGetValue(ownerId, out var i);
            _inlineItemsCounter[ownerId] = i + 1;
            return \$"{ownerId}#{i:000}";
        }

        private static IIdentifiable AssignValues(IIdentifiable instance, Dictionary<string, IIdentifiable> objectsByIds, Dictionary<string, object> valuesById, EmptyCollectionFactory emptyCollectionFactory, ParserContext context)
        {
            try
            {
                switch (instance)
                {{${_paramAssignValueCases}}
                    default:
                        break;
                }
            }
            catch (Exception e)
            {
                context?.LogError(\$"Could not assign values for {instance}: {e.Message}", instance, e);
            }

            return instance;
        }

#region Parse
        private static bool HasField(Dictionary<string, object> valuesById, string field, IIdentifiable instance, ParserContext context)
        {
            context.Location = \$"{instance.Id}.{field}";
            if (valuesById.TryGetValue(field, out var value) && value != null)
                return true;

            context.LogError("The field is missing");
            return false;
        }

        private static Dictionary<TKey, TValue> ParseDictionary<TKey, TValue>(
            object values,
            Func<object, TKey> getKey,
            Func<object, TValue> getValue,
            EmptyCollectionFactory emptyCollectionFactory,
            ParserContext context
        )
        {
#if UNITY_5_3_OR_NEWER
            var dictionary = values as JObject;
            if (dictionary == null)
                context.LogError(\$"Expected an object, found '{values}'");
            if (dictionary == null)
                return emptyCollectionFactory.Dictionary<TKey, TValue>();

            var result = new Dictionary<TKey, TValue>();
            foreach (var property in dictionary.Properties())
            {
                result[getKey(property.Name)] = getValue(property.Value);
            }
#else
            if (values == null || ((JsonElement)values).ValueKind != JsonValueKind.Object)
                context.LogError(\$"Expected an object, found '{values}'");
            if (values == null || ((JsonElement)values).ValueKind != JsonValueKind.Object)
                return emptyCollectionFactory.Dictionary<TKey, TValue>();

            var result = new Dictionary<TKey, TValue>();
            foreach (var element in ((JsonElement)values).EnumerateObject())
            {
              result[getKey(element.Name)] = getValue(element.Value);
            }
#endif
            return result;
        }

        private static List<T> ParseListInline<T>(
            object values,
            Func<Dictionary<string, object>, T> getValue,
            EmptyCollectionFactory emptyCollectionFactory,
            ParserContext context
        )
        {
#if UNITY_5_3_OR_NEWER
            var array = values as JArray;
            if (array == null)
                context.LogError(\$"Expected a list, found '{values}'");
            if (array == null || array.Count <= 0)
                return emptyCollectionFactory.List<T>();

            var result = new List<T>();
            foreach (JToken jsonValue in array)
            {
                if (jsonValue.Type != JTokenType.Object)
                {
                    context.LogError(\$"Expected an object, found '{jsonValue}'");
                    continue;
                }
                var value = jsonValue.ToObject<Dictionary<string, object>>();
                result.Add(getValue(value));
            }
#else
            if (values == null || ((JsonElement)values).ValueKind != JsonValueKind.Array)
                context.LogError(\$"Expected a list, found '{values}'");
            if (values == null || ((JsonElement)values).ValueKind != JsonValueKind.Array || ((JsonElement)values).GetArrayLength() <= 0)
                return emptyCollectionFactory.List<T>();

            var result = new List<T>();
            foreach (var element in ((JsonElement)values).EnumerateArray())
            {
                if (element.ValueKind != JsonValueKind.Object)
                {
                    context.LogError(\$"Expected an object, found '{element}'");
                    continue;
                }
                var inlineValues = new Dictionary<string, object>();
                foreach (var prop in element.EnumerateObject())
                    inlineValues[prop.Name] = prop.Value as object;
                result.Add(getValue(inlineValues));
            }
#endif
            return result;
        }

        private static List<T> ParseList<T>(
            object values,
            Func<object, T> getValue,
            EmptyCollectionFactory emptyCollectionFactory,
            ParserContext context
        )
        {
#if UNITY_5_3_OR_NEWER
            var array = values as JArray;
            if (array == null)
                context.LogError(\$"Expected a list, found '{values}'");
            if (array == null || array.Count <= 0)
                return emptyCollectionFactory.List<T>();

            var result = new List<T>(array.Count);
            foreach (var value in array)
                result.Add(getValue(value.Value<string>()));

#else
            if (values == null || ((JsonElement)values).ValueKind != JsonValueKind.Array)
                context.LogError(\$"Expected a list, found '{values}'");
            if (values == null || ((JsonElement)values).ValueKind != JsonValueKind.Array || ((JsonElement)values).GetArrayLength() <= 0)
                return emptyCollectionFactory.List<T>();

            var result = new List<T>();
            foreach (var element in ((JsonElement)values).EnumerateArray())
                result.Add(getValue(element));
#endif
            return result;
        }

        private static HashSet<T> ParseHashSet<T>(
            object values,
            Func<object, T> getValue,
            EmptyCollectionFactory emptyCollectionFactory,
            ParserContext context
        )
        {
            return new HashSet<T>(ParseList<T>(values, getValue, emptyCollectionFactory, context));
        }

        private static bool ParseBool(object value, ParserContext context)
        {
#if !UNITY_5_3_OR_NEWER
            if (value is string keyText && bool.TryParse(keyText, out var keyValue))
                return keyValue;
            if (value is JsonElement je && (je.ValueKind == JsonValueKind.True || je.ValueKind == JsonValueKind.False))
                return je.GetBoolean();
#else
            if (value is bool boolValue)
                return boolValue;
#endif
            var number = ParseInt(value, context);
            if (number != 0 && number != 1)
                context?.LogError(\$"[ParseBool] Failed to parse bool from '{value}'");
            return number == 1;
        }

        private static int ParseInt(object value, ParserContext context)
        {
            try
            {
                if (value is string key)
                    return int.Parse(key, CultureInfo.InvariantCulture);
#if UNITY_5_3_OR_NEWER
                if ((value is double || value is float) && Convert.ToDouble(value) % 1 != 0)
                    context?.LogError(\$"[ParseInt] Failed to parse a whole number from '{value}'");
                return Convert.ToInt32(value, CultureInfo.InvariantCulture);
#else
                return ((JsonElement)value).GetInt32();
#endif
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseInt] Failed to parse int from '{value}': {ex.Message}");
                return default;
            }
        }

        private static long ParseLong(object value, ParserContext context)
        {
            try
            {
                if (value is string key)
                    return long.Parse(key, CultureInfo.InvariantCulture);
#if UNITY_5_3_OR_NEWER
                if ((value is double || value is float) && Convert.ToDouble(value) % 1 != 0)
                    context?.LogError(\$"[ParseLong] Failed to parse a whole number from '{value}'");
                return Convert.ToInt64(value, CultureInfo.InvariantCulture);
#else
                return ((JsonElement)value).GetInt64();
#endif
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseLong] Failed to parse long from '{value}': {ex.Message}");
                return default;
            }
        }

        private static float ParseFloat(object value, ParserContext context)
        {
            try
            {
                if (value is string key)
                    return float.Parse(key, CultureInfo.InvariantCulture);
#if UNITY_5_3_OR_NEWER
                return Convert.ToSingle(value, CultureInfo.InvariantCulture);
#else
                return ((JsonElement)value).GetSingle();
#endif
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseFloat] Failed to parse float from '{value}': {ex.Message}");
                return default;
            }
        }

        private static double ParseDouble(object value, ParserContext context)
        {
            try
            {
                if (value is string key)
                    return double.Parse(key, CultureInfo.InvariantCulture);
#if UNITY_5_3_OR_NEWER
                return Convert.ToDouble(value, CultureInfo.InvariantCulture);
#else
                return ((JsonElement)value).GetDouble();
#endif
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseDouble] Failed to parse double from '{value}': {ex.Message}");
                return default;
            }
        }

        private static string ParseString(object value, ParserContext context)
        {
            if (value is string text)
                return text;
#if UNITY_5_3_OR_NEWER
            if (value is JValue token && (token.Type == JTokenType.String || token.Type == JTokenType.Date))
                return Convert.ToString(token.Value, CultureInfo.InvariantCulture);
            if (value is DateTime)
                return Convert.ToString(value, CultureInfo.InvariantCulture);
#else
            if (value is JsonElement element && element.ValueKind == JsonValueKind.String)
                return element.GetString();
#endif
            context?.LogError(\$"Expected a string, found '{value}'");
            return "";
        }

        private static T ParseReference<T>(object value, Dictionary<string, IIdentifiable> objectsByIds, ParserContext context) where T : IIdentifiable
        {
            var id = ParseString(value, context);
            if (string.IsNullOrEmpty(id))
                return default;

            if (objectsByIds.TryGetValue(id, out var instance))
                return (T)instance;

            context?.LogError(\$"[ParseReference] Could not find object with id '{id}' of type {typeof(T).Name}");
            return default;
        }

        private static T ParseEnum<T>(object value, ParserContext context)
        {
            var id = ParseString(value, context);
            if (string.IsNullOrEmpty(id) && Enum.GetNames(typeof(T)).Length == 0)
                return default;

            try
            {
                if (Array.IndexOf(Enum.GetNames(typeof(T)), id) < 0)
                    throw new ArgumentException("There is no such value");
                return (T)Enum.Parse(typeof(T), id);
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseEnum] Failed to parse enum {typeof(T).Name} from '{id}': {ex.Message}");
                return default;
            }
        }

        private static DateTime ParseDate(object value, ParserContext context)
        {
#if UNITY_5_3_OR_NEWER
#else
            if (value is JsonElement je && je.ValueKind == JsonValueKind.Number)
                return DateTimeOffset.FromUnixTimeMilliseconds(je.GetInt64()).UtcDateTime;
#endif
            var date = ParseString(value, context);

            if (long.TryParse(date, out var ms))
                return DateTimeOffset.FromUnixTimeMilliseconds(ms).UtcDateTime;

            context?.LogError(\$"[ParseDate] Failed to parse DateTime from '{date}'");
            return default;
        }

        private static TimeSpan ParseDuration(object value, ParserContext context)
        {
#if UNITY_5_3_OR_NEWER
#else
            if (value is JsonElement je && je.ValueKind == JsonValueKind.Number)
                return TimeSpan.FromMilliseconds(je.GetInt64());
#endif
            var duration = ParseString(value, context);

            if (long.TryParse(duration, out var ms))
                return TimeSpan.FromMilliseconds(ms);

            context?.LogError(\$"[ParseDuration] Failed to parse TimeSpan from '{duration}'");
            return default;
        }

        private static string[] GetVectorParts(object value, ParserContext context)
        {
            if (value == null)
                return Array.Empty<string>();
#if !UNITY_5_3_OR_NEWER
            if (value is JsonElement element && element.ValueKind == JsonValueKind.Array)
            {
                var result = new string[element.GetArrayLength()];
                var i = 0;
                foreach (var item in element.EnumerateArray())
                {
                    result[i++] = item.ToString();
                }
                return result;
            }
#endif
            if (value is System.Collections.IList list)
            {
                var result = new string[list.Count];
                for (var i = 0; i < list.Count; i++)
                    result[i] = Convert.ToString(list[i], CultureInfo.InvariantCulture) ?? "";
                return result;
            }
            var s = ParseString(value, context);
            return string.IsNullOrEmpty(s) ? Array.Empty<string>() : s.Split(';');
        }

        private static Vector2 ParseVector2(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 2)
            {
                context?.LogError(\$"[ParseVector2] Failed to parse Vector2 from '{value}': expected 2 components");
                return default;
            }

            try
            {
                return new Vector2(
                    float.Parse(parts[0], CultureInfo.InvariantCulture),
                    float.Parse(parts[1], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseVector2] Failed to parse Vector2 from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Vector2Int ParseVector2Int(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 2)
            {
                context?.LogError(\$"[ParseVector2Int] Failed to parse Vector2Int from '{value}': expected 2 components");
                return default;
            }

            try
            {
                return new Vector2Int(
                    int.Parse(parts[0], CultureInfo.InvariantCulture),
                    int.Parse(parts[1], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseVector2Int] Failed to parse Vector2Int from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Vector3 ParseVector3(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 3)
            {
                context?.LogError(\$"[ParseVector3] Failed to parse Vector3 from '{value}': expected 3 components");
                return default;
            }

            try
            {
                return new Vector3(
                    float.Parse(parts[0], CultureInfo.InvariantCulture),
                    float.Parse(parts[1], CultureInfo.InvariantCulture),
                    float.Parse(parts[2], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseVector3] Failed to parse Vector3 from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Vector3Int ParseVector3Int(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 3)
            {
                context?.LogError(\$"[ParseVector3Int] Failed to parse Vector3Int from '{value}': expected 3 components");
                return default;
            }

            try
            {
                return new Vector3Int(
                    int.Parse(parts[0], CultureInfo.InvariantCulture),
                    int.Parse(parts[1], CultureInfo.InvariantCulture),
                    int.Parse(parts[2], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseVector3Int] Failed to parse Vector3Int from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Vector4 ParseVector4(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 4)
            {
                context?.LogError(\$"[ParseVector4] Failed to parse Vector4 from '{value}': expected 4 components");
                return default;
            }

            try
            {
                return new Vector4(
                    float.Parse(parts[0], CultureInfo.InvariantCulture),
                    float.Parse(parts[1], CultureInfo.InvariantCulture),
                    float.Parse(parts[2], CultureInfo.InvariantCulture),
                    float.Parse(parts[3], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseVector4] Failed to parse Vector4 from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Vector4Int ParseVector4Int(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 4)
            {
                context?.LogError(\$"[ParseVector4Int] Failed to parse Vector4Int from '{value}': expected 4 components");
                return default;
            }

            try
            {
                return new Vector4Int(
                    int.Parse(parts[0], CultureInfo.InvariantCulture),
                    int.Parse(parts[1], CultureInfo.InvariantCulture),
                    int.Parse(parts[2], CultureInfo.InvariantCulture),
                    int.Parse(parts[3], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseVector4Int] Failed to parse Vector4Int from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Rectangle ParseRectangle(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 4)
            {
                context?.LogError(\$"[ParseRectangle] Failed to parse Rectangle from '{value}': expected 4 components");
                return default;
            }

            try
            {
                return new Rectangle(
                    float.Parse(parts[0], CultureInfo.InvariantCulture),
                    float.Parse(parts[1], CultureInfo.InvariantCulture),
                    float.Parse(parts[2], CultureInfo.InvariantCulture),
                    float.Parse(parts[3], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseRectangle] Failed to parse Rectangle from '{value}': {ex.Message}");
                return default;
            }
        }

        private static RectangleInt ParseRectangleInt(object value, ParserContext context)
        {
            var parts = GetVectorParts(value, context);
            if (parts.Length != 4)
            {
                context?.LogError(\$"[ParseRectangleInt] Failed to parse RectangleInt from '{value}': expected 4 components");
                return default;
            }

            try
            {
                return new RectangleInt(
                    int.Parse(parts[0], CultureInfo.InvariantCulture),
                    int.Parse(parts[1], CultureInfo.InvariantCulture),
                    int.Parse(parts[2], CultureInfo.InvariantCulture),
                    int.Parse(parts[3], CultureInfo.InvariantCulture)
                );
            }
            catch (Exception ex)
            {
                context?.LogError(\$"[ParseRectangleInt] Failed to parse RectangleInt from '{value}': {ex.Message}");
                return default;
            }
        }

        private static Color ParseColor(object value, ParserContext context)
        {
            var argb = ParseLong(value, context);
            var alpha = (int)((argb >> 24) & 0xFF);
            var red = (int)((argb >> 16) & 0xFF);
            var green = (int)((argb >> 8) & 0xFF);
            var blue = (int)(argb & 0xFF);
#if UNITY_5_3_OR_NEWER || GODOT4_0_OR_GREATER
            return new Color(red / 255f, green / 255f, blue / 255f, alpha / 255f);
#else
            return Color.FromArgb(alpha, red, green, blue);
#endif
        }
#endregion
    }

{${_paramExtensionsClass}}
    public class ErrorData
    {
        public IIdentifiable Entity { get; }
        public Exception Exception { get; }
        public string Message { get; }

        public ErrorData(IIdentifiable entity, Exception exception, string message)
        {
            Entity = entity;
            Exception = exception;
            Message = message;
        }
    }
#endregion''';

  String _escapeCsharpString(String s) {
    return s
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '\\r')
        .replaceAll('\t', '\\t')
        .replaceAll('\x00', '\\0');
  }

  String _formatCsharpFloat(dynamic value) {
    final d = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0.0;
    if (d.isNaN || d.isInfinite) return '0.0';
    return d.toString();
  }

  int _parseIntVal(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  bool _parseBoolVal(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value == 1;
    final s = value?.toString().toLowerCase() ?? '';
    return s == 'true' || s == '1';
  }

  String _getCsharpTypeName(DbModel model, GeneratorCsharp data, ClassFieldDescriptionDataInfo typeInfo) {
    switch (typeInfo.type) {
      case ClassFieldType.bool:
        return 'bool';
      case ClassFieldType.int:
        return 'int';
      case ClassFieldType.long:
        return 'long';
      case ClassFieldType.float:
        return 'float';
      case ClassFieldType.double:
        return 'double';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return 'string';
      case ClassFieldType.date:
        return 'DateTime';
      case ClassFieldType.duration:
        return 'TimeSpan';
      case ClassFieldType.color:
        return 'Color';
      case ClassFieldType.vector2:
        return 'Vector2';
      case ClassFieldType.vector2Int:
        return 'Vector2Int';
      case ClassFieldType.vector3:
        return 'Vector3';
      case ClassFieldType.vector3Int:
        return 'Vector3Int';
      case ClassFieldType.vector4:
        return 'Vector4';
      case ClassFieldType.vector4Int:
        return 'Vector4Int';
      case ClassFieldType.rectangle:
        return 'Rectangle';
      case ClassFieldType.rectangleInt:
        return 'RectangleInt';
      case ClassFieldType.reference:
        final entity = model.cache.getEntity(typeInfo.classId!);
        if (entity is ClassMetaEntityEnum) {
          return '${data.prefix}${typeInfo.classId}${data.postfix}';
        }
        if (entity is ClassMetaEntity && entity.classType == ClassType.interface) {
          return '${data.prefixInterface}${typeInfo.classId}${data.postfix}';
        }
        return '${data.prefix}${typeInfo.classId}${data.postfix}';
      default:
        return 'object';
    }
  }

  String? _findEmbeddedRowVar(
    DbModel model,
    String targetClassId,
    String? refId,
    Map<String, Map<String, String>> rowVarsByClassAndId,
  ) {
    if (refId == null || refId.isEmpty) return null;
    final direct = rowVarsByClassAndId[targetClassId]?[refId];
    if (direct != null) return direct;

    final targetEntity = model.cache.getEntity(targetClassId) as ClassMetaEntity?;
    if (targetEntity == null) return null;

    for (final cls in model.cache.allClasses) {
      if (cls.classType != ClassType.referenceType) continue;
      if (model.cache.getParentClasses(cls).any((p) => p.id == targetClassId) ||
          _getAllInterfaces(model, cls).any((i) => i.id == targetClassId)) {
        final found = rowVarsByClassAndId[cls.id]?[refId];
        if (found != null) return found;
      }
    }
    return null;
  }

  String _formatEmbeddedCsharpSimpleValue(
    DbModel model,
    GeneratorCsharp data,
    ClassFieldDescriptionDataInfo typeInfo,
    dynamic rawValue,
    Map<String, Map<String, String>> rowVarsByClassAndId,
  ) {
    switch (typeInfo.type) {
      case ClassFieldType.bool:
        return _parseBoolVal(rawValue) ? 'true' : 'false';
      case ClassFieldType.int:
        return '${_parseIntVal(rawValue)}';
      case ClassFieldType.long:
        return '${_parseIntVal(rawValue)}L';
      case ClassFieldType.date:
        final ms = DbModelUtils.convertToSimpleFormat(ClassFieldType.date, rawValue);
        return 'DateTimeOffset.FromUnixTimeMilliseconds(${_parseIntVal(ms)}L).UtcDateTime';
      case ClassFieldType.duration:
        final ms = DbModelUtils.convertToSimpleFormat(ClassFieldType.duration, rawValue);
        return 'TimeSpan.FromMilliseconds(${_parseIntVal(ms)}L)';
      case ClassFieldType.float:
        return '${_formatCsharpFloat(rawValue)}f';
      case ClassFieldType.double:
        return '${_formatCsharpFloat(rawValue)}d';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return '"${_escapeCsharpString(rawValue?.toString() ?? '')}"';
      case ClassFieldType.color:
        return 'CreateColor(${_parseIntVal(rawValue)}L)';
      case ClassFieldType.vector2:
        final v = rawValue is String ? DbModelUtils.parseVector2(rawValue) : (rawValue is Vector2 ? rawValue : null);
        return v == null ? 'default(Vector2)' : 'new Vector2(${_formatCsharpFloat(v.x)}f, ${_formatCsharpFloat(v.y)}f)';
      case ClassFieldType.vector2Int:
        final v = rawValue is String ? DbModelUtils.parseVector2Int(rawValue) : (rawValue is Vector2Int ? rawValue : null);
        return v == null ? 'default(Vector2Int)' : 'new Vector2Int(${v.x}, ${v.y})';
      case ClassFieldType.vector3:
        final v = rawValue is String ? DbModelUtils.parseVector3(rawValue) : (rawValue is Vector3 ? rawValue : null);
        return v == null ? 'default(Vector3)' : 'new Vector3(${_formatCsharpFloat(v.x)}f, ${_formatCsharpFloat(v.y)}f, ${_formatCsharpFloat(v.z)}f)';
      case ClassFieldType.vector3Int:
        final v = rawValue is String ? DbModelUtils.parseVector3Int(rawValue) : (rawValue is Vector3Int ? rawValue : null);
        return v == null ? 'default(Vector3Int)' : 'new Vector3Int(${v.x}, ${v.y}, ${v.z})';
      case ClassFieldType.vector4:
        final v = rawValue is String ? DbModelUtils.parseVector4(rawValue) : (rawValue is Vector4 ? rawValue : null);
        return v == null ? 'default(Vector4)' : 'new Vector4(${_formatCsharpFloat(v.x)}f, ${_formatCsharpFloat(v.y)}f, ${_formatCsharpFloat(v.z)}f, ${_formatCsharpFloat(v.w)}f)';
      case ClassFieldType.vector4Int:
        final v = rawValue is String ? DbModelUtils.parseVector4Int(rawValue) : (rawValue is Vector4Int ? rawValue : null);
        return v == null ? 'default(Vector4Int)' : 'new Vector4Int(${v.x}, ${v.y}, ${v.z}, ${v.w})';
      case ClassFieldType.rectangle:
        final r = rawValue is String ? DbModelUtils.parseRectangle(rawValue) : (rawValue is Rectangle ? rawValue : null);
        return r == null ? 'default(Rectangle)' : 'new Rectangle(${_formatCsharpFloat(r.x)}f, ${_formatCsharpFloat(r.y)}f, ${_formatCsharpFloat(r.width)}f, ${_formatCsharpFloat(r.height)}f)';
      case ClassFieldType.rectangleInt:
        final r = rawValue is String ? DbModelUtils.parseRectangleInt(rawValue) : (rawValue is RectangleInt ? rawValue : null);
        return r == null ? 'default(RectangleInt)' : 'new RectangleInt(${r.x}, ${r.y}, ${r.width}, ${r.height})';
      case ClassFieldType.reference:
        final entity = model.cache.getEntity(typeInfo.classId!);
        if (entity is ClassMetaEntityEnum) {
          final enumType = '${data.prefix}${typeInfo.classId}${data.postfix}';
          final rawStr = rawValue?.toString() ?? '';
          if (entity.values.any((e) => e.id == rawStr)) {
            return '$enumType.$rawStr';
          }
          return 'default($enumType)';
        }
        return _findEmbeddedRowVar(model, typeInfo.classId!, rawValue?.toString(), rowVarsByClassAndId) ?? 'null';
      default:
        return 'null';
    }
  }

  String _formatEmbeddedCsharpFieldExpr(
    DbModel model,
    GeneratorCsharp data,
    ClassMetaFieldDescription field,
    DataTableCellValue? cellValue,
    String ownerRowId,
    Map<String, Map<String, String>> rowVarsByClassAndId,
  ) {
    if (field.typeInfo.type == ClassFieldType.listInline) {
      final inlineType = '${data.prefix}${field.valueTypeInfo!.classId}${data.postfix}';
      final listRows = cellValue?.listInlineCellValues() ?? const [];
      if (listRows.isEmpty) return 'new List<$inlineType>()';
      final columns = DbModelUtils.getListInlineColumns(model, field.valueTypeInfo!) ?? const [];
      final items = <String>[];
      for (var j = 0; j < listRows.length; j++) {
        final inlineRow = listRows[j];
        final inlineId = '${ownerRowId}#${j.toString().padLeft(3, '0')}';
        final assigns = <String>[];
        for (var k = 0; k < columns.length; k++) {
          final col = columns[k];
          final rawVal = (inlineRow.values != null && k < inlineRow.values!.length) ? inlineRow.values![k] : null;
          final expr = _formatEmbeddedCsharpSimpleValue(model, data, col.typeInfo, rawVal, rowVarsByClassAndId);
          assigns.add('${col.id} = $expr');
        }
        final allAssigns = ['Id = "${_escapeCsharpString(inlineId)}"', 'IsGlobal = false', ...assigns];
        items.add('new $inlineType { ${allAssigns.join(', ')} }');
      }
      return 'new List<$inlineType> { ${items.join(', ')} }';
    }

    if (field.typeInfo.type == ClassFieldType.dictionary) {
      final kType = _getCsharpTypeName(model, data, field.keyTypeInfo!);
      final vType = _getCsharpTypeName(model, data, field.valueTypeInfo!);
      final dictRows = cellValue?.dictionaryCellValues();
      if (dictRows == null || dictRows.isEmpty) return 'new Dictionary<$kType, $vType>()';
      final entries = <String>[];
      for (final item in dictRows) {
        if (item.key == null) continue;
        final kExpr = _formatEmbeddedCsharpSimpleValue(model, data, field.keyTypeInfo!, item.key, rowVarsByClassAndId);
        if (kExpr == 'null') continue;
        final vExpr = _formatEmbeddedCsharpSimpleValue(model, data, field.valueTypeInfo!, item.value, rowVarsByClassAndId);
        entries.add('{ $kExpr, $vExpr }');
      }
      return entries.isEmpty ? 'new Dictionary<$kType, $vType>()' : 'new Dictionary<$kType, $vType> { ${entries.join(', ')} }';
    }

    if (field.typeInfo.type == ClassFieldType.list) {
      final vType = _getCsharpTypeName(model, data, field.valueTypeInfo!);
      final listValues = cellValue?.listCellValues;
      if (listValues == null || listValues.isEmpty) return 'new List<$vType>()';
      final items = listValues
          .map((v) => _formatEmbeddedCsharpSimpleValue(model, data, field.valueTypeInfo!, v, rowVarsByClassAndId))
          .toList();
      return 'new List<$vType> { ${items.join(', ')} }';
    }

    if (field.typeInfo.type == ClassFieldType.set) {
      final vType = _getCsharpTypeName(model, data, field.valueTypeInfo!);
      final listValues = cellValue?.listCellValues;
      if (listValues == null || listValues.isEmpty) return 'new HashSet<$vType>()';
      final items = listValues
          .map((v) => _formatEmbeddedCsharpSimpleValue(model, data, field.valueTypeInfo!, v, rowVarsByClassAndId))
          .toList();
      return 'new HashSet<$vType> { ${items.join(', ')} }';
    }

    return _formatEmbeddedCsharpSimpleValue(model, data, field.typeInfo, cellValue?.simpleValue, rowVarsByClassAndId);
  }

  /// Tables and rows in the order to fill them. A struct is copied wherever it is put, so rows of value types come
  /// first, each after the ones that it holds.
  List<(int, int)> _getEmbeddedFillOrder(DbModel model) {
    final tables = model.cache.allDataTables.toList();
    bool isValue(int ti) => (model.cache.getEntity(tables[ti].classId) as ClassMetaEntity?)?.classType == ClassType.valueType;

    final valueRows = <String, (int, int)>{
      for (var ti = 0; ti < tables.length; ti++)
        if (isValue(ti))
          for (var ri = 0; ri < tables[ti].rows.length; ri++) tables[ti].rows[ri].id: (ti, ri),
    };

    Iterable<String> texts(dynamic value) sync* {
      if (value is String) yield value;
      if (value is Iterable) {
        for (final item in value) yield* texts(item);
      }
      if (value is DataTableCellDictionaryItem) {
        yield* texts(value.key);
        yield* texts(value.value);
      }
      if (value is DataTableCellListInlineItem) yield* texts(value.values);
    }

    final result = <(int, int)>[];
    final visited = <(int, int)>{};
    void add((int, int) position) {
      if (!visited.add(position)) return;
      for (final cell in tables[position.$1].rows[position.$2].values) {
        for (final text in texts(cell.listCellValues ?? cell.simpleValue)) {
          final held = valueRows[text];
          if (held != null) add(held);
        }
      }
      result.add(position);
    }

    valueRows.values.forEach(add);
    for (var ti = 0; ti < tables.length; ti++) {
      if (isValue(ti)) continue;
      for (var ri = 0; ri < tables[ti].rows.length; ri++) {
        result.add((ti, ri));
      }
    }
    return result;
  }

  String _getEmbeddedCsharpCreateSection(DbModel model, GeneratorCsharp data, GeneratorAdditionalInformation additionalInfo) {
    final rowVarsByClassAndId = <String, Map<String, String>>{};
    final allTables = model.cache.allDataTables.toList();
    final sb = StringBuffer();

    sb.writeln('#region Embedded Data');
    sb.writeln('    public partial class ${data.prefix}Root${data.postfix}');
    sb.writeln('    {');
    sb.writeln('        public static ${data.prefix}Root${data.postfix} Create(${data.prefix}Root${data.postfix} root = null)');
    sb.writeln('        {');
    sb.writeln('            var objectsByIds = new Dictionary<string, IIdentifiable>();');
    sb.writeln('            var tables = new Dictionary<string, List<IIdentifiable>>();');
    sb.writeln();

    // Pass 1: Instantiate all table rows
    for (var ti = 0; ti < allTables.length; ti++) {
      final table = allTables[ti];
      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null) continue;
      final className = '${data.prefix}${table.classId}${data.postfix}';
      final classVars = rowVarsByClassAndId.putIfAbsent(table.classId, () => {});

      sb.writeln('            var t_$ti = new List<IIdentifiable>(${table.rows.length});');
      for (var ri = 0; ri < table.rows.length; ri++) {
        final row = table.rows[ri];
        final varName = 'r_${ti}_$ri';
        classVars[row.id] = varName;
        sb.writeln('            var $varName = new $className { Id = "${_escapeCsharpString(row.id)}", IsGlobal = true };');
        sb.writeln('            t_$ti.Add($varName);');
        sb.writeln('            objectsByIds[$varName.Id] = $varName;');
      }
      sb.writeln('            tables["${_escapeCsharpString(table.id)}"] = t_$ti;');
    }
    sb.writeln();

    // Pass 2: Populate all fields.
    for (final (ti, ri) in _getEmbeddedFillOrder(model)) {
      final table = allTables[ti];
      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null) continue;
      final allFields = model.cache.getAllFields(classEntity);
      final row = table.rows[ri];
      final varName = 'r_${ti}_$ri';
        for (var fi = 0; fi < allFields.length; fi++) {
          final field = allFields[fi];
          final cellVal = fi < row.values.length ? row.values[fi] : null;
          final expr = _formatEmbeddedCsharpFieldExpr(model, data, field, cellVal, row.id, rowVarsByClassAndId);
          sb.writeln('            $varName.${field.id} = $expr;');
        }
        if (classEntity.classType == ClassType.valueType) {
          // The table and the dictionary still have the copy from before the fields were set.
          sb.writeln('            t_$ti[$ri] = $varName;');
          sb.writeln('            objectsByIds[$varName.Id] = $varName;');
        }
    }
    sb.writeln();

    sb.writeln('            var pathByEnum = new Dictionary<string, Dictionary<string, string>>();');
    for (final enumEntity in model.cache.allEnums) {
      if (!enumEntity.autoByFile || enumEntity.values.isEmpty) continue;
      sb.writeln('            pathByEnum["${_escapeCsharpString(enumEntity.id)}"] = new Dictionary<string, string>');
      sb.writeln('            {');
      for (final val in enumEntity.values) {
        sb.writeln('                { "${_escapeCsharpString(val.id)}", "${_escapeCsharpString(val.description)}" },');
      }
      sb.writeln('            };');
    }
    sb.writeln();

    sb.writeln('            root ??= new ${data.prefix}Root${data.postfix}();');
    sb.writeln('            root.CreatedBy = "${_escapeCsharpString(additionalInfo.user)}"; // ${BaseGeneratorRunner.stampMarker}');
    sb.writeln('            root.CreationTime = "${_escapeCsharpString(additionalInfo.date)}"; // ${BaseGeneratorRunner.stampMarker}');
    sb.writeln('            root.Initialize(new List<IIdentifiable>(objectsByIds.Values));');
    sb.writeln('            root.Tables = new TablesList(tables);');
    sb.writeln('            root.PathByEnum = pathByEnum;');
    sb.writeln();
    sb.writeln('            var cache = new CacheRoot();');
    sb.writeln('            foreach (var item in objectsByIds.Values)');
    sb.writeln('                (item as Base${data.prefix}Item${data.postfix})?.OnParsed(root, cache);');
    sb.writeln();
    sb.writeln('            return root;');
    sb.writeln('        }');
    sb.writeln();
    sb.writeln('        private static Color CreateColor(long argb)');
    sb.writeln('        {');
    sb.writeln('            var alpha = (int)((argb >> 24) & 0xFF);');
    sb.writeln('            var red = (int)((argb >> 16) & 0xFF);');
    sb.writeln('            var green = (int)((argb >> 8) & 0xFF);');
    sb.writeln('            var blue = (int)(argb & 0xFF);');
    sb.writeln('#if UNITY_5_3_OR_NEWER || GODOT4_0_OR_GREATER');
    sb.writeln('            return new Color(red / 255f, green / 255f, blue / 255f, alpha / 255f);');
    sb.writeln('#else');
    sb.writeln('            return Color.FromArgb(alpha, red, green, blue);');
    sb.writeln('#endif');
    sb.writeln('        }');
    sb.writeln('    }');
    sb.writeln();
    sb.write(_getExtensionsClass(model, data));
    sb.writeln('#endregion');
    return sb.toString();
  }
}

enum MetaEntityType {
  // ignore: constant_identifier_names
  Class,
  // ignore: constant_identifier_names
  Table
}

import 'dart:convert';

import 'package:gceditor/mcp/mcp_error.dart';
import 'package:gceditor/mcp/mcp_types.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_dictionary_item.dart';
import 'package:gceditor/model/db/data_table_cell_list_inline_item.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:gceditor/utils/utils.dart';

/// Converts table cells from/to the plain json the agents work with.
abstract class McpValues {
  static const _componentsByType = {
    ClassFieldType.vector2: ['x', 'y'],
    ClassFieldType.vector2Int: ['x', 'y'],
    ClassFieldType.vector3: ['x', 'y', 'z'],
    ClassFieldType.vector3Int: ['x', 'y', 'z'],
    ClassFieldType.vector4: ['x', 'y', 'z', 'w'],
    ClassFieldType.vector4Int: ['x', 'y', 'z', 'w'],
    ClassFieldType.rectangle: ['x', 'y', 'w', 'h'],
    ClassFieldType.rectangleInt: ['x', 'y', 'w', 'h'],
  };

  static const _formatByType = {
    ClassFieldType.bool: 'true or false',
    ClassFieldType.int: 'a 32-bit integer',
    ClassFieldType.long: 'a 64-bit integer',
    ClassFieldType.float: 'a number',
    ClassFieldType.double: 'a number',
    ClassFieldType.string: 'a string',
    ClassFieldType.text: 'a string',
    ClassFieldType.reference: 'an id string',
    ClassFieldType.date: '"yyyy.MM.dd HH:mm" (UTC)',
    ClassFieldType.duration: 'a string like "1d 2h 30m 15s 500ms"',
    ClassFieldType.color: '"#RRGGBB", "#AARRGGBB" or an ARGB integer',
  };

  static dynamic toJson(DbModel model, ClassMetaFieldDescription field, DataTableCellValue cell) {
    switch (field.typeInfo.type) {
      case ClassFieldType.list:
      case ClassFieldType.set:
        return cell.listCellValues?.map((e) => _simpleToJson(field.valueTypeInfo!.type, e)).toList() ?? [];

      case ClassFieldType.dictionary:
        final items = cell.dictionaryCellValues() ?? [];
        final result = <String, dynamic>{
          for (final item in items) _simpleToJson(field.keyTypeInfo!.type, item.key).toString(): _simpleToJson(field.valueTypeInfo!.type, item.value)
        };
        if (result.length == items.length) //
          return result;
        // repeating keys can not be represented as a json object
        return items
            .map((e) => {'key': _simpleToJson(field.keyTypeInfo!.type, e.key), 'value': _simpleToJson(field.valueTypeInfo!.type, e.value)})
            .toList();

      case ClassFieldType.listInline:
        final columns = DbModelUtils.getListInlineColumns(model, field.valueTypeInfo!)!;
        return (cell.listInlineCellValues() ?? [])
            .map((e) => {for (var i = 0; i < columns.length; i++) columns[i].id: _simpleToJson(columns[i].typeInfo.type, e.values![i])})
            .toList();

      default:
        return _simpleToJson(field.typeInfo.type, cell.simpleValue);
    }
  }

  static dynamic _simpleToJson(ClassFieldType type, dynamic value) {
    if (type == ClassFieldType.bool && (value == 0 || value == 1)) //
      return value == 1;
    if (type == ClassFieldType.color && value is int) //
      return '#${value.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    return value;
  }

  static DataTableCellValue fromJson(DbModel model, ClassMetaFieldDescription field, dynamic value) {
    final result = _fromJson(model, field, value);
    if (!DbModelUtils.validateValue(model, field, result)) //
      throw _invalid(field.id, McpTypes.format(field), value);
    return result;
  }

  static DataTableCellValue _fromJson(DbModel model, ClassMetaFieldDescription field, dynamic value) {
    final path = field.id;
    switch (field.typeInfo.type) {
      case ClassFieldType.list:
      case ClassFieldType.set:
        if (value is! List) //
          throw _invalid(path, McpTypes.format(field), value, 'a json array');
        return DataTableCellValue.list(
          [for (var i = 0; i < value.length; i++) _simpleFromJson('$path[$i]', field.valueTypeInfo!.type, value[i])],
        );

      case ClassFieldType.dictionary:
        final entries = <(dynamic, dynamic)>[];
        if (value is Map) {
          entries.addAll(value.entries.map((e) => (e.key, e.value)));
        } else if (value is List && value.every((e) => e is Map && e.containsKey('key') && e.containsKey('value'))) {
          entries.addAll(value.map((e) => (e['key'], e['value'])));
        } else {
          throw _invalid(path, McpTypes.format(field), value, 'a json object');
        }
        return DataTableCellValue.dictionary([
          for (final (key, value) in entries)
            DataTableCellDictionaryItem.values(
              key: _simpleFromJson('$path key', field.keyTypeInfo!.type, key),
              value: _simpleFromJson('$path[$key]', field.valueTypeInfo!.type, value),
            )
        ]);

      case ClassFieldType.listInline:
        if (value is! List || value.any((e) => e is! Map)) //
          throw _invalid(path, McpTypes.format(field), value, 'a json array of objects');
        final columns = DbModelUtils.getListInlineColumns(model, field.valueTypeInfo!)!;
        final items = <DataTableCellListInlineItem>[];
        for (var i = 0; i < value.length; i++) {
          final item = value[i] as Map;
          checkFieldNames(item.keys, columns, '$path[$i]');
          items.add(DataTableCellListInlineItem.values(values: [
            for (final column in columns)
              item.containsKey(column.id)
                  ? _simpleFromJson('$path[$i].${column.id}', column.typeInfo.type, item[column.id])
                  : DbModelUtils.parseDefaultValueByFieldOrDefault(model, column, column.defaultValue).simpleValue
          ]));
        }
        return DataTableCellValue.listInline(items);

      default:
        return DataTableCellValue.simple(_simpleFromJson(path, field.typeInfo.type, value));
    }
  }

  static dynamic _simpleFromJson(String path, ClassFieldType type, dynamic value) {
    var result = value;

    switch (type) {
      case ClassFieldType.bool:
        final parsed = value is bool ? value : Utils.tryParseBool('$value');
        result = parsed == null ? null : (parsed ? 1 : 0);
        break;

      case ClassFieldType.int:
      case ClassFieldType.long:
        if (value is String) //
          result = int.tryParse(value);
        if (value is double && value == value.truncateToDouble()) //
          result = value.toInt();
        break;

      case ClassFieldType.float:
      case ClassFieldType.double:
        if (value is String) //
          result = double.tryParse(value);
        break;

      case ClassFieldType.reference:
        result = value ?? '';
        break;

      case ClassFieldType.color:
        if (value is String) {
          final hex = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').firstMatch(value)?.group(1);
          result = hex == null ? int.tryParse(value) : int.parse(hex.padLeft(8, 'F'), radix: 16);
        }
        break;

      default:
        final components = _componentsByType[type];
        if (components != null && value is Map && value.length == components.length && components.every(value.containsKey)) //
          result = components.map((e) => '$e:${value[e]}').join(' ');
        break;
    }

    if (!DbModelUtils.validateSimpleValue(type, result)) //
      throw _invalid(path, type.name, value, _formatByType[type]);
    return result;
  }

  /// Default values are stored in a class field as text.
  static String toDefaultValue(DbModel model, ClassMetaFieldDescription field, dynamic value) {
    if (value == null || value == '') //
      return '';

    final cell = fromJson(model, field, value);
    switch (field.typeInfo.type) {
      case ClassFieldType.list:
      case ClassFieldType.set:
        return jsonEncode(cell.listCellValues!.map((e) => e.toString()).toList());
      case ClassFieldType.dictionary:
        return jsonEncode(cell.dictionaryCellValues()!.map((e) => {'k': e.key.toString(), 'v': e.value.toString()}).toList());
      case ClassFieldType.listInline:
        return jsonEncode(cell.listInlineCellValues()!.map((e) => {'vs': e.values!.map((v) => v.toString()).toList()}).toList());
      default:
        return cell.simpleValue.toString();
    }
  }

  static void checkFieldNames(Iterable<dynamic> names, List<ClassMetaFieldDescription> fields, String path) {
    final unknown = names.where((name) => !fields.any((e) => e.id == name));
    if (unknown.isNotEmpty) //
      throw McpError('$path: unknown field(s) ${unknown.map((e) => '"$e"').join(', ')}. Available fields: ${fields.map((e) => e.id).join(', ')}');
  }

  static McpError _invalid(String path, String type, dynamic value, [String? expected]) {
    final components = _componentsByType[ClassFieldType.values.where((e) => e.name == type).firstOrNull];
    final format = components != null ? '"${components.map((e) => '$e:0').join(' ')}"' : expected;
    return McpError('$path: ${jsonEncode(value)} is not a valid value of type "$type"${format == null ? '' : ', expected $format'}');
  }
}

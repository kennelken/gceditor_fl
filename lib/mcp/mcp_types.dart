import 'package:gceditor/mcp/mcp_error.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';

typedef FieldType = ({
  ClassFieldDescriptionDataInfo type,
  ClassFieldDescriptionDataInfo? key,
  ClassFieldDescriptionDataInfo? value,
});

/// Converts field types from/to compact strings: `int`, `reference<Item>`, `list<string>`, `dictionary<Stat,float>`, `listInline<Drop>`.
abstract class McpTypes {
  static final _generic = RegExp(r'^(\w+)\s*<(.*)>$');

  static String format(ClassMetaFieldDescription field) {
    switch (field.typeInfo.type) {
      case ClassFieldType.list:
      case ClassFieldType.set:
        return '${field.typeInfo.type.name}<${_formatInfo(field.valueTypeInfo)}>';
      case ClassFieldType.dictionary:
        return 'dictionary<${_formatInfo(field.keyTypeInfo)},${_formatInfo(field.valueTypeInfo)}>';
      case ClassFieldType.listInline:
        return 'listInline<${field.valueTypeInfo?.classId}>';
      default:
        return _formatInfo(field.typeInfo);
    }
  }

  static String _formatInfo(ClassFieldDescriptionDataInfo? info) {
    if (info == null) //
      return ClassFieldType.undefined.name;
    return info.type == ClassFieldType.reference ? 'reference<${info.classId}>' : info.type.name;
  }

  static FieldType parse(DbModel model, String text) {
    final source = text.trim();
    final match = _generic.firstMatch(source);
    final args = match?.group(2)!.trim();

    switch (match?.group(1)) {
      case 'list':
      case 'set':
        return (
          type: _info(match!.group(1) == 'list' ? ClassFieldType.list : ClassFieldType.set),
          key: null,
          value: _parseSimple(model, args!, source),
        );

      case 'dictionary':
        final parts = args!.split(',');
        if (parts.length != 2) //
          throw McpError('Invalid type "$source": expected dictionary<Key,Value>');
        return (
          type: _info(ClassFieldType.dictionary),
          key: _parseSimple(model, parts[0], source),
          value: _parseSimple(model, parts[1], source),
        );

      case 'listInline':
        if (model.cache.getClass(args) is! ClassMetaEntity) //
          throw McpError('Invalid type "$source": class "$args" does not exist');
        return (type: _info(ClassFieldType.listInline), key: null, value: _info(ClassFieldType.reference, args));
    }

    if (source == ClassFieldType.text.name) //
      return (type: _info(ClassFieldType.text), key: null, value: null);
    return (type: _parseSimple(model, source, source), key: null, value: null);
  }

  static ClassFieldDescriptionDataInfo _parseSimple(DbModel model, String text, String source) {
    final name = text.trim();
    final match = _generic.firstMatch(name);
    final primitive = ClassFieldType.values.where((e) => e.name == name && e != ClassFieldType.undefined).firstOrNull;

    if (primitive != null && primitive != ClassFieldType.reference) {
      if (!primitive.isSimple()) {
        throw McpError(primitive == ClassFieldType.text
            ? 'Invalid type "$source": "text" can not be nested, use "string"'
            : 'Invalid type "$source": "$name" needs type arguments and can not be nested, e.g. list<int>');
      }
      return _info(primitive);
    }

    if (match != null && match.group(1) != ClassFieldType.reference.name) //
      throw McpError('Invalid type "$source": collections can not be nested. Use listInline<Class> or reference<Class> instead');

    // "Item" is accepted as a shorthand for "reference<Item>"
    final classId = match == null ? name : match.group(2)!.trim();
    final entity = model.cache.getClass(classId);
    if (entity is! ClassMetaEntity && entity is! ClassMetaEntityEnum) {
      throw McpError('Invalid type "$source": "$classId" is neither a built-in type nor an existing class or enum. '
          'Built-in types: ${builtInTypes.join(', ')}. Classes and enums have to be created before they are referenced');
    }
    return _info(ClassFieldType.reference, classId);
  }

  static ClassFieldDescriptionDataInfo _info(ClassFieldType type, [String? classId]) =>
      ClassFieldDescriptionDataInfo.fromData(type: type, classId: classId);

  static final List<String> builtInTypes =
      ClassFieldType.values.where((e) => e != ClassFieldType.undefined && e != ClassFieldType.reference && !e.isList()).map((e) => e.name).toList();
}

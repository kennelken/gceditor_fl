// ignore_for_file: unnecessary_brace_in_string_interps

import 'package:darq/darq.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/model/db_model_problems.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/state/custom_data_classes.dart';
import 'package:gceditor/model/state/db_model_extensions.dart';
import 'package:gceditor/utils/utils.dart';

import 'generators_common.dart';

class GeneratorRustRunner extends BaseGeneratorRunner<GeneratorRust> with OutputFolderSaver, FilesComparer {
  static const _indent = '    ';
  static const _defaultNewLine = '\n';

  static const _paramDate = 'date';
  static const _paramUser = 'user';
  static const _paramPrefix = 'prefix';
  static const _paramPostfix = 'postfix';
  static const _paramEnums = 'enums';
  static const _paramStructs = 'structs';
  static const _paramItemKindEnum = 'itemKindEnum';
  static const _paramTablesStruct = 'tablesStruct';
  static const _paramListsStruct = 'listsStruct';
  static const _paramTableClassMap = 'tableClassMap';
  static const _paramTableParsers = 'tableParsers';
  static const _paramIndexBuilders = 'indexBuilders';
  static const _paramListBuilders = 'listBuilders';
  static const _paramIndexFields = 'indexFields';
  static const _paramModelItemImpls = 'modelItemImpls';
  static const _paramReferenceAccessors = 'referenceAccessors';
  static const _paramGetPathByEnumOverloads = 'getPathByEnumOverloads';
  static const _paramTraits = 'traits';
  static const _paramGeometryImports = 'geometryImports';
  static const _paramSerializerImports = 'serializerImports';
  static const _paramColorDerive = 'colorDerive';
  static const _paramGeometryFallbackStructs = 'geometryFallbackStructs';
  static const _paramTypedIds = 'typedIds';
  static const _paramTypedIdLookupImpls = 'typedIdLookupImpls';
  static const _paramPendingIdResolvers = 'pendingIdResolvers';
  static const _paramRegisterModelTypes = 'registerModelTypes';
  static const _paramParserContextSection = 'parserContextSection';
  static const _paramRootInitMethods = 'rootInitMethods';
  static const _paramParsingHelpersSection = 'parsingHelpersSection';

  @override
  Future<GeneratorResult> execute(String outputFolder, DbModel model, GeneratorRust data, GeneratorAdditionalInformation additionalInfo) async {
    try {
      final unsupportedKeys = findUnsupportedRustDictionaryKeys(model)
          .map((e) => '${e.$1.id}.${e.$2.id} (${e.$2.keyTypeInfo!.type.name})')
          .join(', ');
      if (unsupportedKeys.isNotEmpty) {
        return GeneratorResult.error('Rust cannot use these types as dictionary keys: $unsupportedKeys');
      }

      final indexBuilders = _getIndexBuilders(model, data);
      final listBuilders = _getListBuilders(model, data);
      final result = _rootTemplate.format({
        _paramDate: additionalInfo.date,
        _paramUser: additionalInfo.user,
        _paramPrefix: data.prefix,
        _paramPostfix: data.postfix,
        _paramEnums: _getEnums(model, data),
        _paramStructs: _getStructs(model, data),
        _paramItemKindEnum: _getItemKindEnum(model, data),
        _paramTablesStruct: _getTablesStruct(model, data),
        _paramListsStruct: _withGlobalRoot(data, _getListsStruct(model, data)),
        _paramTableClassMap: _getTableClassMap(model, data),
        _paramIndexFields: _getIndexFields(model, data),
        _paramModelItemImpls: _getModelItemImpls(model, data),
        _paramReferenceAccessors: _withGlobalRoot(data, _getReferenceAccessors(model, data)),
        _paramGetPathByEnumOverloads: _getPathByEnumOverloads(model, data),
        _paramTraits: _getTraits(model, data),
        _paramGeometryImports: _getGeometryImports(data),
        _paramSerializerImports: _getSerializerImports(data),
        _paramColorDerive: _idStructDerive(data, copy: true),
        _paramGeometryFallbackStructs: _getGeometryFallbackStructs(data),
        _paramTypedIds: _typedIdsWithGlobalRoot(data, _getTypedIds(model, data)),
        _paramTypedIdLookupImpls: _withGlobalRoot(data, _getTypedIdLookupImpls(model, data)),
        _paramRegisterModelTypes: _getRegisterModelTypes(model, data),
        _paramParserContextSection: data.embedData ? '' : _parserContextSection,
        _paramRootInitMethods: _rootInitWithGlobalRoot(data, data.embedData
            ? _getEmbeddedRootCreateMethod(model, data, additionalInfo, indexBuilders, listBuilders)
            : _rootParseMethodsTemplate.format({
                _paramTableParsers: _getTableParsers(model, data),
                _paramIndexBuilders: indexBuilders,
                _paramPendingIdResolvers: _getPendingIdResolvers(model, data),
                _paramListBuilders: listBuilders,
              })),
        _paramParsingHelpersSection: data.embedData ? '' : _parsingHelpersSection,
      });

      final previousResult = await readFromFile(
        outputFolder: outputFolder,
        fileName: data.fileName,
        fileExtension: data.fileExtension,
      );

      if (!codeChanged(result, previousResult)) {
        return GeneratorResult.success();
      }

      final saveError = await saveToFile(
        outputFolder: outputFolder,
        fileName: data.fileName,
        fileExtension: data.fileExtension,
        data: result,
      );

      if (saveError != null) {
        return GeneratorResult.error(saveError);
      }
    } catch (e) {
      return GeneratorResult.error(e.toString());
    }

    return GeneratorResult.success();
  }

  static const _rustNonRawKeywords = {'self', 'super', 'crate', 'Self', '_'};
  static const _rustRawKeywords = {
    'as', 'async', 'await', 'break', 'const', 'continue', 'dyn', 'else', 'enum', 'extern',
    'false', 'fn', 'for', 'if', 'impl', 'in', 'let', 'loop', 'match', 'mod', 'move', 'mut',
    'pub', 'ref', 'return', 'static', 'struct', 'trait', 'true', 'type', 'unsafe', 'use',
    'where', 'while', 'abstract', 'become', 'box', 'do', 'final', 'macro', 'override',
    'priv', 'try', 'typeof', 'unsized', 'virtual', 'yield', 'gen',
  };

  String _escapeIdentifier(String name) {
    if (_rustNonRawKeywords.contains(name)) {
      return '${name}_';
    }
    if (_rustRawKeywords.contains(name)) {
      return 'r#$name';
    }
    return name;
  }

  String _toSnakeCase(String name) {
    if (name.isEmpty) return name;
    final sb = StringBuffer();
    for (var i = 0; i < name.length; i++) {
      final c = name[i];
      final isUpper = c.toUpperCase() == c && c.toLowerCase() != c;
      if (isUpper) {
        if (i > 0) {
          final prev = name[i - 1];
          final prevIsLowerOrDigit = (prev.toLowerCase() == prev && prev.toUpperCase() != prev) || RegExp(r'\d').hasMatch(prev);
          final nextIsLower = i + 1 < name.length && name[i + 1].toLowerCase() == name[i + 1] && name[i + 1].toUpperCase() != name[i + 1];
          if (prev != '_' && (prevIsLowerOrDigit || nextIsLower)) {
            sb.write('_');
          }
        }
        sb.write(c.toLowerCase());
      } else {
        sb.write(c);
      }
    }
    return sb.toString();
  }

  String _rustFieldName(String id) => _escapeIdentifier(_toSnakeCase(id));

  void _writeDocComment(StringBuffer sb, String description, [String indent = '']) {
    final trimmed = description.trim();
    if (trimmed.isEmpty) return;
    for (final line in trimmed.split('\n')) {
      // Trimmed on both sides: rustdoc reads an indented line as code.
      final clean = line.trim();
      sb.writeln(clean.isEmpty ? '$indent///' : '$indent/// $clean');
    }
  }

  String _enumDerive(GeneratorRust data) {
    final derives = [
      'Clone',
      'Copy',
      'Debug',
      'Default',
      'PartialEq',
      'Eq',
      'Hash',
      if (data.useSerde) ...['Serialize', 'Deserialize'],
      if (data.useFory) 'ForyEnum',
    ];
    return '#[derive(${derives.join(', ')})]';
  }

  String _structDerive(GeneratorRust data, {bool copy = false, bool eqHash = false}) {
    final derives = [
      'Clone',
      if (copy) 'Copy',
      'Debug',
      'Default',
      'PartialEq',
      if (eqHash) ...['Eq', 'Hash'],
      if (data.useSerde) ...['Serialize', 'Deserialize'],
      if (data.useFory) 'ForyStruct',
    ];
    return '#[derive(${derives.join(', ')})]';
  }

  String _idStructDerive(GeneratorRust data, {bool copy = true}) =>
      _structDerive(data, copy: copy, eqHash: false);

  String _unionDerive(GeneratorRust data) {
    final derives = [
      'Clone',
      'Copy',
      'Debug',
      'PartialEq',
      'Eq',
      'Hash',
      if (data.useSerde) ...['Serialize', 'Deserialize'],
    ];
    return '#[derive(${derives.join(', ')})]';
  }

  String _getGeometryImports(GeneratorRust data) {
    if (data.useBevyMath) {
      return 'use bevy_math::{IVec2, IVec3, IVec4, IRect, Rect, Vec2, Vec3, Vec4};\n';
    }
    if (data.useGlam) {
      return 'use glam::{IVec2, IVec3, IVec4, Vec2, Vec3, Vec4};\n';
    }
    return '';
  }

  String _getSerializerImports(GeneratorRust data) {
    final sb = StringBuffer();
    if (data.useSerde) {
      sb.writeln('use serde::{Deserialize, Serialize};');
    }
    if (data.useFory) {
      sb.writeln('use fory::{ForyEnum, ForyStruct};');
    }
    return sb.toString();
  }

  String _getGeometryFallbackStructs(GeneratorRust data) {
    final sb = StringBuffer();
    if (data.useFory && (data.useBevyMath || data.useGlam)) {
      for (final pair in [('Vec2', 'f32'), ('IVec2', 'i32')]) {
        sb.writeln('''#[derive(ForyStruct)]
#[fory(target = ${pair.$1})]
pub struct ${pair.$1}Fory {
    pub x: ${pair.$2},
    pub y: ${pair.$2},
}
''');
      }
      for (final pair in [('Vec3', 'f32'), ('IVec3', 'i32')]) {
        sb.writeln('''#[derive(ForyStruct)]
#[fory(target = ${pair.$1})]
pub struct ${pair.$1}Fory {
    pub x: ${pair.$2},
    pub y: ${pair.$2},
    pub z: ${pair.$2},
}
''');
      }
      sb.writeln('''pub struct Vec4Fory;
impl fory::Serializer for Vec4Fory {
    type Target = Vec4;
    fn write_data(value: &Self::Target, context: &mut fory::WriteContext) -> Result<(), fory::Error> {
        let arr = value.to_array();
        <f32 as fory::Serializer>::write_data(&arr[0], context)?;
        <f32 as fory::Serializer>::write_data(&arr[1], context)?;
        <f32 as fory::Serializer>::write_data(&arr[2], context)?;
        <f32 as fory::Serializer>::write_data(&arr[3], context)?;
        Ok(())
    }
    fn read_data(context: &mut fory::ReadContext) -> Result<Self::Target, fory::Error> {
        let x = <f32 as fory::Serializer>::read_data(context)?;
        let y = <f32 as fory::Serializer>::read_data(context)?;
        let z = <f32 as fory::Serializer>::read_data(context)?;
        let w = <f32 as fory::Serializer>::read_data(context)?;
        Ok(Vec4::new(x, y, z, w))
    }
}

#[derive(ForyStruct)]
#[fory(target = IVec4)]
pub struct IVec4Fory {
    pub x: i32,
    pub y: i32,
    pub z: i32,
    pub w: i32,
}
''');
      if (data.useBevyMath) {
        for (final pair in [('Rect', 'Vec2'), ('IRect', 'IVec2')]) {
          sb.writeln('''#[derive(ForyStruct)]
#[fory(target = ${pair.$1})]
pub struct ${pair.$1}Fory {
    #[fory(with = ${pair.$2}Fory)]
    pub min: ${pair.$2},
    #[fory(with = ${pair.$2}Fory)]
    pub max: ${pair.$2},
}
''');
        }
      }
    }

    if (data.useBevyMath) return sb.toString();

    final derive = _structDerive(data, copy: true);
    final hashableDerive = _structDerive(data, copy: true, eqHash: true);
    if (!data.useGlam) {
      for (final pair in [('Vec2', 'f32'), ('IVec2', 'i32')]) {
        sb.writeln('''${pair.$2 == 'i32' ? hashableDerive : derive}
pub struct ${pair.$1} {
    pub x: ${pair.$2},
    pub y: ${pair.$2},
}
impl ${pair.$1} {
    pub const ZERO: Self = Self { x: 0${pair.$2 == 'f32' ? '.0' : ''}, y: 0${pair.$2 == 'f32' ? '.0' : ''} };
    pub fn new(x: ${pair.$2}, y: ${pair.$2}) -> Self { Self { x, y } }
}
''');
      }
      for (final pair in [('Vec3', 'f32'), ('IVec3', 'i32')]) {
        sb.writeln('''${pair.$2 == 'i32' ? hashableDerive : derive}
pub struct ${pair.$1} {
    pub x: ${pair.$2},
    pub y: ${pair.$2},
    pub z: ${pair.$2},
}
impl ${pair.$1} {
    pub const ZERO: Self = Self { x: 0${pair.$2 == 'f32' ? '.0' : ''}, y: 0${pair.$2 == 'f32' ? '.0' : ''}, z: 0${pair.$2 == 'f32' ? '.0' : ''} };
    pub fn new(x: ${pair.$2}, y: ${pair.$2}, z: ${pair.$2}) -> Self { Self { x, y, z } }
}
''');
      }
      for (final pair in [('Vec4', 'f32'), ('IVec4', 'i32')]) {
        sb.writeln('''${pair.$2 == 'i32' ? hashableDerive : derive}
pub struct ${pair.$1} {
    pub x: ${pair.$2},
    pub y: ${pair.$2},
    pub z: ${pair.$2},
    pub w: ${pair.$2},
}
impl ${pair.$1} {
    pub const ZERO: Self = Self { x: 0${pair.$2 == 'f32' ? '.0' : ''}, y: 0${pair.$2 == 'f32' ? '.0' : ''}, z: 0${pair.$2 == 'f32' ? '.0' : ''}, w: 0${pair.$2 == 'f32' ? '.0' : ''} };
    pub fn new(x: ${pair.$2}, y: ${pair.$2}, z: ${pair.$2}, w: ${pair.$2}) -> Self { Self { x, y, z, w } }
}
''');
      }
    }
    for (final pair in [('Rect', 'Vec2', 'f32'), ('IRect', 'IVec2', 'i32')]) {
      final foryAttr = (data.useFory && data.useGlam) ? '${_indent}#[fory(with = ${pair.$2}Fory)]\n' : '';
      sb.writeln('''${pair.$3 == 'i32' ? hashableDerive : derive}
pub struct ${pair.$1} {
$foryAttr    pub min: ${pair.$2},
$foryAttr    pub max: ${pair.$2},
}
impl ${pair.$1} {
    pub fn new(x0: ${pair.$3}, y0: ${pair.$3}, x1: ${pair.$3}, y1: ${pair.$3}) -> Self {
        Self { min: ${pair.$2}::new(x0, y0), max: ${pair.$2}::new(x1, y1) }
    }
    pub fn from_corners(p0: ${pair.$2}, p1: ${pair.$2}) -> Self {
        Self { min: p0, max: p1 }
    }
}
''');
    }
    return sb.toString();
  }

  String? _getForyAdapterForTypeInfo(GeneratorRust data, ClassFieldDescriptionDataInfo? typeInfo) {
    if (typeInfo == null || !data.useFory || (!data.useBevyMath && !data.useGlam)) return null;
    switch (typeInfo.type) {
      case ClassFieldType.vector2:
        return 'Vec2Fory';
      case ClassFieldType.vector2Int:
        return 'IVec2Fory';
      case ClassFieldType.vector3:
        return 'Vec3Fory';
      case ClassFieldType.vector3Int:
        return 'IVec3Fory';
      case ClassFieldType.vector4:
        return 'Vec4Fory';
      case ClassFieldType.vector4Int:
        return 'IVec4Fory';
      case ClassFieldType.rectangle:
        return data.useBevyMath ? 'RectFory' : null;
      case ClassFieldType.rectangleInt:
        return data.useBevyMath ? 'IRectFory' : null;
      default:
        return null;
    }
  }

  String? _getForyFieldAttribute(GeneratorRust data, ClassMetaFieldDescription field) {
    if (!data.useFory || (!data.useBevyMath && !data.useGlam)) return null;
    switch (field.typeInfo.type) {
      case ClassFieldType.list:
      case ClassFieldType.set:
        final elemAdapter = _getForyAdapterForTypeInfo(data, field.valueTypeInfo);
        return elemAdapter != null ? '#[fory(list(element(with = $elemAdapter)))]' : null;
      case ClassFieldType.dictionary:
        final keyAdapter = _getForyAdapterForTypeInfo(data, field.keyTypeInfo);
        final valAdapter = _getForyAdapterForTypeInfo(data, field.valueTypeInfo);
        final parts = [
          if (keyAdapter != null) 'key(with = $keyAdapter)',
          if (valAdapter != null) 'value(with = $valAdapter)',
        ];
        return parts.isNotEmpty ? '#[fory(map(${parts.join(', ')}))]' : null;
      default:
        final adapter = _getForyAdapterForTypeInfo(data, field.typeInfo);
        return adapter != null ? '#[fory(with = $adapter)]' : null;
    }
  }

  String _getEnums(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final enumEntity in model.cache.allEnums) {
      final typeName = '${data.prefix}${enumEntity.id}${data.postfix}';
      _writeDocComment(sb, enumEntity.description);
      sb.writeln(_enumDerive(data));
      sb.writeln('pub enum $typeName {');
      if (enumEntity.values.isEmpty) {
        sb.writeln('${_indent}#[default]');
        sb.writeln('${_indent}None,');
      } else {
        for (var i = 0; i < enumEntity.values.length; i++) {
          final val = enumEntity.values[i];
          _writeDocComment(sb, val.description, _indent);
          if (i == 0) {
            sb.writeln('${_indent}#[default]');
          }
          sb.writeln('${_indent}${_escapeIdentifier(val.id)},');
        }
      }
      sb.writeln('}');
      sb.writeln();
      sb.writeln('impl $typeName {');
      sb.writeln('${_indent}pub fn as_str(&self) -> &\'static str {');
      if (enumEntity.values.isEmpty) {
        sb.writeln('${_indent}${_indent}""');
      } else {
        sb.writeln('${_indent}${_indent}match self {');
        for (final val in enumEntity.values) {
          sb.writeln('${_indent}${_indent}${_indent}Self::${_escapeIdentifier(val.id)} => "${val.id}",');
        }
        sb.writeln('${_indent}${_indent}}');
      }
      sb.writeln('${_indent}}');
      sb.writeln();
      sb.writeln('${_indent}/// The description of the value in the project, empty if it has none.');
      sb.writeln('${_indent}pub fn description(&self) -> &\'static str {');
      if (enumEntity.values.isEmpty) {
        sb.writeln('${_indent}${_indent}""');
      } else {
        sb.writeln('${_indent}${_indent}match self {');
        for (final val in enumEntity.values) {
          sb.writeln('${_indent}${_indent}${_indent}Self::${_escapeIdentifier(val.id)} => "${_escapeRustString(val.description)}",');
        }
        sb.writeln('${_indent}${_indent}}');
      }
      sb.writeln('${_indent}}');
      sb.writeln();
      sb.writeln('${_indent}#[allow(clippy::should_implement_trait)]');
      sb.writeln('${_indent}pub fn from_str(s: &str) -> Option<Self> {');
      sb.writeln('${_indent}${_indent}match s {');
      for (final val in enumEntity.values) {
        sb.writeln('${_indent}${_indent}${_indent}"${val.id}" => Some(Self::${_escapeIdentifier(val.id)}),');
      }
      if (enumEntity.values.isEmpty) {
        sb.writeln('${_indent}${_indent}${_indent}"" | "None" => Some(Self::None),');
      }
      sb.writeln('${_indent}${_indent}${_indent}_ => None,');
      sb.writeln('${_indent}${_indent}}');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();
      sb.writeln('impl std::str::FromStr for $typeName {');
      sb.writeln('${_indent}type Err = ();');
      sb.writeln('${_indent}fn from_str(s: &str) -> Result<Self, Self::Err> {');
      sb.writeln('${_indent}${_indent}Self::from_str(s).ok_or(())');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();
    }
    return sb.toString();
  }

  String _typedIdStructName(DbModel model, GeneratorRust data, String classId) {
    final hasConflictingEnum = model.cache.allEnums.any((e) => e.id == '${classId}Id');
    final suffix = hasConflictingEnum ? 'RowId' : 'Id';
    return '${data.prefix}$classId${data.postfix}$suffix';
  }

  /// Whether the structs of a class have an id: rows of a table always do, value types included.
  bool _hasRowIds(DbModel model, ClassMetaEntity entity) {
    if (entity.classType == ClassType.referenceType) //
      return true;
    if (entity.classType != ClassType.valueType) //
      return false;
    // A table anywhere in the hierarchy counts: the traits of a base class ask for the id in its subclasses too.
    final classIds = {entity.id, ...model.cache.getImplementingClasses(entity).map((e) => e.id), ...model.cache.getParentClasses(entity).map((e) => e.id)};
    return model.cache.allDataTables.any((t) => classIds.contains(t.classId));
  }

  bool _isValueWithoutRows(DbModel model, ClassMetaEntity entity) => entity.classType == ClassType.valueType && !_hasRowIds(model, entity);

  String? _getTypedIdType(DbModel model, GeneratorRust data, String targetClassId) {
    final targetClass = model.cache.getEntity(targetClassId);
    if (targetClass is! ClassMetaEntity ||
        _isValueWithoutRows(model, targetClass) ||
        targetClass.classType == ClassType.undefined) {
      return null;
    }
    if (model.cache.allDataTables.any((t) => t.classId == targetClass.id) ||
        _getImplementingTableClasses(model, targetClass).isNotEmpty) {
      return _typedIdStructName(model, data, targetClass.id);
    }
    return null;
  }

  // With a global root the methods that would ask for the root take it from the global. It is done by rewriting the
  // signatures of the code generated without it, which all have the same shape.

  String _rootTypeName(GeneratorRust data) => '${data.prefix}Root${data.postfix}';

  RegExp _methodWithRoot(GeneratorRust data) =>
      RegExp('pub fn ([\\w#]+)<\'a>\\((&self|self), root: &\'a ${_rootTypeName(data)}\\) -> (.*) \\{\n');

  /// Accessors of references and of the "export list".
  String _withGlobalRoot(GeneratorRust data, String code) {
    if (!data.useGlobalRoot) return code;
    return code
        .replaceAllMapped(
            _methodWithRoot(data),
            (m) => 'pub fn ${m[1]}(${m[2]}) -> ${m[3]!.replaceAll("\'a", "\'static")} {\n'
                '${_indent}${_indent}let root = ${_rootTypeName(data)}::global();\n')
        .replaceAll('id.get(root)', 'id.get_in(root)')
        .replaceAll("Ref<'a>>(id)", "Ref<'static>>(id)");
  }

  /// Typed ids keep a way to ask a root that is not the global one.
  String _typedIdsWithGlobalRoot(GeneratorRust data, String code) {
    if (!data.useGlobalRoot) return code;
    return code
        .replaceAllMapped(
            _methodWithRoot(data),
            (m) => 'pub fn get(self) -> ${m[3]!.replaceAll("\'a", "\'static")} {\n'
                '${_indent}${_indent}self.get_in(${_rootTypeName(data)}::global())\n'
                '${_indent}}\n'
                '\n'
                '${_indent}pub fn get_in<\'a>(self, root: &\'a ${_rootTypeName(data)}) -> ${m[3]} {\n')
        .replaceAll('id.get(root)', 'id.get_in(root)');
  }

  /// Makes `parse` or `create` keep the root in the global and give a reference to it.
  String _rootInitWithGlobalRoot(GeneratorRust data, String code) {
    if (!data.useGlobalRoot) return code;
    final root = _rootTypeName(data);
    String replace(String code, String from, String to) {
      if (!code.contains(from)) throw Exception('The generator of the global root did not find "$from"');
      return code.replaceAll(from, to);
    }

    if (data.embedData) {
      // The data is a part of the program: it is built once, when it is first asked for.
      return '''    /// The data built into the program. The same root every time.
    pub fn create() -> &'static Self {
        static GLOBAL_ROOT: std::sync::OnceLock<$root> = std::sync::OnceLock::new();
        GLOBAL_ROOT.get_or_init(Self::build)
    }

    pub fn global() -> &'static Self {
        Self::create()
    }

''' +
          replace(code, 'pub fn create() -> Self {', 'fn build() -> Self {');
    }

    code = replace(code, '-> Result<Self, String>', '-> Result<&\'static Self, String>');
    code = replace(code, '-> Option<Self>', '-> Option<&\'static Self>');
    code = replace(code, 'Some(root)\n', 'Some(Self::set_global(root))\n');
    return '''    /// The root of the latest successful load. Panics before the first one.
    pub fn global() -> &'static Self {
        Self::global_slot().read().unwrap().expect("$root is not loaded yet: parse it first")
    }

    /// Every load is kept for the rest of the run, so that references to an earlier one stay valid.
    fn set_global(root: Self) -> &'static Self {
        let root: &'static Self = Box::leak(Box::new(root));
        *Self::global_slot().write().unwrap() = Some(root);
        root
    }

    fn global_slot() -> &'static std::sync::RwLock<Option<&'static $root>> {
        static GLOBAL_ROOT: std::sync::RwLock<Option<&'static $root>> = std::sync::RwLock::new(None);
        &GLOBAL_ROOT
    }

$code''';
  }

  String _getTypedIds(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || _isValueWithoutRows(model, classEntity)) {
        continue;
      }
      final idName = _typedIdStructName(model, data, classEntity.id);
      final tables = model.cache.allDataTables.where((t) => t.classId == classEntity.id).toList();
      if (tables.isNotEmpty) {
        final className = '${data.prefix}${classEntity.id}${data.postfix}';
        sb.writeln(_structDerive(data, copy: true, eqHash: true));
        if (tables.length == 1) {
          sb.writeln('pub struct $idName {');
          sb.writeln('${_indent}pub index: u32,');
          sb.writeln('}');
          sb.writeln();
          sb.writeln('impl $idName {');
          sb.writeln('${_indent}pub const fn new(index: u32) -> Self { Self { index } }');
          sb.writeln('${_indent}pub fn get<\'a>(self, root: &\'a ${data.prefix}Root${data.postfix}) -> Option<&\'a $className> {');
          sb.writeln('${_indent}${_indent}root.tables.${_rustFieldName(tables[0].id)}.get(self.index as usize)');
          sb.writeln('${_indent}}');
          sb.writeln('}');
          sb.writeln();
        } else {
          sb.writeln('pub struct $idName {');
          sb.writeln('${_indent}pub table_idx: u16,');
          sb.writeln('${_indent}pub row_idx: u32,');
          sb.writeln('}');
          sb.writeln();
          sb.writeln('impl $idName {');
          sb.writeln('${_indent}pub const fn new(table_idx: u16, row_idx: u32) -> Self { Self { table_idx, row_idx } }');
          sb.writeln('${_indent}pub fn get<\'a>(self, root: &\'a ${data.prefix}Root${data.postfix}) -> Option<&\'a $className> {');
          sb.writeln('${_indent}${_indent}match self.table_idx {');
          for (var ti = 0; ti < tables.length; ti++) {
            sb.writeln('${_indent}${_indent}${_indent}$ti => root.tables.${_rustFieldName(tables[ti].id)}.get(self.row_idx as usize),');
          }
          sb.writeln('${_indent}${_indent}${_indent}_ => None,');
          sb.writeln('${_indent}${_indent}}');
          sb.writeln('${_indent}}');
          sb.writeln('}');
          sb.writeln();
        }
      } else {
        final implementingTables = _getImplementingTableClasses(model, classEntity);
        if (implementingTables.isEmpty) continue;
        final refName = '${data.prefix}${classEntity.id}Ref';
        sb.writeln(_unionDerive(data));
        sb.writeln('pub enum $idName {');
        for (final tc in implementingTables) {
          final tcIdName = _typedIdStructName(model, data, tc.id);
          sb.writeln('${_indent}${tc.id}($tcIdName),');
        }
        sb.writeln('}');
        sb.writeln();
        sb.writeln('impl $idName {');
        sb.writeln('${_indent}pub fn get<\'a>(self, root: &\'a ${data.prefix}Root${data.postfix}) -> Option<$refName<\'a>> {');
        sb.writeln('${_indent}${_indent}match self {');
        for (final tc in implementingTables) {
          sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(id) => id.get(root).map($refName::${tc.id}),');
        }
        sb.writeln('${_indent}${_indent}}');
        sb.writeln('${_indent}}');
        sb.writeln('}');
        sb.writeln();
        if (data.useFory) {
          sb.writeln('impl fory::Serializer for $idName {');
          sb.writeln('${_indent}type Target = Self;');
          sb.writeln('${_indent}fn write_data(value: &Self::Target, context: &mut fory::WriteContext) -> Result<(), fory::Error> {');
          sb.writeln('${_indent}${_indent}match value {');
          for (var vi = 0; vi < implementingTables.length; vi++) {
            final tc = implementingTables[vi];
            final tcIdName = _typedIdStructName(model, data, tc.id);
            sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(id) => {');
            sb.writeln('${_indent}${_indent}${_indent}${_indent}<u16 as fory::Serializer>::write_data(&$vi, context)?;');
            sb.writeln('${_indent}${_indent}${_indent}${_indent}<$tcIdName as fory::Serializer>::write_data(id, context)');
            sb.writeln('${_indent}${_indent}${_indent}}');
          }
          sb.writeln('${_indent}${_indent}}');
          sb.writeln('${_indent}}');
          sb.writeln('${_indent}fn read_data(context: &mut fory::ReadContext) -> Result<Self::Target, fory::Error> {');
          sb.writeln('${_indent}${_indent}let tag = <u16 as fory::Serializer>::read_data(context)?;');
          sb.writeln('${_indent}${_indent}match tag {');
          for (var vi = 0; vi < implementingTables.length; vi++) {
            final tc = implementingTables[vi];
            final tcIdName = _typedIdStructName(model, data, tc.id);
            sb.writeln('${_indent}${_indent}${_indent}$vi => Ok(Self::${tc.id}(<$tcIdName as fory::Serializer>::read_data(context)?)),');
          }
          sb.writeln('${_indent}${_indent}${_indent}_ => Err(fory::Error::invalid_data(format!("Unknown $idName tag: {tag}"))),');
          sb.writeln('${_indent}${_indent}}');
          sb.writeln('${_indent}}');
          sb.writeln('}');
          sb.writeln();
        }
      }
    }
    return sb.toString();
  }

  String _getTypedIdLookupImpls(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || _isValueWithoutRows(model, classEntity)) {
        continue;
      }
      final idName = _typedIdStructName(model, data, classEntity.id);
      final tables = model.cache.allDataTables.where((t) => t.classId == classEntity.id).toList();
      if (tables.isNotEmpty) {
        final className = '${data.prefix}${classEntity.id}${data.postfix}';
        sb.writeln('impl<\'a> ${data.prefix}TypedIdLookup<\'a> for $idName {');
        sb.writeln('${_indent}type Output = &\'a $className;');
        sb.writeln('${_indent}fn get_from_root_by_id(root: &\'a ${data.prefix}Root${data.postfix}, id: Self) -> Option<Self::Output> {');
        sb.writeln('${_indent}${_indent}id.get(root)');
        sb.writeln('${_indent}}');
        sb.writeln('}');
        sb.writeln();
      } else {
        final implementingTables = _getImplementingTableClasses(model, classEntity);
        if (implementingTables.isEmpty) continue;
        final refName = '${data.prefix}${classEntity.id}Ref';
        sb.writeln('impl<\'a> ${data.prefix}TypedIdLookup<\'a> for $idName {');
        sb.writeln('${_indent}type Output = $refName<\'a>;');
        sb.writeln('${_indent}fn get_from_root_by_id(root: &\'a ${data.prefix}Root${data.postfix}, id: Self) -> Option<Self::Output> {');
        sb.writeln('${_indent}${_indent}id.get(root)');
        sb.writeln('${_indent}}');
        sb.writeln('}');
        sb.writeln();
      }
    }
    return sb.toString();
  }

  String _getRegisterModelTypes(DbModel model, GeneratorRust data) {
    if (!data.useFory) return '';
    final sb = StringBuffer();
    sb.writeln('pub fn register_model_types(fory: &mut fory::Fory, base_id: u32) -> Result<(), fory::Error> {');
    sb.writeln('${_indent}let mut id = base_id;');
    void reg(String typeName) {
      sb.writeln('${_indent}fory.register::<$typeName>(id)?; id += 1;');
    }
    void regSer(String typeName) {
      sb.writeln('${_indent}fory.register_serializer::<$typeName>(id)?; id += 1;');
    }

    reg('Color');
    if (!data.useBevyMath) {
      if (!data.useGlam) {
        for (final t in ['Vec2', 'IVec2', 'Vec3', 'IVec3', 'Vec4', 'IVec4']) {
          reg(t);
        }
      }
      reg('Rect');
      reg('IRect');
    }
    if (data.useBevyMath || data.useGlam) {
      for (final t in ['Vec2Fory', 'IVec2Fory', 'Vec3Fory', 'IVec3Fory', 'IVec4Fory']) {
        reg(t);
      }
      regSer('Vec4Fory');
      if (data.useBevyMath) {
        reg('RectFory');
        reg('IRectFory');
      }
    }

    for (final enumEntity in model.cache.allEnums) {
      reg('${data.prefix}${enumEntity.id}${data.postfix}');
    }
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || _isValueWithoutRows(model, classEntity)) continue;
      final idName = _typedIdStructName(model, data, classEntity.id);
      final hasDirectTable = model.cache.allDataTables.any((t) => t.classId == classEntity.id);
      if (hasDirectTable) {
        reg(idName);
      } else if (_getImplementingTableClasses(model, classEntity).isNotEmpty) {
        regSer(idName);
      }
    }
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || classEntity.classType == ClassType.interface) continue;
      reg('${data.prefix}${classEntity.id}${data.postfix}');
    }
    reg('TablesList');
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.exportList == true) {
        reg('${data.prefix}${classEntity.id}${data.postfix}ClassItemsList');
      }
    }
    for (final tableEntity in model.cache.allDataTables) {
      if (tableEntity.exportList == true) {
        reg('${data.prefix}${tableEntity.id}${data.postfix}TableItemsList');
      }
    }
    reg('ItemsLists');
    sb.writeln('${_indent}let _ = id;');
    sb.writeln('${_indent}Ok(())');
    sb.writeln('}');
    return sb.toString();
  }

  String _getStructs(DbModel model, GeneratorRust data) {
    final items = <String>[];
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || classEntity.classType == ClassType.interface) {
        continue;
      }
      final typeName = '${data.prefix}${classEntity.id}${data.postfix}';
      final isValueType = _isValueWithoutRows(model, classEntity);

      final sb = StringBuffer();
      _writeDocComment(sb, classEntity.description);
      sb.writeln(_structDerive(data));
      sb.writeln('pub struct $typeName {');
      if (!isValueType) {
        sb.writeln('${_indent}pub id: String,');
        sb.writeln('${_indent}pub is_global: bool,');
      }
      final allFields = model.cache.getAllFields(classEntity);
      for (final field in allFields) {
        final rustType = _getRustType(model, data, field);
        final rustField = _rustFieldName(field.id);
        if (data.useSerde && rustField != field.id) {
          sb.writeln('${_indent}#[serde(rename = "${field.id}")]');
        }
        _writeDocComment(sb, field.description, _indent);
        final foryAttr = _getForyFieldAttribute(data, field);
        if (foryAttr != null) {
          sb.writeln('${_indent}$foryAttr');
        }
        sb.writeln('${_indent}pub $rustField: $rustType,');
      }
      sb.writeln('}');
      sb.writeln();

      items.add(sb.toString());
    }
    return items.join(_defaultNewLine);
  }

  String _getRustType(DbModel model, GeneratorRust data, ClassMetaFieldDescription field) {
    switch (field.typeInfo.type) {
      case ClassFieldType.bool:
        return 'bool';
      case ClassFieldType.int:
        return 'i32';
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
        return 'i64';
      case ClassFieldType.float:
        return 'f32';
      case ClassFieldType.double:
        return 'f64';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return 'String';
      case ClassFieldType.color:
        return 'Color';
      case ClassFieldType.vector2:
        return 'Vec2';
      case ClassFieldType.vector2Int:
        return 'IVec2';
      case ClassFieldType.vector3:
        return 'Vec3';
      case ClassFieldType.vector3Int:
        return 'IVec3';
      case ClassFieldType.vector4:
        return 'Vec4';
      case ClassFieldType.vector4Int:
        return 'IVec4';
      case ClassFieldType.rectangle:
        return 'Rect';
      case ClassFieldType.rectangleInt:
        return 'IRect';
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(field.typeInfo.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          return '${data.prefix}${classEntity.id}${data.postfix}';
        }
        final idType = _getTypedIdType(model, data, field.typeInfo.classId!);
        return idType != null ? 'Option<$idType>' : 'Option<String>';
      case ClassFieldType.list:
      case ClassFieldType.set:
        final elemType = _getSimpleRustType(model, data, field.valueTypeInfo!);
        return 'Vec<$elemType>';
      case ClassFieldType.listInline:
        final inlineClass = '${data.prefix}${field.valueTypeInfo!.classId!}${data.postfix}';
        return 'Vec<$inlineClass>';
      case ClassFieldType.dictionary:
        final keyType = _getSimpleRustType(model, data, field.keyTypeInfo!);
        final valType = _getSimpleRustType(model, data, field.valueTypeInfo!);
        return 'std::collections::HashMap<$keyType, $valType>';
    }
  }

  String _getSimpleRustType(DbModel model, GeneratorRust data, ClassFieldDescriptionDataInfo type) {
    switch (type.type) {
      case ClassFieldType.bool:
        return 'bool';
      case ClassFieldType.int:
        return 'i32';
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
        return 'i64';
      case ClassFieldType.float:
        return 'f32';
      case ClassFieldType.double:
        return 'f64';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return 'String';
      case ClassFieldType.color:
        return 'Color';
      case ClassFieldType.vector2:
        return 'Vec2';
      case ClassFieldType.vector2Int:
        return 'IVec2';
      case ClassFieldType.vector3:
        return 'Vec3';
      case ClassFieldType.vector3Int:
        return 'IVec3';
      case ClassFieldType.vector4:
        return 'Vec4';
      case ClassFieldType.vector4Int:
        return 'IVec4';
      case ClassFieldType.rectangle:
        return 'Rect';
      case ClassFieldType.rectangleInt:
        return 'IRect';
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(type.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          return '${data.prefix}${classEntity.id}${data.postfix}';
        }
        return _getTypedIdType(model, data, type.classId!) ?? 'String';
      default:
        return 'String';
    }
  }

  List<ClassMetaEntity> _getImplementingTableClasses(DbModel model, ClassMetaEntity entity) {
    final tableClassIds = model.cache.allDataTables.map((t) => t.classId).toSet();
    final implementing = model.cache.getImplementingClasses(entity);
    final allCandidates = [entity, ...implementing];
    final result = <ClassMetaEntity>[];
    final seen = <String>{};
    for (final c in allCandidates) {
      if (!_isValueWithoutRows(model, c) &&
          c.classType != ClassType.undefined &&
          tableClassIds.contains(c.id) &&
          !seen.contains(c.id)) {
        seen.add(c.id);
        result.add(c);
      }
    }
    result.sort((a, b) => a.id.compareTo(b.id));
    return result;
  }

  List<ClassMetaEntity> _getAllTableClasses(DbModel model) {
    final tableClassIds = model.cache.allDataTables.map((t) => t.classId).toSet();
    final result = <ClassMetaEntity>[];
    final seen = <String>{};
    for (final c in model.cache.allClasses) {
      if (!_isValueWithoutRows(model, c) &&
          c.classType != ClassType.undefined &&
          tableClassIds.contains(c.id) &&
          !seen.contains(c.id)) {
        seen.add(c.id);
        result.add(c);
      }
    }
    result.sort((a, b) => a.id.compareTo(b.id));
    return result;
  }

  String _getItemKindEnum(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final generatedRefNames = <String>{};

    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || _isValueWithoutRows(model, classEntity)) {
        continue;
      }
      final implementingTables = _getImplementingTableClasses(model, classEntity);
      if (implementingTables.isEmpty) {
        continue;
      }

      final refName = '${data.prefix}${classEntity.id}Ref';
      generatedRefNames.add(refName);

      sb.writeln('#[derive(Clone, Copy, Debug, PartialEq)]');
      sb.writeln('pub enum $refName<\'a> {');
      for (final tc in implementingTables) {
        final tcTypeName = '${data.prefix}${tc.id}${data.postfix}';
        sb.writeln('${_indent}${tc.id}(&\'a $tcTypeName),');
      }
      sb.writeln('}');
      sb.writeln();

      sb.writeln('impl<\'a> $refName<\'a> {');
      sb.writeln('${_indent}pub fn id(&self) -> &str {');
      sb.writeln('${_indent}${_indent}match self {');
      for (final tc in implementingTables) {
        sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => &item.id,');
      }
      sb.writeln('${_indent}${_indent}}');
      sb.writeln('${_indent}}');
      sb.writeln();
      sb.writeln('${_indent}pub fn is_global(&self) -> bool {');
      sb.writeln('${_indent}${_indent}match self {');
      for (final tc in implementingTables) {
        sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => item.is_global,');
      }
      sb.writeln('${_indent}${_indent}}');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();

      // Trait implementations for ref enum
      if (classEntity.classType == ClassType.interface) {
        final ifaces = <ClassMetaEntity>[classEntity, ...model.cache.getParentInterfaces(classEntity)].toSet();
        for (final iface in ifaces) {
          final ifaceTraitName = '${data.prefix}${iface.id}${data.postfix}';
          sb.writeln('impl<\'a> $ifaceTraitName for $refName<\'a> {');
          final validParents = iface.interfaces.whereType<String>().where((i) => i.isNotEmpty).toList();
          final ifaceParentFieldIds = validParents
              .expand((i) => model.cache.getAllFieldsByClassId(i) ?? <ClassMetaFieldDescription>[])
              .map((f) => f.id)
              .toSet();
          for (final field in iface.fields) {
            if (!ifaceParentFieldIds.contains(field.id)) {
              final retType = _getRustGetterReturnType(model, data, field);
              final escapedField = _rustFieldName(field.id);
              sb.writeln('${_indent}fn $escapedField(&self) -> $retType {');
              sb.writeln('${_indent}${_indent}match self {');
              for (final tc in implementingTables) {
                sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => $ifaceTraitName::$escapedField(*item),');
              }
              sb.writeln('${_indent}${_indent}}');
              sb.writeln('${_indent}}');
            }
          }
          sb.writeln('}');
          sb.writeln();
        }
      } else {
        final classTraits = <ClassMetaEntity>[classEntity, ...model.cache.getParentClasses(classEntity)].toSet();
        for (final c in classTraits) {
          final traitName = '${data.prefix}${c.id}Trait${data.postfix}';
          sb.writeln('impl<\'a> $traitName for $refName<\'a> {');
          final inheritedFieldIds = <String>{};
          if (c.parent != null && c.parent!.isNotEmpty) {
            inheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(c.parent!)?.map((f) => f.id) ?? []);
          }
          for (final iface in c.interfaces.whereType<String>().where((i) => i.isNotEmpty)) {
            inheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(iface)?.map((f) => f.id) ?? []);
          }
          if (c.parent == null || c.parent!.isEmpty) {
            sb.writeln('${_indent}fn id(&self) -> &str {');
            sb.writeln('${_indent}${_indent}match self {');
            for (final tc in implementingTables) {
              sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => $traitName::id(*item),');
            }
            sb.writeln('${_indent}${_indent}}');
            sb.writeln('${_indent}}');
            sb.writeln('${_indent}fn is_global(&self) -> bool {');
            sb.writeln('${_indent}${_indent}match self {');
            for (final tc in implementingTables) {
              sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => $traitName::is_global(*item),');
            }
            sb.writeln('${_indent}${_indent}}');
            sb.writeln('${_indent}}');
          }
          for (final field in c.fields) {
            if (!inheritedFieldIds.contains(field.id)) {
              final retType = _getRustGetterReturnType(model, data, field);
              final escapedField = _rustFieldName(field.id);
              sb.writeln('${_indent}fn $escapedField(&self) -> $retType {');
              sb.writeln('${_indent}${_indent}match self {');
              for (final tc in implementingTables) {
                sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => $traitName::$escapedField(*item),');
              }
              sb.writeln('${_indent}${_indent}}');
              sb.writeln('${_indent}}');
            }
          }
          sb.writeln('}');
          sb.writeln();
        }

        final allInterfaces = _getAllInterfaces(model, classEntity);
        for (final iface in allInterfaces) {
          final ifaceTraitName = '${data.prefix}${iface.id}${data.postfix}';
          sb.writeln('impl<\'a> $ifaceTraitName for $refName<\'a> {');
          final ifaceValidParents = iface.interfaces.whereType<String>().where((i) => i.isNotEmpty).toList();
          final ifaceParentFieldIds = ifaceValidParents
              .expand((i) => model.cache.getAllFieldsByClassId(i) ?? <ClassMetaFieldDescription>[])
              .map((f) => f.id)
              .toSet();
          for (final field in iface.fields) {
            if (!ifaceParentFieldIds.contains(field.id)) {
              final retType = _getRustGetterReturnType(model, data, field);
              final escapedField = _rustFieldName(field.id);
              sb.writeln('${_indent}fn $escapedField(&self) -> $retType {');
              sb.writeln('${_indent}${_indent}match self {');
              for (final tc in implementingTables) {
                sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => $ifaceTraitName::$escapedField(*item),');
              }
              sb.writeln('${_indent}${_indent}}');
              sb.writeln('${_indent}}');
            }
          }
          sb.writeln('}');
          sb.writeln();
        }
      }

      // ModelCollection & ModelItemLookup
      sb.writeln('impl<\'a> ${data.prefix}Collection<\'a> for $refName<\'a> {');
      sb.writeln('${_indent}type Output = Vec<Self>;');
      sb.writeln('${_indent}fn get_all_from_root(root: &\'a ${data.prefix}Root${data.postfix}) -> Self::Output {');
      sb.writeln('${_indent}${_indent}let mut result = Vec::new();');
      for (final tc in implementingTables) {
        final tables = model.cache.allDataTables.where((t) => t.classId == tc.id);
        for (final t in tables) {
          sb.writeln('${_indent}${_indent}for item in &root.tables.${_rustFieldName(t.id)} {');
          sb.writeln('${_indent}${_indent}${_indent}result.push(Self::${tc.id}(item));');
          sb.writeln('${_indent}${_indent}}');
        }
      }
      sb.writeln('${_indent}${_indent}result');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();

      sb.writeln('impl<\'a> ${data.prefix}ItemLookup<\'a> for $refName<\'a> {');
      sb.writeln('${_indent}type Output = Self;');
      sb.writeln('${_indent}fn get_from_root(root: &\'a ${data.prefix}Root${data.postfix}, id: &str) -> Option<Self::Output> {');
      for (final tc in implementingTables) {
        final tables = model.cache.allDataTables.where((t) => t.classId == tc.id).toList();
        final lowerName = tc.id.toLowerCase();
        if (tables.length == 1) {
          sb.writeln('${_indent}${_indent}if let Some(&(_, idx)) = root.${lowerName}_by_id.get(id) {');
          sb.writeln('${_indent}${_indent}${_indent}return Some(Self::${tc.id}(&root.tables.${_rustFieldName(tables[0].id)}[idx]));');
          sb.writeln('${_indent}${_indent}}');
        } else if (tables.length > 1) {
          sb.writeln('${_indent}${_indent}if let Some(&(table_idx, idx)) = root.${lowerName}_by_id.get(id) {');
          sb.writeln('${_indent}${_indent}${_indent}return match table_idx {');
          for (var ti = 0; ti < tables.length; ti++) {
            sb.writeln('${_indent}${_indent}${_indent}${_indent}$ti => Some(Self::${tc.id}(&root.tables.${_rustFieldName(tables[ti].id)}[idx])),');
          }
          sb.writeln('${_indent}${_indent}${_indent}${_indent}_ => None,');
          sb.writeln('${_indent}${_indent}${_indent}};');
          sb.writeln('${_indent}${_indent}}');
        }
      }
      sb.writeln('${_indent}${_indent}None');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();
    }

    final rootItemRefName = '${data.prefix}ItemRef';
    if (!generatedRefNames.contains(rootItemRefName)) {
      final allTableClasses = _getAllTableClasses(model);
      if (allTableClasses.isNotEmpty) {
        sb.writeln('#[derive(Clone, Copy, Debug, PartialEq)]');
        sb.writeln('pub enum $rootItemRefName<\'a> {');
        for (final tc in allTableClasses) {
          final tcTypeName = '${data.prefix}${tc.id}${data.postfix}';
          sb.writeln('${_indent}${tc.id}(&\'a $tcTypeName),');
        }
        sb.writeln('}');
        sb.writeln();

        sb.writeln('impl<\'a> $rootItemRefName<\'a> {');
        sb.writeln('${_indent}pub fn id(&self) -> &str {');
        sb.writeln('${_indent}${_indent}match self {');
        for (final tc in allTableClasses) {
          sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => &item.id,');
        }
        sb.writeln('${_indent}${_indent}}');
        sb.writeln('${_indent}}');
        sb.writeln();
        sb.writeln('${_indent}pub fn is_global(&self) -> bool {');
        sb.writeln('${_indent}${_indent}match self {');
        for (final tc in allTableClasses) {
          sb.writeln('${_indent}${_indent}${_indent}Self::${tc.id}(item) => item.is_global,');
        }
        sb.writeln('${_indent}${_indent}}');
        sb.writeln('${_indent}}');
        sb.writeln('}');
        sb.writeln();

        sb.writeln('impl<\'a> ${data.prefix}Collection<\'a> for $rootItemRefName<\'a> {');
        sb.writeln('${_indent}type Output = Vec<Self>;');
        sb.writeln('${_indent}fn get_all_from_root(root: &\'a ${data.prefix}Root${data.postfix}) -> Self::Output {');
        sb.writeln('${_indent}${_indent}let mut result = Vec::new();');
        for (final tc in allTableClasses) {
          final tables = model.cache.allDataTables.where((t) => t.classId == tc.id);
          for (final t in tables) {
            sb.writeln('${_indent}${_indent}for item in &root.tables.${_rustFieldName(t.id)} {');
            sb.writeln('${_indent}${_indent}${_indent}result.push(Self::${tc.id}(item));');
            sb.writeln('${_indent}${_indent}}');
          }
        }
        sb.writeln('${_indent}${_indent}result');
        sb.writeln('${_indent}}');
        sb.writeln('}');
        sb.writeln();

        sb.writeln('impl<\'a> ${data.prefix}ItemLookup<\'a> for $rootItemRefName<\'a> {');
        sb.writeln('${_indent}type Output = Self;');
        sb.writeln('${_indent}fn get_from_root(root: &\'a ${data.prefix}Root${data.postfix}, id: &str) -> Option<Self::Output> {');
        for (final tc in allTableClasses) {
          final tables = model.cache.allDataTables.where((t) => t.classId == tc.id).toList();
          final lowerName = tc.id.toLowerCase();
          if (tables.length == 1) {
            sb.writeln('${_indent}${_indent}if let Some(&(_, idx)) = root.${lowerName}_by_id.get(id) {');
            sb.writeln('${_indent}${_indent}${_indent}return Some(Self::${tc.id}(&root.tables.${_rustFieldName(tables[0].id)}[idx]));');
            sb.writeln('${_indent}${_indent}}');
          } else if (tables.length > 1) {
            sb.writeln('${_indent}${_indent}if let Some(&(table_idx, idx)) = root.${lowerName}_by_id.get(id) {');
            sb.writeln('${_indent}${_indent}${_indent}return match table_idx {');
            for (var ti = 0; ti < tables.length; ti++) {
              sb.writeln('${_indent}${_indent}${_indent}${_indent}$ti => Some(Self::${tc.id}(&root.tables.${_rustFieldName(tables[ti].id)}[idx])),');
            }
            sb.writeln('${_indent}${_indent}${_indent}${_indent}_ => None,');
            sb.writeln('${_indent}${_indent}${_indent}};');
            sb.writeln('${_indent}${_indent}}');
          }
        }
        sb.writeln('${_indent}${_indent}None');
        sb.writeln('${_indent}}');
        sb.writeln('}');
        sb.writeln();
      }
    }

    return sb.toString();
  }

  String _getTablesStruct(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    sb.writeln(_structDerive(data));
    sb.writeln('pub struct TablesList {');
    for (final table in model.cache.allDataTables) {
      final className = '${data.prefix}${table.classId}${data.postfix}';
      final rustTable = _rustFieldName(table.id);
      if (data.useSerde && rustTable != table.id) {
        sb.writeln('${_indent}#[serde(rename = "${table.id}")]');
      }
      sb.writeln('${_indent}pub $rustTable: Vec<$className>,');
    }
    sb.writeln('}');
    return sb.toString();
  }

  String? _getListTargetType(DbModel model, GeneratorRust data, ClassMetaEntity classEntity) {
    if (model.cache.allDataTables.any((t) => t.classId == classEntity.id)) {
      return '${data.prefix}${classEntity.id}${data.postfix}';
    }
    if (_getImplementingTableClasses(model, classEntity).isNotEmpty) {
      return '${data.prefix}${classEntity.id}Ref<\'a>';
    }
    return null;
  }

  List<({String tableId, String classId, String rowId})> _getExportedClassRows(DbModel model, ClassMetaEntity classEntity) {
    final thisAndParentClasses = model.cache.getImplementingClasses(classEntity).concat([classEntity]).map((e) => e.id).toSet();
    final seenFieldNames = <String>{};
    final result = <({String tableId, String classId, String rowId})>[];
    for (final table in model.cache.allDataTables) {
      if (!thisAndParentClasses.contains(table.classId)) continue;
      for (final row in table.rows) {
        if (row.id.isEmpty) continue;
        final fieldName = row.id.toLowerCase();
        if (seenFieldNames.add(fieldName)) {
          result.add((tableId: table.id, classId: table.classId, rowId: row.id));
        }
      }
    }
    return result;
  }

  List<String> _getExportedTableRowIds(TableMetaEntity tableEntity) {
    final seenFieldNames = <String>{};
    final result = <String>[];
    for (final row in tableEntity.rows) {
      if (row.id.isEmpty) continue;
      final fieldName = row.id.toLowerCase();
      if (seenFieldNames.add(fieldName)) {
        result.add(row.id);
      }
    }
    return result;
  }

  String _getTableListFieldName(TableMetaEntity tableEntity, Set<String> usedClassFieldNames) {
    final baseName = tableEntity.id.toLowerCase();
    return usedClassFieldNames.contains(baseName) ? '${baseName}_table' : baseName;
  }

  void _writeItemsListStruct(
    StringBuffer sb,
    GeneratorRust data,
    String structName,
    List<String> rowIds,
    String? targetLookupType,
  ) {
    sb.writeln(_structDerive(data));
    sb.writeln('pub struct $structName {');
    for (final rowId in rowIds) {
      sb.writeln('${_indent}pub ${_escapeIdentifier(rowId.toLowerCase())}: Option<String>,');
    }
    sb.writeln('}');
    sb.writeln();

    if (rowIds.isNotEmpty && targetLookupType != null) {
      final returnType = targetLookupType.endsWith("<'a>") ? targetLookupType : "&'a $targetLookupType";
      sb.writeln('impl $structName {');
      for (final rowId in rowIds) {
        final fieldName = _escapeIdentifier(rowId.toLowerCase());
        sb.writeln('${_indent}/// Panics if the loaded data has no such row.');
        sb.writeln('${_indent}pub fn $fieldName<\'a>(&self, root: &\'a ${data.prefix}Root${data.postfix}) -> $returnType {');
        sb.writeln('${_indent}${_indent}self.$fieldName.as_deref().and_then(|id| root.get::<$targetLookupType>(id)).expect("the data has no row \'$rowId\'")');
        sb.writeln('${_indent}}');
      }
      sb.writeln('}');
      sb.writeln();
    }
  }

  String _getListsStruct(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final itemsListsFields = <({String fieldName, String structName})>[];
    final usedClassFieldNames = <String>{};

    for (final classEntity in model.cache.allClasses) {
      if (classEntity.exportList != true) continue;
      final structName = '${data.prefix}${classEntity.id}${data.postfix}ClassItemsList';
      final fieldName = classEntity.id.toLowerCase();
      usedClassFieldNames.add(fieldName);
      itemsListsFields.add((fieldName: _escapeIdentifier(fieldName), structName: structName));

      final rowIds = _getExportedClassRows(model, classEntity).map((e) => e.rowId).toList();
      final targetLookupType = _getListTargetType(model, data, classEntity);
      _writeItemsListStruct(sb, data, structName, rowIds, targetLookupType);
    }

    for (final tableEntity in model.cache.allDataTables) {
      if (tableEntity.exportList != true) continue;
      final structName = '${data.prefix}${tableEntity.id}${data.postfix}TableItemsList';
      final fieldName = _escapeIdentifier(_getTableListFieldName(tableEntity, usedClassFieldNames));
      itemsListsFields.add((fieldName: fieldName, structName: structName));

      final rowIds = _getExportedTableRowIds(tableEntity);
      final classEntity = model.cache.getEntity(tableEntity.classId) as ClassMetaEntity?;
      final targetLookupType = classEntity != null ? _getListTargetType(model, data, classEntity) : null;
      _writeItemsListStruct(sb, data, structName, rowIds, targetLookupType);
    }

    sb.writeln(_structDerive(data));
    sb.writeln('pub struct ItemsLists {');
    for (final field in itemsListsFields) {
      sb.writeln('${_indent}pub ${field.fieldName}: ${field.structName},');
    }
    sb.writeln('}');
    return sb.toString();
  }

  String _getListBuilders(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final usedClassFieldNames = <String>{};

    for (final classEntity in model.cache.allClasses) {
      if (classEntity.exportList != true) continue;
      final rawListFieldName = classEntity.id.toLowerCase();
      usedClassFieldNames.add(rawListFieldName);
      final listFieldName = _escapeIdentifier(rawListFieldName);

      for (final item in _getExportedClassRows(model, classEntity)) {
        final classLower = item.classId.toLowerCase();
        final rowField = _escapeIdentifier(item.rowId.toLowerCase());
        sb.writeln('${_indent}${_indent}if root.${classLower}_by_id.contains_key("${item.rowId}") {');
        sb.writeln('${_indent}${_indent}${_indent}root.lists.$listFieldName.$rowField = Some("${item.rowId}".to_string());');
        sb.writeln('${_indent}${_indent}}');
      }
    }

    for (final tableEntity in model.cache.allDataTables) {
      if (tableEntity.exportList != true) continue;
      final listFieldName = _escapeIdentifier(_getTableListFieldName(tableEntity, usedClassFieldNames));
      final classEntity = model.cache.getEntity(tableEntity.classId) as ClassMetaEntity?;
      if (classEntity == null || !_hasRowIds(model, classEntity)) continue;

      for (final rowId in _getExportedTableRowIds(tableEntity)) {
        final rowField = _escapeIdentifier(rowId.toLowerCase());
        sb.writeln('${_indent}${_indent}if root.tables.${_rustFieldName(tableEntity.id)}.iter().any(|item| item.id == "$rowId") {');
        sb.writeln('${_indent}${_indent}${_indent}root.lists.$listFieldName.$rowField = Some("$rowId".to_string());');
        sb.writeln('${_indent}${_indent}}');
      }
    }

    return sb.toString();
  }

  String _getTableClassMap(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final table in model.cache.allDataTables) {
      sb.writeln('${_indent}${_indent}"${table.id}" => "${table.classId}",');
    }
    return sb.toString();
  }

  bool _isTypedIdTypeInfo(DbModel model, GeneratorRust data, ClassFieldDescriptionDataInfo? typeInfo) =>
      typeInfo != null && typeInfo.type == ClassFieldType.reference && _getTypedIdType(model, data, typeInfo.classId!) != null;

  String _resolveTypedIdExpr(DbModel model, GeneratorRust data, String targetClassId, String idVar) {
    final tables = model.cache.allDataTables.where((t) => t.classId == targetClassId).toList();
    final idType = _typedIdStructName(model, data, targetClassId);
    if (tables.isNotEmpty) {
      final lower = targetClassId.toLowerCase();
      if (tables.length == 1) {
        return 'root.${lower}_by_id.get($idVar.as_str()).map(|&(_, idx)| $idType::new(idx as u32))';
      }
      return 'root.${lower}_by_id.get($idVar.as_str()).map(|&(ti, idx)| $idType::new(ti as u16, idx as u32))';
    }
    final implementing = _getImplementingTableClasses(model, model.cache.getEntity(targetClassId) as ClassMetaEntity);
    if (implementing.isEmpty) return 'None::<String>';
    final parts = <String>[];
    for (var i = 0; i < implementing.length; i++) {
      final tc = implementing[i];
      final tcLower = tc.id.toLowerCase();
      final tcIdType = _typedIdStructName(model, data, tc.id);
      final tcTables = model.cache.allDataTables.where((t) => t.classId == tc.id).length;
      final ctor = tcTables == 1 ? '$tcIdType::new(idx as u32)' : '$tcIdType::new(ti as u16, idx as u32)';
      final cond = i == 0 ? 'if' : 'else if';
      parts.add('$cond let Some(&(ti, idx)) = root.${tcLower}_by_id.get($idVar.as_str()) { let _ = ti; Some($idType::${tc.id}($ctor)) }');
    }
    parts.add('else { None }');
    return parts.join(' ');
  }

  String _getTableParsers(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final allTables = model.cache.allDataTables.toList();
    for (var ti = 0; ti < allTables.length; ti++) {
      final table = allTables[ti];
      final className = '${data.prefix}${table.classId}${data.postfix}';
      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null) continue;
      final tableField = _rustFieldName(table.id);
      final allFields = model.cache.getAllFields(classEntity);

      for (var fi = 0; fi < allFields.length; fi++) {
        final field = allFields[fi];
        if (_isTypedIdTypeInfo(model, data, field.typeInfo)) {
          sb.writeln('${_indent}${_indent}let mut pending_t${ti}_f$fi: Vec<(usize, String)> = Vec::new();');
        } else if ((field.typeInfo.type == ClassFieldType.list || field.typeInfo.type == ClassFieldType.set) &&
            _isTypedIdTypeInfo(model, data, field.valueTypeInfo)) {
          sb.writeln('${_indent}${_indent}let mut pending_t${ti}_f$fi: Vec<(usize, Vec<String>)> = Vec::new();');
        } else if (field.typeInfo.type == ClassFieldType.dictionary &&
            (_isTypedIdTypeInfo(model, data, field.keyTypeInfo) || _isTypedIdTypeInfo(model, data, field.valueTypeInfo))) {
          sb.writeln('${_indent}${_indent}let mut pending_t${ti}_f$fi: Vec<(usize, serde_json::Map<String, serde_json::Value>)> = Vec::new();');
        } else if (field.typeInfo.type == ClassFieldType.listInline) {
          final inlineEntity = model.cache.getEntity(field.valueTypeInfo!.classId!) as ClassMetaEntity?;
          final inlineFields = inlineEntity != null ? model.cache.getAllFields(inlineEntity) : <ClassMetaFieldDescription>[];
          for (var sfi = 0; sfi < inlineFields.length; sfi++) {
            final sf = inlineFields[sfi];
            if (_isTypedIdTypeInfo(model, data, sf.typeInfo)) {
              sb.writeln('${_indent}${_indent}let mut pending_t${ti}_f${fi}_sf$sfi: Vec<(usize, usize, String)> = Vec::new();');
            } else if ((sf.typeInfo.type == ClassFieldType.list || sf.typeInfo.type == ClassFieldType.set) &&
                _isTypedIdTypeInfo(model, data, sf.valueTypeInfo)) {
              sb.writeln('${_indent}${_indent}let mut pending_t${ti}_f${fi}_sf$sfi: Vec<(usize, usize, Vec<String>)> = Vec::new();');
            } else if (sf.typeInfo.type == ClassFieldType.dictionary &&
                (_isTypedIdTypeInfo(model, data, sf.keyTypeInfo) || _isTypedIdTypeInfo(model, data, sf.valueTypeInfo))) {
              sb.writeln('${_indent}${_indent}let mut pending_t${ti}_f${fi}_sf$sfi: Vec<(usize, usize, serde_json::Map<String, serde_json::Value>)> = Vec::new();');
            }
          }
        }
      }

      sb.writeln('${_indent}${_indent}context.location.clear();');
      sb.writeln('${_indent}${_indent}if let Some(list) = tables_val.get("${table.id}").and_then(|v| v.as_array()) {');
      sb.writeln('${_indent}${_indent}${_indent}for (row_idx, row_val) in list.iter().enumerate() {');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}if let Some(row_map) = row_val.as_object() {');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}let id = row_map.get("id").and_then(|v| v.as_str()).map(|s| s.to_string()).unwrap_or_else(|| format!("${table.id}_{row_idx}"));');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}let is_global = row_map.contains_key("id");');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}context.location = format!("${table.id}/{id}");');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}context.field = "";');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}require_fields(row_map, "Row", &[${_fieldNames(allFields)}], context);');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}let item = $className {');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}id: id.clone(),');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}is_global,');

      for (final field in allFields) {
        final parseExpr = _getFieldParseExpr(model, data, field, mapVar: 'row_map');
        sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_rustFieldName(field.id)}: $parseExpr,');
      }

      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}};');

      for (var fi = 0; fi < allFields.length; fi++) {
        final field = allFields[fi];
        if (_isTypedIdTypeInfo(model, data, field.typeInfo)) {
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(ref_id) = row_map.get("${field.id}").and_then(|v| v.as_str()).filter(|s| !s.is_empty()) {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}pending_t${ti}_f$fi.push((tables.$tableField.len(), ref_id.to_string()));');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}}');
        } else if ((field.typeInfo.type == ClassFieldType.list || field.typeInfo.type == ClassFieldType.set) &&
            _isTypedIdTypeInfo(model, data, field.valueTypeInfo)) {
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(arr) = row_map.get("${field.id}").and_then(|v| v.as_array()) {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}let ids: Vec<String> = arr.iter().filter_map(|v| v.as_str().map(|s| s.to_string())).collect();');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if !ids.is_empty() { pending_t${ti}_f$fi.push((tables.$tableField.len(), ids)); }');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}}');
        } else if (field.typeInfo.type == ClassFieldType.dictionary &&
            (_isTypedIdTypeInfo(model, data, field.keyTypeInfo) || _isTypedIdTypeInfo(model, data, field.valueTypeInfo))) {
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(obj) = row_map.get("${field.id}").and_then(|v| v.as_object()) {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if !obj.is_empty() { pending_t${ti}_f$fi.push((tables.$tableField.len(), obj.clone())); }');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}}');
        } else if (field.typeInfo.type == ClassFieldType.listInline) {
          final inlineEntity = model.cache.getEntity(field.valueTypeInfo!.classId!) as ClassMetaEntity?;
          final inlineFields = inlineEntity != null ? model.cache.getAllFields(inlineEntity) : <ClassMetaFieldDescription>[];
          final hasPendingSub = inlineFields.any((sf) =>
              _isTypedIdTypeInfo(model, data, sf.typeInfo) ||
              ((sf.typeInfo.type == ClassFieldType.list || sf.typeInfo.type == ClassFieldType.set) &&
                  _isTypedIdTypeInfo(model, data, sf.valueTypeInfo)) ||
              (sf.typeInfo.type == ClassFieldType.dictionary &&
                  (_isTypedIdTypeInfo(model, data, sf.keyTypeInfo) || _isTypedIdTypeInfo(model, data, sf.valueTypeInfo))));
          if (hasPendingSub) {
            sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(arr) = row_map.get("${field.id}").and_then(|v| v.as_array()) {');
            sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}for (inline_idx, sub_val) in arr.iter().enumerate() {');
            sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(sub_map) = sub_val.as_object() {');
            for (var sfi = 0; sfi < inlineFields.length; sfi++) {
              final sf = inlineFields[sfi];
              if (_isTypedIdTypeInfo(model, data, sf.typeInfo)) {
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(ref_id) = sub_map.get("${sf.id}").and_then(|v| v.as_str()).filter(|s| !s.is_empty()) {');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}pending_t${ti}_f${fi}_sf$sfi.push((tables.$tableField.len(), inline_idx, ref_id.to_string()));');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}}');
              } else if ((sf.typeInfo.type == ClassFieldType.list || sf.typeInfo.type == ClassFieldType.set) &&
                  _isTypedIdTypeInfo(model, data, sf.valueTypeInfo)) {
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(sub_arr) = sub_map.get("${sf.id}").and_then(|v| v.as_array()) {');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}let ids: Vec<String> = sub_arr.iter().filter_map(|v| v.as_str().map(|s| s.to_string())).collect();');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if !ids.is_empty() { pending_t${ti}_f${fi}_sf$sfi.push((tables.$tableField.len(), inline_idx, ids)); }');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}}');
              } else if (sf.typeInfo.type == ClassFieldType.dictionary &&
                  (_isTypedIdTypeInfo(model, data, sf.keyTypeInfo) || _isTypedIdTypeInfo(model, data, sf.valueTypeInfo))) {
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if let Some(sub_obj) = sub_map.get("${sf.id}").and_then(|v| v.as_object()) {');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}if !sub_obj.is_empty() { pending_t${ti}_f${fi}_sf$sfi.push((tables.$tableField.len(), inline_idx, sub_obj.clone())); }');
                sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}}');
              }
            }
            sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}}');
            sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}${_indent}}');
            sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}}');
          }
        }
      }

      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}tables.$tableField.push(item);');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}} else {');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}context.log_error(format!("Row {row_idx} of the table \'${table.id}\' is not an object"));');
      sb.writeln('${_indent}${_indent}${_indent}${_indent}}');
      sb.writeln('${_indent}${_indent}${_indent}}');
      sb.writeln('${_indent}${_indent}} else {');
      sb.writeln('${_indent}${_indent}${_indent}context.log_error("The table \'${table.id}\' is missing or is not a list");');
      sb.writeln('${_indent}${_indent}}');
    }
    if (allTables.isNotEmpty) {
      final known = allTables.map((t) => '"${t.id}"').join(' | ');
      sb.writeln('${_indent}${_indent}context.location.clear();');
      sb.writeln('${_indent}${_indent}for name in tables_val.keys().filter(|name| !matches!(name.as_str(), $known)) {');
      sb.writeln('${_indent}${_indent}${_indent}context.log_error(format!("Unknown table \'{name}\'"));');
      sb.writeln('${_indent}${_indent}}');
    }
    return sb.toString();
  }

  String _fieldNames(Iterable<ClassMetaFieldDescription> fields) => fields.map((f) => '"${f.id}"').join(', ');

  String _getPendingIdResolvers(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final allTables = model.cache.allDataTables.toList();

    void emitDictResolver(String indent, ClassMetaFieldDescription f, String targetExpr, String objVar, String ctxLabel) {
      final keyIsTyped = _isTypedIdTypeInfo(model, data, f.keyTypeInfo);
      final valIsTyped = _isTypedIdTypeInfo(model, data, f.valueTypeInfo);
      sb.writeln('${indent}for (k, v) in $objVar {');
      sb.writeln('${indent}${_indent}context.location = "$ctxLabel".to_string();');
      sb.writeln('${indent}${_indent}context.field = "";');
      if (keyIsTyped) {
        final keyResolve = _resolveTypedIdExpr(model, data, f.keyTypeInfo!.classId!, 'k');
        sb.writeln('${indent}${_indent}let Some(rk) = ($keyResolve) else { context.log_error(format!("Unresolved reference key \'{k}\'")); continue; };');
      } else {
        final keyParser = _getSimpleKeyParser(model, data, f.keyTypeInfo!);
        sb.writeln('${indent}${_indent}let rk = ($keyParser)(&k, context);');
      }
      if (valIsTyped) {
        sb.writeln('${indent}${_indent}let val_str = parse_string(Some(&v), context);');
        sb.writeln('${indent}${_indent}if val_str.is_empty() { continue; }');
        final valResolve = _resolveTypedIdExpr(model, data, f.valueTypeInfo!.classId!, 'val_str');
        sb.writeln('${indent}${_indent}let Some(rv) = ($valResolve) else { context.log_error(format!("Unresolved reference \'{val_str}\'")); continue; };');
      } else {
        final valParser = _getSimpleElementParser(model, data, f.valueTypeInfo!);
        sb.writeln('${indent}${_indent}let rv = ($valParser)(&v, context);');
      }
      sb.writeln('${indent}${_indent}$targetExpr.insert(rk, rv);');
      sb.writeln('${indent}}');
      sb.writeln('${indent}context.location.clear();');
    }

    for (var ti = 0; ti < allTables.length; ti++) {
      final table = allTables[ti];
      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null) continue;
      final tableField = _rustFieldName(table.id);
      final allFields = model.cache.getAllFields(classEntity);

      for (var fi = 0; fi < allFields.length; fi++) {
        final field = allFields[fi];
        final rustField = _rustFieldName(field.id);
        if (_isTypedIdTypeInfo(model, data, field.typeInfo)) {
          final resolve = _resolveTypedIdExpr(model, data, field.typeInfo.classId!, 'ref_id');
          sb.writeln('${_indent}${_indent}for (row_idx, ref_id) in pending_t${ti}_f$fi {');
          sb.writeln('${_indent}${_indent}${_indent}if let Some(tid) = $resolve {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}root.tables.$tableField[row_idx].$rustField = Some(tid);');
          sb.writeln('${_indent}${_indent}${_indent}} else {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}context.log_error(format!("Unresolved reference \'{ref_id}\' in ${table.id}.${field.id}"));');
          sb.writeln('${_indent}${_indent}${_indent}}');
          sb.writeln('${_indent}${_indent}}');
        } else if ((field.typeInfo.type == ClassFieldType.list || field.typeInfo.type == ClassFieldType.set) &&
            _isTypedIdTypeInfo(model, data, field.valueTypeInfo)) {
          final resolve = _resolveTypedIdExpr(model, data, field.valueTypeInfo!.classId!, 'ref_id');
          sb.writeln('${_indent}${_indent}for (row_idx, ids) in pending_t${ti}_f$fi {');
          sb.writeln('${_indent}${_indent}${_indent}for ref_id in ids {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}if ref_id.is_empty() { continue; }');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}if let Some(tid) = $resolve {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}root.tables.$tableField[row_idx].$rustField.push(tid);');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}} else {');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}context.log_error(format!("Unresolved reference \'{ref_id}\' in ${table.id}.${field.id}"));');
          sb.writeln('${_indent}${_indent}${_indent}${_indent}}');
          sb.writeln('${_indent}${_indent}${_indent}}');
          sb.writeln('${_indent}${_indent}}');
        } else if (field.typeInfo.type == ClassFieldType.dictionary &&
            (_isTypedIdTypeInfo(model, data, field.keyTypeInfo) || _isTypedIdTypeInfo(model, data, field.valueTypeInfo))) {
          sb.writeln('${_indent}${_indent}for (row_idx, obj) in pending_t${ti}_f$fi {');
          emitDictResolver('${_indent}${_indent}${_indent}', field, 'root.tables.$tableField[row_idx].$rustField', 'obj', '${table.id}.${field.id}');
          sb.writeln('${_indent}${_indent}}');
        } else if (field.typeInfo.type == ClassFieldType.listInline) {
          final inlineEntity = model.cache.getEntity(field.valueTypeInfo!.classId!) as ClassMetaEntity?;
          final inlineFields = inlineEntity != null ? model.cache.getAllFields(inlineEntity) : <ClassMetaFieldDescription>[];
          for (var sfi = 0; sfi < inlineFields.length; sfi++) {
            final sf = inlineFields[sfi];
            final subRustField = _rustFieldName(sf.id);
            if (_isTypedIdTypeInfo(model, data, sf.typeInfo)) {
              final resolve = _resolveTypedIdExpr(model, data, sf.typeInfo.classId!, 'ref_id');
              sb.writeln('${_indent}${_indent}for (row_idx, inline_idx, ref_id) in pending_t${ti}_f${fi}_sf$sfi {');
              sb.writeln('${_indent}${_indent}${_indent}if let Some(tid) = $resolve {');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}root.tables.$tableField[row_idx].$rustField[inline_idx].$subRustField = Some(tid);');
              sb.writeln('${_indent}${_indent}${_indent}} else {');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}context.log_error(format!("Unresolved reference \'{ref_id}\' in ${table.id}.${field.id}.{}.${sf.id}", inline_idx));');
              sb.writeln('${_indent}${_indent}${_indent}}');
              sb.writeln('${_indent}${_indent}}');
            } else if ((sf.typeInfo.type == ClassFieldType.list || sf.typeInfo.type == ClassFieldType.set) &&
                _isTypedIdTypeInfo(model, data, sf.valueTypeInfo)) {
              final resolve = _resolveTypedIdExpr(model, data, sf.valueTypeInfo!.classId!, 'ref_id');
              sb.writeln('${_indent}${_indent}for (row_idx, inline_idx, ids) in pending_t${ti}_f${fi}_sf$sfi {');
              sb.writeln('${_indent}${_indent}${_indent}for ref_id in ids {');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}if ref_id.is_empty() { continue; }');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}if let Some(tid) = $resolve {');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}root.tables.$tableField[row_idx].$rustField[inline_idx].$subRustField.push(tid);');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}} else {');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}${_indent}context.log_error(format!("Unresolved reference \'{ref_id}\' in ${table.id}.${field.id}.{}.${sf.id}", inline_idx));');
              sb.writeln('${_indent}${_indent}${_indent}${_indent}}');
              sb.writeln('${_indent}${_indent}${_indent}}');
              sb.writeln('${_indent}${_indent}}');
            } else if (sf.typeInfo.type == ClassFieldType.dictionary &&
                (_isTypedIdTypeInfo(model, data, sf.keyTypeInfo) || _isTypedIdTypeInfo(model, data, sf.valueTypeInfo))) {
              sb.writeln('${_indent}${_indent}for (row_idx, inline_idx, obj) in pending_t${ti}_f${fi}_sf$sfi {');
              emitDictResolver('${_indent}${_indent}${_indent}', sf, 'root.tables.$tableField[row_idx].$rustField[inline_idx].$subRustField', 'obj', '${table.id}.${field.id}.${sf.id}');
              sb.writeln('${_indent}${_indent}}');
            }
          }
        }
      }
    }
    return sb.toString();
  }

  String _getFieldParseExpr(DbModel model, GeneratorRust data, ClassMetaFieldDescription field, {String mapVar = 'row_map', int inlineDepth = 0}) {
    final rawVal = 'field($mapVar, "${field.id}", context)';
    switch (field.typeInfo.type) {
      case ClassFieldType.bool:
        return 'parse_bool($rawVal, context)';
      case ClassFieldType.int:
        return 'parse_i32($rawVal, context)';
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
        return 'parse_i64($rawVal, context)';
      case ClassFieldType.float:
        return 'parse_f32($rawVal, context)';
      case ClassFieldType.double:
        return 'parse_f64($rawVal, context)';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return 'parse_string($rawVal, context)';
      case ClassFieldType.color:
        return 'parse_color($rawVal, context)';
      case ClassFieldType.vector2:
        return 'parse_vec2($rawVal, context)';
      case ClassFieldType.vector2Int:
        return 'parse_ivec2($rawVal, context)';
      case ClassFieldType.vector3:
        return 'parse_vec3($rawVal, context)';
      case ClassFieldType.vector3Int:
        return 'parse_ivec3($rawVal, context)';
      case ClassFieldType.vector4:
        return 'parse_vec4($rawVal, context)';
      case ClassFieldType.vector4Int:
        return 'parse_ivec4($rawVal, context)';
      case ClassFieldType.rectangle:
        return 'parse_rect($rawVal, context)';
      case ClassFieldType.rectangleInt:
        return 'parse_irect($rawVal, context)';
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(field.typeInfo.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          final enumType = '${data.prefix}${classEntity.id}${data.postfix}';
          return 'parse_enum::<$enumType>($rawVal, "$enumType", context)';
        }
        if (_isTypedIdTypeInfo(model, data, field.typeInfo)) {
          // Resolved when all the tables are read.
          return '{ parse_string($rawVal, context); None }';
        }
        return '$rawVal.map(|v| parse_string(Some(v), context))';
      case ClassFieldType.list:
      case ClassFieldType.set:
        if (_isTypedIdTypeInfo(model, data, field.valueTypeInfo)) {
          return '{ parse_vec($rawVal, context, |v, context| parse_string(Some(v), context)); Vec::new() }';
        }
        final elemParser = _getSimpleElementParser(model, data, field.valueTypeInfo!);
        return 'parse_vec($rawVal, context, $elemParser)';
      case ClassFieldType.listInline:
        final inlineClassId = field.valueTypeInfo!.classId!;
        final inlineClassName = '${data.prefix}$inlineClassId${data.postfix}';
        final inlineEntity = model.cache.getEntity(inlineClassId) as ClassMetaEntity?;
        final inlineFields = inlineEntity != null ? model.cache.getAllFields(inlineEntity) : <ClassMetaFieldDescription>[];
        final subMapVar = 'sub_map_$inlineDepth';
        final fieldInitsList = <String>[];
        if (inlineEntity != null && !_isValueWithoutRows(model, inlineEntity)) {
          fieldInitsList.add('id: $subMapVar.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string()');
          fieldInitsList.add('is_global: $subMapVar.contains_key("id")');
        }
        for (final f in inlineFields) {
          fieldInitsList.add('${_rustFieldName(f.id)}: ${_getFieldParseExpr(model, data, f, mapVar: subMapVar, inlineDepth: inlineDepth + 1)}');
        }
        final fieldInits = fieldInitsList.join(', ');
        return 'parse_vec($rawVal, context, |v, context| match v.as_object() { Some($subMapVar) => { require_fields($subMapVar, "Item of ${field.id}", &[${_fieldNames(inlineFields)}], context); $inlineClassName { $fieldInits } } None => { context.log_error(format!("Item of ${field.id} is not an object: {v}")); Default::default() } })';
      case ClassFieldType.dictionary:
        if (_isTypedIdTypeInfo(model, data, field.keyTypeInfo) || _isTypedIdTypeInfo(model, data, field.valueTypeInfo)) {
          return '{ check_object($rawVal, context); std::collections::HashMap::new() }';
        }
        final keyParser = _getSimpleKeyParser(model, data, field.keyTypeInfo!);
        final valParser = _getSimpleElementParser(model, data, field.valueTypeInfo!);
        return 'parse_hash_map($rawVal, context, $keyParser, $valParser)';
    }
  }

  String _getSimpleElementParser(DbModel model, GeneratorRust data, ClassFieldDescriptionDataInfo type) {
    switch (type.type) {
      case ClassFieldType.bool:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_bool(Some(v), context)';
      case ClassFieldType.int:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_i32(Some(v), context)';
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_i64(Some(v), context)';
      case ClassFieldType.float:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_f32(Some(v), context)';
      case ClassFieldType.double:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_f64(Some(v), context)';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_string(Some(v), context)';
      case ClassFieldType.color:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_color(Some(v), context)';
      case ClassFieldType.vector2:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_vec2(Some(v), context)';
      case ClassFieldType.vector2Int:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_ivec2(Some(v), context)';
      case ClassFieldType.vector3:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_vec3(Some(v), context)';
      case ClassFieldType.vector3Int:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_ivec3(Some(v), context)';
      case ClassFieldType.vector4:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_vec4(Some(v), context)';
      case ClassFieldType.vector4Int:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_ivec4(Some(v), context)';
      case ClassFieldType.rectangle:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_rect(Some(v), context)';
      case ClassFieldType.rectangleInt:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_irect(Some(v), context)';
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(type.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          final enumType = '${data.prefix}${classEntity.id}${data.postfix}';
          return '|v: &serde_json::Value, context: &mut ParserContext| parse_enum::<$enumType>(Some(v), "$enumType", context)';
        }
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_string(Some(v), context)';
      default:
        return '|v: &serde_json::Value, context: &mut ParserContext| parse_string(Some(v), context)';
    }
  }

  String _getSimpleKeyParser(DbModel model, GeneratorRust data, ClassFieldDescriptionDataInfo type) {
    switch (type.type) {
      case ClassFieldType.bool:
        return '|k: &str, context: &mut ParserContext| match k { "true" | "1" => true, "false" | "0" => false, _ => { context.log_error(format!("Failed to parse bool key: {k}")); false } }';
      case ClassFieldType.int:
        return '|k: &str, context: &mut ParserContext| k.parse::<i32>().unwrap_or_else(|_| { context.log_error(format!("Failed to parse i32 key: {k}")); 0 })';
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
        return '|k: &str, context: &mut ParserContext| k.parse::<i64>().unwrap_or_else(|_| { context.log_error(format!("Failed to parse i64 key: {k}")); 0 })';
      case ClassFieldType.float:
        return '|k: &str, context: &mut ParserContext| k.parse::<f32>().unwrap_or_else(|_| { context.log_error(format!("Failed to parse f32 key: {k}")); 0.0 })';
      case ClassFieldType.double:
        return '|k: &str, context: &mut ParserContext| k.parse::<f64>().unwrap_or_else(|_| { context.log_error(format!("Failed to parse f64 key: {k}")); 0.0 })';
      case ClassFieldType.color:
        return _keyParserThroughValueParser('parse_color');
      case ClassFieldType.vector2:
        return _keyParserThroughValueParser('parse_vec2');
      case ClassFieldType.vector2Int:
        return _keyParserThroughValueParser('parse_ivec2');
      case ClassFieldType.vector3:
        return _keyParserThroughValueParser('parse_vec3');
      case ClassFieldType.vector3Int:
        return _keyParserThroughValueParser('parse_ivec3');
      case ClassFieldType.vector4:
        return _keyParserThroughValueParser('parse_vec4');
      case ClassFieldType.vector4Int:
        return _keyParserThroughValueParser('parse_ivec4');
      case ClassFieldType.rectangle:
        return _keyParserThroughValueParser('parse_rect');
      case ClassFieldType.rectangleInt:
        return _keyParserThroughValueParser('parse_irect');
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(type.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          final enumType = '${data.prefix}${classEntity.id}${data.postfix}';
          return '|k: &str, context: &mut ParserContext| $enumType::from_str(k).unwrap_or_else(|| { context.log_error(format!("Unknown enum key \'{k}\' for $enumType")); $enumType::default() })';
        }
        return '|k: &str, _: &mut ParserContext| k.to_string()';
      default:
        return '|k: &str, _: &mut ParserContext| k.to_string()';
    }
  }

  String _keyParserThroughValueParser(String parser) => '|k: &str, context: &mut ParserContext| $parser(Some(&serde_json::Value::from(k)), context)';

  String _getIndexFields(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final classEntity in model.cache.allClasses) {
      if (!_hasRowIds(model, classEntity)) continue;
      sb.writeln('${_indent}${classEntity.id.toLowerCase()}_by_id: std::collections::HashMap<String, (usize, usize)>,');
    }
    return sb.toString();
  }

  String _getIndexBuilders(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final classTableIndices = <String, int>{};
    for (final table in model.cache.allDataTables) {
      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null || !_hasRowIds(model, classEntity)) continue;
      final tableIdx = classTableIndices[table.classId] ?? 0;
      classTableIndices[table.classId] = tableIdx + 1;
      final lowerName = classEntity.id.toLowerCase();
      sb.writeln('${_indent}${_indent}for (idx, item) in root.tables.${_rustFieldName(table.id)}.iter().enumerate() {');
      sb.writeln('${_indent}${_indent}${_indent}root.${lowerName}_by_id.insert(item.id.clone(), ($tableIdx, idx));');
      sb.writeln('${_indent}${_indent}}');
    }
    return sb.toString();
  }

  String _getModelItemImpls(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    final seenClassIds = <String>{};
    for (final table in model.cache.allDataTables) {
      if (seenClassIds.contains(table.classId)) continue;
      seenClassIds.add(table.classId);

      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null || !_hasRowIds(model, classEntity)) continue;
      final className = '${data.prefix}${classEntity.id}${data.postfix}';
      final lowerName = classEntity.id.toLowerCase();
      final tables = model.cache.allDataTables.where((t) => t.classId == table.classId).toList();

      String lookupExpr() {
        if (tables.length == 1) {
          return 'root.${lowerName}_by_id.get(id).map(|&(_, idx)| &root.tables.${_rustFieldName(tables[0].id)}[idx])';
        }
        final arms = [
          for (var ti = 0; ti < tables.length; ti++) '$ti => Some(&root.tables.${_rustFieldName(tables[ti].id)}[idx]),',
          '_ => None,',
        ].join(' ');
        return 'root.${lowerName}_by_id.get(id).and_then(|&(table_idx, idx)| match table_idx { $arms })';
      }

      sb.writeln('impl ${data.prefix}ModelItem for $className {');
      sb.writeln('${_indent}fn get_from_root<\'a>(root: &\'a ${data.prefix}Root${data.postfix}, id: &str) -> Option<&\'a Self> {');
      sb.writeln('${_indent}${_indent}${lookupExpr()}');
      sb.writeln('${_indent}}');
      sb.writeln('${_indent}fn get_all_from_root(root: &${data.prefix}Root${data.postfix}) -> &[Self] {');
      sb.writeln('${_indent}${_indent}&root.tables.${_rustFieldName(tables[0].id)}');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();

      sb.writeln('impl<\'a> ${data.prefix}Collection<\'a> for $className {');
      if (tables.length == 1) {
        sb.writeln('${_indent}type Output = &\'a [Self];');
        sb.writeln('${_indent}fn get_all_from_root(root: &\'a ${data.prefix}Root${data.postfix}) -> Self::Output {');
        sb.writeln('${_indent}${_indent}&root.tables.${_rustFieldName(tables[0].id)}');
        sb.writeln('${_indent}}');
      } else {
        sb.writeln('${_indent}type Output = Vec<&\'a Self>;');
        sb.writeln('${_indent}fn get_all_from_root(root: &\'a ${data.prefix}Root${data.postfix}) -> Self::Output {');
        sb.writeln('${_indent}${_indent}let mut result = Vec::new();');
        for (final t in tables) {
          sb.writeln('${_indent}${_indent}result.extend(root.tables.${_rustFieldName(t.id)}.iter());');
        }
        sb.writeln('${_indent}${_indent}result');
        sb.writeln('${_indent}}');
      }
      sb.writeln('}');
      sb.writeln();

      sb.writeln('impl<\'a> ${data.prefix}ItemLookup<\'a> for $className {');
      sb.writeln('${_indent}type Output = &\'a Self;');
      sb.writeln('${_indent}fn get_from_root(root: &\'a ${data.prefix}Root${data.postfix}, id: &str) -> Option<Self::Output> {');
      sb.writeln('${_indent}${_indent}${lookupExpr()}');
      sb.writeln('${_indent}}');
      sb.writeln('}');
      sb.writeln();
    }
    return sb.toString();
  }

  String _getReferenceAccessors(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final classEntity in model.cache.allClasses) {
      if (classEntity.classType == ClassType.undefined || classEntity.classType == ClassType.interface) continue;
      final className = '${data.prefix}${classEntity.id}${data.postfix}';
      final accessors = <String>[];

      for (final field in model.cache.getAllFields(classEntity)) {
        final escapedField = _rustFieldName(field.id);
        if (field.typeInfo.type == ClassFieldType.reference) {
          final targetLookup = _getReferenceTargetLookup(model, data, field.typeInfo.classId!);
          if (targetLookup != null) {
            final isTyped = _isTypedIdTypeInfo(model, data, field.typeInfo);
            final body = isTyped
                ? 'self.$escapedField.and_then(|id| id.get(root))'
                : 'self.$escapedField.as_deref().and_then(|id| root.get::<${targetLookup.lookupType}>(id))';
            accessors.add('''${_indent}pub fn $escapedField<\'a>(&self, root: &\'a ${data.prefix}Root${data.postfix}) -> Option<${targetLookup.returnType}> {
${_indent}${_indent}$body
${_indent}}''');
          }
        } else if ((field.typeInfo.type == ClassFieldType.list || field.typeInfo.type == ClassFieldType.set) &&
            field.valueTypeInfo?.type == ClassFieldType.reference) {
          final targetLookup = _getReferenceTargetLookup(model, data, field.valueTypeInfo!.classId!);
          if (targetLookup != null) {
            final isTyped = _isTypedIdTypeInfo(model, data, field.valueTypeInfo);
            final body = isTyped
                ? 'self.$escapedField.iter().filter_map(|&id| id.get(root)).collect()'
                : 'self.$escapedField.iter().filter_map(|id| root.get::<${targetLookup.lookupType}>(id)).collect()';
            accessors.add('''${_indent}pub fn $escapedField<\'a>(&self, root: &\'a ${data.prefix}Root${data.postfix}) -> Vec<${targetLookup.returnType}> {
${_indent}${_indent}$body
${_indent}}''');
          }
        } else if (field.typeInfo.type == ClassFieldType.dictionary && field.valueTypeInfo?.type == ClassFieldType.reference) {
          final targetLookup = _getReferenceTargetLookup(model, data, field.valueTypeInfo!.classId!);
          if (targetLookup != null) {
            final keyType = _getSimpleRustType(model, data, field.keyTypeInfo!);
            final isTyped = _isTypedIdTypeInfo(model, data, field.valueTypeInfo);
            final body = isTyped
                ? 'self.$escapedField.iter().filter_map(|(k, &id)| id.get(root).map(|v| (k.clone(), v))).collect()'
                : 'self.$escapedField.iter().filter_map(|(k, id)| root.get::<${targetLookup.lookupType}>(id).map(|v| (k.clone(), v))).collect()';
            accessors.add('''${_indent}pub fn $escapedField<\'a>(&self, root: &\'a ${data.prefix}Root${data.postfix}) -> std::collections::HashMap<$keyType, ${targetLookup.returnType}> {
${_indent}${_indent}$body
${_indent}}''');
          }
        }
      }

      if (accessors.isNotEmpty) {
        sb.writeln('impl $className {');
        for (final acc in accessors) {
          sb.writeln(acc);
        }
        sb.writeln('}');
        sb.writeln();
      }
    }
    return sb.toString();
  }

  ({String lookupType, String returnType})? _getReferenceTargetLookup(DbModel model, GeneratorRust data, String targetClassId) {
    final targetClass = model.cache.getEntity(targetClassId);
    if (targetClass is! ClassMetaEntity) return null;
    if (model.cache.allDataTables.any((t) => t.classId == targetClass.id)) {
      final targetTypeName = '${data.prefix}${targetClass.id}${data.postfix}';
      return (lookupType: targetTypeName, returnType: "&'a $targetTypeName");
    }
    if (_getImplementingTableClasses(model, targetClass).isNotEmpty) {
      final targetRefName = "${data.prefix}${targetClass.id}Ref<'a>";
      return (lookupType: targetRefName, returnType: targetRefName);
    }
    return null;
  }

  String _getPathByEnumOverloads(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();
    for (final enumEntity in model.cache.allEnums) {
      if (enumEntity.autoByFile) {
        final typeName = '${data.prefix}${enumEntity.id}${data.postfix}';
        sb.writeln('${_indent}pub fn get_path_by_${enumEntity.id.toLowerCase()}(&self, value: $typeName) -> Option<&str> {');
        sb.writeln('${_indent}${_indent}self.path_by_enum.get("${enumEntity.id}").and_then(|m| m.get(value.as_str())).map(|s| s.as_str())');
        sb.writeln('${_indent}}');
      }
    }
    return sb.toString();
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

    final parentClasses = model.cache.getParentClasses(classEntity);
    for (final parent in parentClasses) {
      collectFrom(parent);
    }

    return result;
  }

  String _getRustGetterReturnType(DbModel model, GeneratorRust data, ClassMetaFieldDescription field) {
    switch (field.typeInfo.type) {
      case ClassFieldType.bool:
        return 'bool';
      case ClassFieldType.int:
        return 'i32';
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
        return 'i64';
      case ClassFieldType.float:
        return 'f32';
      case ClassFieldType.double:
        return 'f64';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return '&str';
      case ClassFieldType.color:
        return 'Color';
      case ClassFieldType.vector2:
        return 'Vec2';
      case ClassFieldType.vector2Int:
        return 'IVec2';
      case ClassFieldType.vector3:
        return 'Vec3';
      case ClassFieldType.vector3Int:
        return 'IVec3';
      case ClassFieldType.vector4:
        return 'Vec4';
      case ClassFieldType.vector4Int:
        return 'IVec4';
      case ClassFieldType.rectangle:
        return 'Rect';
      case ClassFieldType.rectangleInt:
        return 'IRect';
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(field.typeInfo.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          return '${data.prefix}${classEntity.id}${data.postfix}';
        }
        final idType = _getTypedIdType(model, data, field.typeInfo.classId!);
        return idType != null ? 'Option<$idType>' : 'Option<&str>';
      case ClassFieldType.list:
      case ClassFieldType.set:
        final elemType = _getSimpleRustType(model, data, field.valueTypeInfo!);
        return '&[$elemType]';
      case ClassFieldType.listInline:
        final inlineClass = '${data.prefix}${field.valueTypeInfo!.classId!}${data.postfix}';
        return '&[$inlineClass]';
      case ClassFieldType.dictionary:
        final keyType = _getSimpleRustType(model, data, field.keyTypeInfo!);
        final valType = _getSimpleRustType(model, data, field.valueTypeInfo!);
        return '&std::collections::HashMap<$keyType, $valType>';
    }
  }

  String _getRustGetterReturnValue(DbModel model, GeneratorRust data, ClassMetaFieldDescription field) {
    final escapedField = _rustFieldName(field.id);
    switch (field.typeInfo.type) {
      case ClassFieldType.bool:
      case ClassFieldType.int:
      case ClassFieldType.long:
      case ClassFieldType.date:
      case ClassFieldType.duration:
      case ClassFieldType.float:
      case ClassFieldType.double:
      case ClassFieldType.color:
      case ClassFieldType.vector2:
      case ClassFieldType.vector2Int:
      case ClassFieldType.vector3:
      case ClassFieldType.vector3Int:
      case ClassFieldType.vector4:
      case ClassFieldType.vector4Int:
      case ClassFieldType.rectangle:
      case ClassFieldType.rectangleInt:
        return 'self.$escapedField';
      case ClassFieldType.string:
      case ClassFieldType.text:
      case ClassFieldType.undefined:
        return '&self.$escapedField';
      case ClassFieldType.reference:
        final classEntity = model.cache.getEntity(field.typeInfo.classId!);
        if (classEntity is ClassMetaEntityEnum) {
          return 'self.$escapedField';
        }
        return _getTypedIdType(model, data, field.typeInfo.classId!) != null
            ? 'self.$escapedField'
            : 'self.$escapedField.as_deref()';
      case ClassFieldType.list:
      case ClassFieldType.set:
      case ClassFieldType.listInline:
      case ClassFieldType.dictionary:
        return '&self.$escapedField';
    }
  }

  String _getTraits(DbModel model, GeneratorRust data) {
    final sb = StringBuffer();

    // 1. Interface traits
    final interfaceEntities = model.cache.allClasses
        .where((c) => c.classType == ClassType.interface)
        .orderBy((c) => model.cache.getParentInterfaces(c).length)
        .toList();

    for (final iface in interfaceEntities) {
      final traitName = '${data.prefix}${iface.id}${data.postfix}';
      final validParents = iface.interfaces.whereType<String>().where((i) => i.isNotEmpty).toList();
      final superTraitsStr = validParents.isNotEmpty
          ? ': ${validParents.map((i) => '${data.prefix}$i${data.postfix}').join(' + ')}'
          : '';

      _writeDocComment(sb, iface.description);
      sb.writeln('pub trait $traitName$superTraitsStr {');

      final parentFieldIds = validParents
          .expand((i) => model.cache.getAllFieldsByClassId(i) ?? <ClassMetaFieldDescription>[])
          .map((f) => f.id)
          .toSet();

      for (final field in iface.fields) {
        if (!parentFieldIds.contains(field.id)) {
          final retType = _getRustGetterReturnType(model, data, field);
          sb.writeln('${_indent}fn ${_rustFieldName(field.id)}(&self) -> $retType;');
        }
      }
      sb.writeln('}');
      sb.writeln();
    }

    // 2. Class inheritance traits
    final classEntities = model.cache.allClasses
        .where((c) => c.classType != ClassType.interface && c.classType != ClassType.undefined)
        .orderBy((c) => model.cache.getParentClasses(c).length)
        .toList();

    for (final classEntity in classEntities) {
      final traitName = '${data.prefix}${classEntity.id}Trait${data.postfix}';
      final superTraits = <String>[];
      if (classEntity.parent != null && classEntity.parent!.isNotEmpty) {
        superTraits.add('${data.prefix}${classEntity.parent}${data.postfix}Trait');
      }
      for (final iface in classEntity.interfaces.whereType<String>().where((i) => i.isNotEmpty)) {
        superTraits.add('${data.prefix}$iface${data.postfix}');
      }
      final superTraitsStr = superTraits.isNotEmpty ? ': ${superTraits.join(' + ')}' : '';

      _writeDocComment(sb, classEntity.description);
      sb.writeln('pub trait $traitName$superTraitsStr {');

      final inheritedFieldIds = <String>{};
      if (classEntity.parent != null && classEntity.parent!.isNotEmpty) {
        inheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(classEntity.parent!)?.map((f) => f.id) ?? []);
      }
      for (final iface in classEntity.interfaces.whereType<String>().where((i) => i.isNotEmpty)) {
        inheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(iface)?.map((f) => f.id) ?? []);
      }

      if (_hasRowIds(model, classEntity) && (classEntity.parent == null || classEntity.parent!.isEmpty)) {
        sb.writeln('${_indent}fn id(&self) -> &str;');
        sb.writeln('${_indent}fn is_global(&self) -> bool;');
      }

      for (final field in classEntity.fields) {
        if (!inheritedFieldIds.contains(field.id)) {
          final retType = _getRustGetterReturnType(model, data, field);
          sb.writeln('${_indent}fn ${_rustFieldName(field.id)}(&self) -> $retType;');
        }
      }
      sb.writeln('}');
      sb.writeln();
    }

    // 3. Trait implementations on structs
    for (final classEntity in classEntities) {
      final structName = '${data.prefix}${classEntity.id}${data.postfix}';

      // 3a. Implement own trait
      final ownTraitName = '${data.prefix}${classEntity.id}Trait${data.postfix}';
      sb.writeln('impl $ownTraitName for $structName {');

      final ownInheritedFieldIds = <String>{};
      if (classEntity.parent != null && classEntity.parent!.isNotEmpty) {
        ownInheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(classEntity.parent!)?.map((f) => f.id) ?? []);
      }
      for (final iface in classEntity.interfaces.whereType<String>().where((i) => i.isNotEmpty)) {
        ownInheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(iface)?.map((f) => f.id) ?? []);
      }

      if (_hasRowIds(model, classEntity) && (classEntity.parent == null || classEntity.parent!.isEmpty)) {
        sb.writeln('${_indent}fn id(&self) -> &str { &self.id }');
        sb.writeln('${_indent}fn is_global(&self) -> bool { self.is_global }');
      }

      for (final field in classEntity.fields) {
        if (!ownInheritedFieldIds.contains(field.id)) {
          final retType = _getRustGetterReturnType(model, data, field);
          final retVal = _getRustGetterReturnValue(model, data, field);
          sb.writeln('${_indent}fn ${_rustFieldName(field.id)}(&self) -> $retType { $retVal }');
        }
      }
      sb.writeln('}');
      sb.writeln();

      // 3b. Implement all ancestor class traits
      final parentClasses = model.cache.getParentClasses(classEntity);
      for (final parent in parentClasses) {
        final parentTraitName = '${data.prefix}${parent.id}Trait${data.postfix}';
        sb.writeln('impl $parentTraitName for $structName {');

        final parentInheritedFieldIds = <String>{};
        if (parent.parent != null && parent.parent!.isNotEmpty) {
          parentInheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(parent.parent!)?.map((f) => f.id) ?? []);
        }
        for (final iface in parent.interfaces.whereType<String>().where((i) => i.isNotEmpty)) {
          parentInheritedFieldIds.addAll(model.cache.getAllFieldsByClassId(iface)?.map((f) => f.id) ?? []);
        }

        if (_hasRowIds(model, parent) && (parent.parent == null || parent.parent!.isEmpty)) {
          sb.writeln('${_indent}fn id(&self) -> &str { &self.id }');
          sb.writeln('${_indent}fn is_global(&self) -> bool { self.is_global }');
        }

        for (final field in parent.fields) {
          if (!parentInheritedFieldIds.contains(field.id)) {
            final retType = _getRustGetterReturnType(model, data, field);
            final retVal = _getRustGetterReturnValue(model, data, field);
            sb.writeln('${_indent}fn ${_rustFieldName(field.id)}(&self) -> $retType { $retVal }');
          }
        }
        sb.writeln('}');
        sb.writeln();
      }

      // 3c. Implement all interfaces (direct and inherited)
      final allInterfaces = _getAllInterfaces(model, classEntity).toList()
        ..sort((a, b) => model.cache.getParentInterfaces(a).length.compareTo(model.cache.getParentInterfaces(b).length));

      for (final iface in allInterfaces) {
        final ifaceTraitName = '${data.prefix}${iface.id}${data.postfix}';
        sb.writeln('impl $ifaceTraitName for $structName {');

        final ifaceValidParents = iface.interfaces.whereType<String>().where((i) => i.isNotEmpty).toList();
        final ifaceParentFieldIds = ifaceValidParents
            .expand((i) => model.cache.getAllFieldsByClassId(i) ?? <ClassMetaFieldDescription>[])
            .map((f) => f.id)
            .toSet();

        for (final field in iface.fields) {
          if (!ifaceParentFieldIds.contains(field.id)) {
            final retType = _getRustGetterReturnType(model, data, field);
            final retVal = _getRustGetterReturnValue(model, data, field);
            sb.writeln('${_indent}fn ${_rustFieldName(field.id)}(&self) -> $retType { $retVal }');
          }
        }
        sb.writeln('}');
        sb.writeln();
      }
    }

    return sb.toString();
  }

  final String _rootTemplate = '''// This file was autogenerated via gceditor https://github.com/kennelken/gceditor_fl
// {${_paramDate}}
// by {${_paramUser}}

#![allow(unused_imports, dead_code, unused_variables, clippy::all)]

{${_paramGeometryImports}}{${_paramSerializerImports}}use std::collections::HashMap;

// #region Color and Geometry Helpers
{${_paramColorDerive}}
pub struct Color {
    pub r: f32,
    pub g: f32,
    pub b: f32,
    pub a: f32,
}

impl Color {
    pub fn from_argb(argb: i64) -> Self {
        Self {
            a: ((argb >> 24) & 0xFF) as f32 / 255.0,
            r: ((argb >> 16) & 0xFF) as f32 / 255.0,
            g: ((argb >> 8) & 0xFF) as f32 / 255.0,
            b: (argb & 0xFF) as f32 / 255.0,
        }
    }
}

{${_paramGeometryFallbackStructs}}trait PipeExt: Sized {
    fn pipe<F, R>(self, f: F) -> R where F: FnOnce(Self) -> R { f(self) }
}
impl<T> PipeExt for T {}
// #endregion

{${_paramParserContextSection}}
// #region Enums
{${_paramEnums}}
// #endregion

// #region Typed IDs
{${_paramTypedIds}}
// #endregion

// #region Structs
{${_paramStructs}}
// #endregion

// #region Reference Accessors
{${_paramReferenceAccessors}}
// #endregion

// #region Item Kind
{${_paramItemKindEnum}}
// #endregion

// #region Containers
{${_paramTablesStruct}}
{${_paramListsStruct}}
// #endregion

// #region Traits
{${_paramTraits}}
// #endregion

// #region Model Collection and Lookup Traits
pub trait {${_paramPrefix}}Collection<'a> {
    type Output;
    fn get_all_from_root(root: &'a {${_paramPrefix}}Root{${_paramPostfix}}) -> Self::Output;
}

pub trait {${_paramPrefix}}ItemLookup<'a> {
    type Output;
    fn get_from_root(root: &'a {${_paramPrefix}}Root{${_paramPostfix}}, id: &str) -> Option<Self::Output>;
}

pub trait {${_paramPrefix}}TypedIdLookup<'a>: Sized {
    type Output;
    fn get_from_root_by_id(root: &'a {${_paramPrefix}}Root{${_paramPostfix}}, id: Self) -> Option<Self::Output>;
}

pub trait {${_paramPrefix}}ModelItem: Sized {
    fn get_from_root<'a>(root: &'a {${_paramPrefix}}Root{${_paramPostfix}}, id: &str) -> Option<&'a Self>;
    fn get_all_from_root(root: &{${_paramPrefix}}Root{${_paramPostfix}}) -> &[Self];
}

{${_paramModelItemImpls}}{${_paramTypedIdLookupImpls}}
// #endregion

// #region Root
#[derive(Clone, Debug, Default)]
pub struct {${_paramPrefix}}Root{${_paramPostfix}} {
    pub created_by: String,
    pub creation_time: String,
    pub tables: TablesList,
    pub lists: ItemsLists,
    pub path_by_enum: HashMap<String, HashMap<String, String>>,
{${_paramIndexFields}}
}

impl {${_paramPrefix}}Root{${_paramPostfix}} {
    pub fn get<'a, T: {${_paramPrefix}}ItemLookup<'a>>(&'a self, id: &str) -> Option<T::Output> {
        T::get_from_root(self, id)
    }

    pub fn get_id<'a, T: {${_paramPrefix}}TypedIdLookup<'a>>(&'a self, id: T) -> Option<T::Output> {
        T::get_from_root_by_id(self, id)
    }

    pub fn get_or_default<'a, T: {${_paramPrefix}}ItemLookup<'a>>(&'a self, id: &str, default: T::Output) -> T::Output {
        self.get::<T>(id).unwrap_or(default)
    }

    pub fn get_all<'a, T: {${_paramPrefix}}Collection<'a>>(&'a self) -> T::Output {
        T::get_all_from_root(self)
    }

{${_paramGetPathByEnumOverloads}}
{${_paramRootInitMethods}}
}
{${_paramRegisterModelTypes}}// #endregion

{${_paramParsingHelpersSection}}''';

  static const String _parserContextSection = '''// #region Parser Context and Errors
#[derive(Clone, Debug)]
pub struct ErrorData {
    pub message: String,
}

pub struct ParserContext {
    pub on_error: Box<dyn FnMut(ErrorData)>,
    location: String,
    field: &'static str,
}

impl Default for ParserContext {
    fn default() -> Self {
        Self {
            on_error: Box::new(|err| {
                eprintln!("[ERROR] {}", err.message);
            }),
            location: String::new(),
            field: "",
        }
    }
}

impl ParserContext {
    pub fn new<F: FnMut(ErrorData) + 'static>(on_error: F) -> Self {
        Self {
            on_error: Box::new(on_error),
            location: String::new(),
            field: "",
        }
    }

    pub fn log_error(&mut self, message: impl Into<String>) {
        let mut message = message.into();
        if !self.location.is_empty() {
            let dot = if self.field.is_empty() { "" } else { "." };
            message = format!("{}{dot}{}: {message}", self.location, self.field);
        }
        (self.on_error)(ErrorData { message });
    }
}
// #endregion

''';

  static const String _rootParseMethodsTemplate = '''    pub fn parse(json_text: &str) -> Result<Self, String> {
        let mut context = ParserContext::default();
        Self::parse_with_context(json_text, &mut context).ok_or_else(|| "Failed to parse ModelRoot".to_string())
    }

    /// Like `parse`, with your own handler of the problems instead of printing them.
    pub fn parse_with_error_handler<F: FnMut(ErrorData) + 'static>(json_text: &str, on_error: F) -> Result<Self, String> {
        let mut context = ParserContext::new(on_error);
        Self::parse_with_context(json_text, &mut context).ok_or_else(|| "Failed to parse ModelRoot".to_string())
    }

    /// Problems of the data are passed to the context and loading goes on. `None` means that nothing could be read.
    pub fn parse_with_context(json_text: &str, context: &mut ParserContext) -> Option<Self> {
        if json_text.is_empty() {
            context.log_error("json_text is empty");
            return None;
        }

        let json_root: serde_json::Value = match serde_json::from_str(json_text) {
            Ok(v) => v,
            Err(e) => {
                context.log_error(format!("Failed to parse JSON: {e}"));
                return None;
            }
        };

        let mut root = Self {
            created_by: json_root.get("generationUser").and_then(|v| v.as_str()).unwrap_or("").to_string(),
            creation_time: json_root.get("generationDate").and_then(|v| v.as_str()).unwrap_or("").to_string(),
            ..Default::default()
        };

        if let Some(path_by_enum_val) = json_root.get("pathByEnum").and_then(|v| v.as_object()) {
            for (k, v) in path_by_enum_val {
                if let Some(inner_map) = v.as_object() {
                    let mut map = HashMap::new();
                    for (ik, iv) in inner_map {
                        if let Some(s) = iv.as_str() {
                            map.insert(ik.clone(), s.to_string());
                        }
                    }
                    root.path_by_enum.insert(k.clone(), map);
                }
            }
        }

        let tables_val = match json_root.get("tables").and_then(|v| v.as_object()) {
            Some(t) => t,
            None => {
                context.log_error("tables object in JSON is missing");
                return None;
            }
        };

        let mut tables = TablesList::default();
{${_paramTableParsers}}        context.location.clear();
        root.tables = tables;

{${_paramIndexBuilders}}
{${_paramPendingIdResolvers}}
{${_paramListBuilders}}
        Some(root)
    }''';

  static const String _parsingHelpersSection = '''// #region Parsing Helper Functions
type JsonMap = serde_json::Map<String, serde_json::Value>;

fn require_fields(map: &JsonMap, what: &str, names: &[&str], context: &mut ParserContext) {
    for name in names {
        if map.get(*name).is_none_or(|v| v.is_null()) {
            context.log_error(format!("{what} is missing the field '{name}'"));
        }
    }
}

/// The value of a field. Remembers its name for the messages about it.
fn field<'a>(map: &'a JsonMap, name: &'static str, context: &mut ParserContext) -> Option<&'a serde_json::Value> {
    context.field = name;
    map.get(name)
}

fn check_object(val: Option<&serde_json::Value>, context: &mut ParserContext) {
    if let Some(v) = val.filter(|v| !v.is_null() && !v.is_object()) {
        context.log_error(format!("Expected an object, found {v}"));
    }
}

fn parse_bool(val: Option<&serde_json::Value>, context: &mut ParserContext) -> bool {
    match val {
        None | Some(serde_json::Value::Null) => false,
        Some(v) => v
            .as_bool()
            .or_else(|| v.as_i64().filter(|i| matches!(i, 0 | 1)).map(|i| i == 1))
            .unwrap_or_else(|| {
                context.log_error(format!("Failed to parse bool: {v}"));
                false
            }),
    }
}

fn parse_i32(val: Option<&serde_json::Value>, context: &mut ParserContext) -> i32 {
    match val {
        None | Some(serde_json::Value::Null) => 0,
        Some(v) => {
            if let Some(i) = v.as_i64().and_then(|i| i32::try_from(i).ok()) {
                i
            } else if let Some(s) = v.as_str() {
                s.parse::<i32>().unwrap_or_else(|_| {
                    context.log_error(format!("Failed to parse i32: {s}"));
                    0
                })
            } else {
                context.log_error(format!("Failed to parse i32: {v}"));
                0
            }
        }
    }
}

fn parse_i64(val: Option<&serde_json::Value>, context: &mut ParserContext) -> i64 {
    match val {
        None | Some(serde_json::Value::Null) => 0,
        Some(v) => {
            if let Some(i) = v.as_i64() {
                i
            } else if let Some(s) = v.as_str() {
                s.parse::<i64>().unwrap_or_else(|_| {
                    context.log_error(format!("Failed to parse i64: {s}"));
                    0
                })
            } else {
                context.log_error(format!("Failed to parse i64: {v}"));
                0
            }
        }
    }
}

fn parse_f32(val: Option<&serde_json::Value>, context: &mut ParserContext) -> f32 {
    match val {
        None | Some(serde_json::Value::Null) => 0.0,
        Some(v) => {
            if let Some(f) = v.as_f64() {
                f as f32
            } else if let Some(s) = v.as_str() {
                s.parse::<f32>().unwrap_or_else(|_| {
                    context.log_error(format!("Failed to parse f32: {s}"));
                    0.0
                })
            } else {
                context.log_error(format!("Failed to parse f32: {v}"));
                0.0
            }
        }
    }
}

fn parse_f64(val: Option<&serde_json::Value>, context: &mut ParserContext) -> f64 {
    match val {
        None | Some(serde_json::Value::Null) => 0.0,
        Some(v) => {
            if let Some(f) = v.as_f64() {
                f
            } else if let Some(s) = v.as_str() {
                s.parse::<f64>().unwrap_or_else(|_| {
                    context.log_error(format!("Failed to parse f64: {s}"));
                    0.0
                })
            } else {
                context.log_error(format!("Failed to parse f64: {v}"));
                0.0
            }
        }
    }
}

fn parse_string(val: Option<&serde_json::Value>, context: &mut ParserContext) -> String {
    match val {
        None | Some(serde_json::Value::Null) => String::new(),
        Some(serde_json::Value::String(s)) => s.clone(),
        Some(v) => {
            context.log_error(format!("Expected a string, found {v}"));
            String::new()
        }
    }
}

fn parse_enum<T: std::str::FromStr + Default>(val: Option<&serde_json::Value>, type_name: &str, context: &mut ParserContext) -> T {
    if val.is_none_or(|v| v.is_null()) {
        return T::default();
    }
    let s = parse_string(val, context);
    s.parse::<T>().unwrap_or_else(|_| {
        context.log_error(format!("Unknown enum value '{s}' for {type_name}"));
        T::default()
    })
}

fn parse_color(val: Option<&serde_json::Value>, context: &mut ParserContext) -> Color {
    Color::from_argb(parse_i64(val, context))
}

fn parse_f32_parts<const N: usize>(val: Option<&serde_json::Value>, type_name: &str, context: &mut ParserContext) -> Option<[f32; N]> {
    let Some(v) = val else { return None; };
    if v.is_null() { return None; }
    if let Some(arr) = v.as_array() {
        if arr.len() != N {
            context.log_error(format!("Failed to parse {type_name}: expected {N} elements"));
            return None;
        }
        let mut out = [0.0f32; N];
        for i in 0..N {
            out[i] = parse_f32(Some(&arr[i]), context);
        }
        return Some(out);
    }
    let s = parse_string(val, context);
    let parts: Vec<&str> = s.split(';').collect();
    if parts.len() != N {
        context.log_error(format!("Failed to parse {type_name}: {s}"));
        return None;
    }
    let mut out = [0.0f32; N];
    for i in 0..N {
        out[i] = parts[i].parse::<f32>().unwrap_or_else(|_| {
            context.log_error(format!("Failed to parse component '{}' in '{}'", parts[i], s));
            0.0
        });
    }
    Some(out)
}

fn parse_i32_parts<const N: usize>(val: Option<&serde_json::Value>, type_name: &str, context: &mut ParserContext) -> Option<[i32; N]> {
    let Some(v) = val else { return None; };
    if v.is_null() { return None; }
    if let Some(arr) = v.as_array() {
        if arr.len() != N {
            context.log_error(format!("Failed to parse {type_name}: expected {N} elements"));
            return None;
        }
        let mut out = [0i32; N];
        for i in 0..N {
            out[i] = parse_i32(Some(&arr[i]), context);
        }
        return Some(out);
    }
    let s = parse_string(val, context);
    let parts: Vec<&str> = s.split(';').collect();
    if parts.len() != N {
        context.log_error(format!("Failed to parse {type_name}: {s}"));
        return None;
    }
    let mut out = [0i32; N];
    for i in 0..N {
        out[i] = parts[i].parse::<i32>().unwrap_or_else(|_| {
            context.log_error(format!("Failed to parse component '{}' in '{}'", parts[i], s));
            0
        });
    }
    Some(out)
}

fn parse_vec2(val: Option<&serde_json::Value>, context: &mut ParserContext) -> Vec2 {
    parse_f32_parts::<2>(val, "Vec2", context).map(|[x, y]| Vec2::new(x, y)).unwrap_or(Vec2::ZERO)
}

fn parse_ivec2(val: Option<&serde_json::Value>, context: &mut ParserContext) -> IVec2 {
    parse_i32_parts::<2>(val, "IVec2", context).map(|[x, y]| IVec2::new(x, y)).unwrap_or(IVec2::ZERO)
}

fn parse_vec3(val: Option<&serde_json::Value>, context: &mut ParserContext) -> Vec3 {
    parse_f32_parts::<3>(val, "Vec3", context).map(|[x, y, z]| Vec3::new(x, y, z)).unwrap_or(Vec3::ZERO)
}

fn parse_ivec3(val: Option<&serde_json::Value>, context: &mut ParserContext) -> IVec3 {
    parse_i32_parts::<3>(val, "IVec3", context).map(|[x, y, z]| IVec3::new(x, y, z)).unwrap_or(IVec3::ZERO)
}

fn parse_vec4(val: Option<&serde_json::Value>, context: &mut ParserContext) -> Vec4 {
    parse_f32_parts::<4>(val, "Vec4", context).map(|[x, y, z, w]| Vec4::new(x, y, z, w)).unwrap_or(Vec4::ZERO)
}

fn parse_ivec4(val: Option<&serde_json::Value>, context: &mut ParserContext) -> IVec4 {
    parse_i32_parts::<4>(val, "IVec4", context).map(|[x, y, z, w]| IVec4::new(x, y, z, w)).unwrap_or(IVec4::ZERO)
}

fn parse_rect(val: Option<&serde_json::Value>, context: &mut ParserContext) -> Rect {
    parse_f32_parts::<4>(val, "Rect", context).map(|[x, y, w, h]| Rect::new(x, y, x + w, y + h)).unwrap_or_else(|| Rect::from_corners(Vec2::ZERO, Vec2::ZERO))
}

fn parse_irect(val: Option<&serde_json::Value>, context: &mut ParserContext) -> IRect {
    parse_i32_parts::<4>(val, "IRect", context).map(|[x, y, w, h]| IRect::new(x, y, x + w, y + h)).unwrap_or_else(|| IRect::from_corners(IVec2::ZERO, IVec2::ZERO))
}

fn parse_vec<T, F: Fn(&serde_json::Value, &mut ParserContext) -> T>(
    val: Option<&serde_json::Value>,
    context: &mut ParserContext,
    parse_elem: F,
) -> Vec<T> {
    match val {
        None | Some(serde_json::Value::Null) => Vec::new(),
        Some(serde_json::Value::Array(arr)) => arr.iter().map(|v| parse_elem(v, context)).collect(),
        Some(v) => {
            context.log_error(format!("Expected a list, found {v}"));
            Vec::new()
        }
    }
}

fn parse_hash_map<K: std::cmp::Eq + std::hash::Hash, V, Fk: Fn(&str, &mut ParserContext) -> K, Fv: Fn(&serde_json::Value, &mut ParserContext) -> V>(
    val: Option<&serde_json::Value>,
    context: &mut ParserContext,
    parse_key: Fk,
    parse_val: Fv,
) -> HashMap<K, V> {
    check_object(val, context);
    match val.and_then(|v| v.as_object()) {
        Some(obj) => obj.iter().map(|(k, v)| (parse_key(k, context), parse_val(v, context))).collect(),
        None => HashMap::new(),
    }
}
// #endregion
''';

  String _escapeRustString(String s) {
    return s
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '\\r')
        .replaceAll('\t', '\\t')
        .replaceAll('\x00', '\\0');
  }

  String _formatRustFloat(dynamic value) {
    final d = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0.0;
    if (d.isNaN || d.isInfinite) return '0.0';
    var s = d.toString();
    if (!s.contains('.') && !s.contains('e') && !s.contains('E')) {
      s = '$s.0';
    }
    return s;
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

  String? _resolveEmbeddedTypedId(
    DbModel model,
    GeneratorRust data,
    String targetClassId,
    String? refId,
    Map<String, Map<String, ({int tableIdx, int rowIdx})>> rowIndexByClassAndId, {
    bool wrapSome = true,
  }) {
    if (refId == null || refId.isEmpty) return wrapSome ? 'None' : null;
    final tables = model.cache.allDataTables.where((t) => t.classId == targetClassId).toList();
    final idType = _typedIdStructName(model, data, targetClassId);
    if (tables.isNotEmpty) {
      final loc = rowIndexByClassAndId[targetClassId]?[refId];
      if (loc == null) return wrapSome ? 'None' : null;
      final expr = tables.length == 1 ? '$idType::new(${loc.rowIdx})' : '$idType::new(${loc.tableIdx}, ${loc.rowIdx})';
      return wrapSome ? 'Some($expr)' : expr;
    }
    final targetEntity = model.cache.getEntity(targetClassId) as ClassMetaEntity?;
    if (targetEntity == null) return wrapSome ? 'None' : null;
    for (final tc in _getImplementingTableClasses(model, targetEntity)) {
      final loc = rowIndexByClassAndId[tc.id]?[refId];
      if (loc != null) {
        final tcIdType = _typedIdStructName(model, data, tc.id);
        final tcTablesCount = model.cache.allDataTables.where((t) => t.classId == tc.id).length;
        final ctor = tcTablesCount == 1 ? '$tcIdType::new(${loc.rowIdx})' : '$tcIdType::new(${loc.tableIdx}, ${loc.rowIdx})';
        final expr = '$idType::${tc.id}($ctor)';
        return wrapSome ? 'Some($expr)' : expr;
      }
    }
    return wrapSome ? 'None' : null;
  }

  String _formatEmbeddedRustSimpleValue(
    DbModel model,
    GeneratorRust data,
    ClassFieldDescriptionDataInfo typeInfo,
    dynamic rawValue,
    Map<String, Map<String, ({int tableIdx, int rowIdx})>> rowIndexByClassAndId, {
    bool optionalRef = true,
  }) {
    switch (typeInfo.type) {
      case ClassFieldType.bool:
        return _parseBoolVal(rawValue) ? 'true' : 'false';
      case ClassFieldType.int:
        return '${_parseIntVal(rawValue)}';
      case ClassFieldType.long:
        return '${_parseIntVal(rawValue)}';
      case ClassFieldType.date:
        final ms = DbModelUtils.convertToSimpleFormat(ClassFieldType.date, rawValue);
        return '${_parseIntVal(ms)}';
      case ClassFieldType.duration:
        final ms = DbModelUtils.convertToSimpleFormat(ClassFieldType.duration, rawValue);
        return '${_parseIntVal(ms)}';
      case ClassFieldType.float:
      case ClassFieldType.double:
        return _formatRustFloat(rawValue);
      case ClassFieldType.string:
      case ClassFieldType.text:
        return '"${_escapeRustString(rawValue?.toString() ?? '')}".to_string()';
      case ClassFieldType.color:
        return 'Color::from_argb(${_parseIntVal(rawValue)})';
      case ClassFieldType.vector2:
        final v = rawValue is String ? DbModelUtils.parseVector2(rawValue) : (rawValue is Vector2 ? rawValue : null);
        return v == null ? 'Vec2::ZERO' : 'Vec2::new(${_formatRustFloat(v.x)}, ${_formatRustFloat(v.y)})';
      case ClassFieldType.vector2Int:
        final v = rawValue is String ? DbModelUtils.parseVector2Int(rawValue) : (rawValue is Vector2Int ? rawValue : null);
        return v == null ? 'IVec2::ZERO' : 'IVec2::new(${v.x}, ${v.y})';
      case ClassFieldType.vector3:
        final v = rawValue is String ? DbModelUtils.parseVector3(rawValue) : (rawValue is Vector3 ? rawValue : null);
        return v == null ? 'Vec3::ZERO' : 'Vec3::new(${_formatRustFloat(v.x)}, ${_formatRustFloat(v.y)}, ${_formatRustFloat(v.z)})';
      case ClassFieldType.vector3Int:
        final v = rawValue is String ? DbModelUtils.parseVector3Int(rawValue) : (rawValue is Vector3Int ? rawValue : null);
        return v == null ? 'IVec3::ZERO' : 'IVec3::new(${v.x}, ${v.y}, ${v.z})';
      case ClassFieldType.vector4:
        final v = rawValue is String ? DbModelUtils.parseVector4(rawValue) : (rawValue is Vector4 ? rawValue : null);
        return v == null ? 'Vec4::ZERO' : 'Vec4::new(${_formatRustFloat(v.x)}, ${_formatRustFloat(v.y)}, ${_formatRustFloat(v.z)}, ${_formatRustFloat(v.w)})';
      case ClassFieldType.vector4Int:
        final v = rawValue is String ? DbModelUtils.parseVector4Int(rawValue) : (rawValue is Vector4Int ? rawValue : null);
        return v == null ? 'IVec4::ZERO' : 'IVec4::new(${v.x}, ${v.y}, ${v.z}, ${v.w})';
      case ClassFieldType.rectangle:
        final r = rawValue is String ? DbModelUtils.parseRectangle(rawValue) : (rawValue is Rectangle ? rawValue : null);
        return r == null
            ? 'Rect::from_corners(Vec2::ZERO, Vec2::ZERO)'
            : 'Rect::new(${_formatRustFloat(r.x)}, ${_formatRustFloat(r.y)}, ${_formatRustFloat(r.x + r.width)}, ${_formatRustFloat(r.y + r.height)})';
      case ClassFieldType.rectangleInt:
        final r = rawValue is String ? DbModelUtils.parseRectangleInt(rawValue) : (rawValue is RectangleInt ? rawValue : null);
        return r == null
            ? 'IRect::from_corners(IVec2::ZERO, IVec2::ZERO)'
            : 'IRect::new(${r.x}, ${r.y}, ${r.x + r.width}, ${r.y + r.height})';
      case ClassFieldType.reference:
        final entity = model.cache.getEntity(typeInfo.classId!);
        if (entity is ClassMetaEntityEnum) {
          final enumTypeName = '${data.prefix}${typeInfo.classId}${data.postfix}';
          final rawStr = rawValue?.toString() ?? '';
          if (entity.values.any((e) => e.id == rawStr)) {
            return '$enumTypeName::${_escapeIdentifier(rawStr)}';
          }
          return '$enumTypeName::default()';
        }
        final refStr = rawValue?.toString();
        if (_isTypedIdTypeInfo(model, data, typeInfo)) {
          return _resolveEmbeddedTypedId(model, data, typeInfo.classId!, refStr, rowIndexByClassAndId, wrapSome: optionalRef) ?? 'None';
        }
        if (optionalRef) {
          if (refStr == null || refStr.isEmpty) return 'None';
          return 'Some("${_escapeRustString(refStr)}".to_string())';
        }
        return '"${_escapeRustString(refStr ?? '')}".to_string()';
      default:
        return 'Default::default()';
    }
  }

  String _formatEmbeddedRustFieldExpr(
    DbModel model,
    GeneratorRust data,
    ClassMetaFieldDescription field,
    DataTableCellValue? cellValue,
    Map<String, Map<String, ({int tableIdx, int rowIdx})>> rowIndexByClassAndId,
  ) {
    if (field.typeInfo.type == ClassFieldType.listInline) {
      final listRows = cellValue?.listInlineCellValues() ?? const [];
      if (listRows.isEmpty) return 'Vec::new()';
      final columns = DbModelUtils.getListInlineColumns(model, field.valueTypeInfo!) ?? const [];
      final inlineName = '${data.prefix}${field.valueTypeInfo!.classId}${data.postfix}';
      final items = <String>[];
      for (final inlineRow in listRows) {
        final fieldsInit = <String>[];
        final inlineEntity = model.cache.getEntity(field.valueTypeInfo!.classId!) as ClassMetaEntity?;
        if (inlineEntity != null && _hasRowIds(model, inlineEntity)) {
          fieldsInit.addAll(['id: String::new()', 'is_global: false']);
        }
        for (var k = 0; k < columns.length; k++) {
          final col = columns[k];
          final rawVal = (inlineRow.values != null && k < inlineRow.values!.length) ? inlineRow.values![k] : null;
          final expr = _formatEmbeddedRustSimpleValue(model, data, col.typeInfo, rawVal, rowIndexByClassAndId);
          fieldsInit.add('${_rustFieldName(col.id)}: $expr');
        }
        items.add('$inlineName { ${fieldsInit.join(', ')} }');
      }
      return 'vec![${items.join(', ')}]';
    }

    if (field.typeInfo.type == ClassFieldType.dictionary) {
      final dictRows = cellValue?.dictionaryCellValues();
      if (dictRows == null || dictRows.isEmpty) return 'HashMap::new()';
      final keyIsTyped = _isTypedIdTypeInfo(model, data, field.keyTypeInfo);
      final valIsTyped = _isTypedIdTypeInfo(model, data, field.valueTypeInfo);
      final inserts = <String>[];
      for (final item in dictRows) {
        if (item.key == null) continue;
        String kExpr;
        if (keyIsTyped) {
          final resolved = _resolveEmbeddedTypedId(model, data, field.keyTypeInfo!.classId!, item.key?.toString(), rowIndexByClassAndId, wrapSome: false);
          if (resolved == null) continue;
          kExpr = resolved;
        } else {
          kExpr = _formatEmbeddedRustSimpleValue(model, data, field.keyTypeInfo!, item.key, rowIndexByClassAndId, optionalRef: false);
        }

        String vExpr;
        if (valIsTyped) {
          final resolved = _resolveEmbeddedTypedId(model, data, field.valueTypeInfo!.classId!, item.value?.toString(), rowIndexByClassAndId, wrapSome: false);
          if (resolved == null) continue;
          vExpr = resolved;
        } else {
          vExpr = _formatEmbeddedRustSimpleValue(model, data, field.valueTypeInfo!, item.value, rowIndexByClassAndId, optionalRef: false);
        }
        inserts.add('m.insert($kExpr, $vExpr);');
      }
      if (inserts.isEmpty) return 'HashMap::new()';
      return '{ let mut m = HashMap::new(); ${inserts.join(' ')} m }';
    }

    if (field.typeInfo.type == ClassFieldType.list || field.typeInfo.type == ClassFieldType.set) {
      final listValues = cellValue?.listCellValues;
      if (listValues == null || listValues.isEmpty) return 'Vec::new()';
      final valIsTyped = _isTypedIdTypeInfo(model, data, field.valueTypeInfo);
      final items = <String>[];
      for (final v in listValues) {
        if (valIsTyped) {
          final resolved = _resolveEmbeddedTypedId(model, data, field.valueTypeInfo!.classId!, v?.toString(), rowIndexByClassAndId, wrapSome: false);
          if (resolved != null) items.add(resolved);
        } else {
          items.add(_formatEmbeddedRustSimpleValue(model, data, field.valueTypeInfo!, v, rowIndexByClassAndId, optionalRef: false));
        }
      }
      return items.isEmpty ? 'Vec::new()' : 'vec![${items.join(', ')}]';
    }

    return _formatEmbeddedRustSimpleValue(model, data, field.typeInfo, cellValue?.simpleValue, rowIndexByClassAndId);
  }

  String _getEmbeddedRootCreateMethod(
    DbModel model,
    GeneratorRust data,
    GeneratorAdditionalInformation additionalInfo,
    String indexBuilders,
    String listBuilders,
  ) {
    final rowIndexByClassAndId = <String, Map<String, ({int tableIdx, int rowIdx})>>{};
    final classTableIndices = <String, int>{};
    for (final table in model.cache.allDataTables) {
      final tableIdx = classTableIndices[table.classId] ?? 0;
      classTableIndices[table.classId] = tableIdx + 1;
      final map = rowIndexByClassAndId.putIfAbsent(table.classId, () => {});
      for (var ri = 0; ri < table.rows.length; ri++) {
        map[table.rows[ri].id] = (tableIdx: tableIdx, rowIdx: ri);
      }
    }

    final sb = StringBuffer();
    sb.writeln('${_indent}pub fn create() -> Self {');
    sb.writeln('${_indent}${_indent}let mut root = Self {');
    sb.writeln('${_indent}${_indent}${_indent}created_by: "${_escapeRustString(additionalInfo.user)}".to_string(), // ${BaseGeneratorRunner.stampMarker}');
    sb.writeln('${_indent}${_indent}${_indent}creation_time: "${_escapeRustString(additionalInfo.date)}".to_string(), // ${BaseGeneratorRunner.stampMarker}');
    sb.writeln('${_indent}${_indent}${_indent}..Default::default()');
    sb.writeln('${_indent}${_indent}};');
    sb.writeln();

    for (final enumEntity in model.cache.allEnums) {
      if (!enumEntity.autoByFile || enumEntity.values.isEmpty) continue;
      sb.writeln('${_indent}${_indent}{');
      sb.writeln('${_indent}${_indent}${_indent}let mut map = HashMap::new();');
      for (final val in enumEntity.values) {
        sb.writeln('${_indent}${_indent}${_indent}map.insert("${_escapeRustString(val.id)}".to_string(), "${_escapeRustString(val.description)}".to_string());');
      }
      sb.writeln('${_indent}${_indent}${_indent}root.path_by_enum.insert("${_escapeRustString(enumEntity.id)}".to_string(), map);');
      sb.writeln('${_indent}${_indent}}');
    }

    sb.writeln('${_indent}${_indent}let mut tables = TablesList::default();');
    for (final table in model.cache.allDataTables) {
      final classEntity = model.cache.getEntity(table.classId) as ClassMetaEntity?;
      if (classEntity == null || table.rows.isEmpty) continue;
      final className = '${data.prefix}${table.classId}${data.postfix}';
      final tableField = _rustFieldName(table.id);
      final allFields = model.cache.getAllFields(classEntity);

      sb.writeln('${_indent}${_indent}tables.$tableField = vec![');
      for (final row in table.rows) {
        sb.writeln('${_indent}${_indent}${_indent}$className {');
        sb.writeln('${_indent}${_indent}${_indent}${_indent}id: "${_escapeRustString(row.id)}".to_string(),');
        sb.writeln('${_indent}${_indent}${_indent}${_indent}is_global: true,');
        for (var fi = 0; fi < allFields.length; fi++) {
          final field = allFields[fi];
          final cellVal = fi < row.values.length ? row.values[fi] : null;
          final expr = _formatEmbeddedRustFieldExpr(model, data, field, cellVal, rowIndexByClassAndId);
          sb.writeln('${_indent}${_indent}${_indent}${_indent}${_rustFieldName(field.id)}: $expr,');
        }
        sb.writeln('${_indent}${_indent}${_indent}},');
      }
      sb.writeln('${_indent}${_indent}];');
    }
    sb.writeln('${_indent}${_indent}root.tables = tables;');
    sb.writeln();
    sb.write(indexBuilders);
    sb.write(listBuilders);
    sb.writeln('${_indent}${_indent}root');
    sb.write('${_indent}}');
    return sb.toString();
  }
}

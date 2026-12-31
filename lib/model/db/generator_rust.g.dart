// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'generator_rust.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

GeneratorRust _$GeneratorRustFromJson(Map<String, dynamic> json) =>
    GeneratorRust()
      ..$type = $enumDecodeNullable(_$GeneratorTypeEnumMap, json[r'$type'])
      ..fileName = json['fileName'] as String
      ..fileExtension = json['fileExtension'] as String
      ..prefix = json['prefix'] as String? ?? 'Model'
      ..postfix = json['postfix'] as String? ?? ''
      ..useBevyMath = json.containsKey('useBevyMath')
          ? (json['useBevyMath'] as bool? ?? true)
          : ((json['geometryClasses'] as String? ?? 'bevy_math') == 'bevy_math')
      ..useGlam = json.containsKey('useGlam')
          ? (json['useGlam'] as bool? ?? false)
          : (json['geometryClasses'] == 'glam')
      ..useSerde = json.containsKey('useSerde')
          ? (json['useSerde'] as bool? ?? true)
          : ((json['jsonSerializer'] as String? ?? 'serde') == 'serde')
      ..useFory = json['useFory'] as bool? ?? false
      ..useGlobalRoot = json['useGlobalRoot'] as bool? ?? true
      ..embedData = json['embedData'] as bool? ?? false;

Map<String, dynamic> _$GeneratorRustToJson(GeneratorRust instance) {
  final val = <String, dynamic>{};

  void writeNotNull(String key, dynamic value) {
    if (value != null) {
      val[key] = value;
    }
  }

  writeNotNull(r'$type', _$GeneratorTypeEnumMap[instance.$type]);
  val['fileName'] = instance.fileName;
  val['fileExtension'] = instance.fileExtension;
  val['prefix'] = instance.prefix;
  val['postfix'] = instance.postfix;
  val['useBevyMath'] = instance.useBevyMath;
  val['useGlam'] = instance.useGlam;
  val['useSerde'] = instance.useSerde;
  val['useFory'] = instance.useFory;
  val['useGlobalRoot'] = instance.useGlobalRoot;
  val['embedData'] = instance.embedData;
  return val;
}

const _$GeneratorTypeEnumMap = {
  GeneratorType.undefined: 'undefined',
  GeneratorType.json: 'json',
  GeneratorType.csharp: 'csharp',
  GeneratorType.java: 'java',
  GeneratorType.gdscript: 'gdscript',
  GeneratorType.rust: 'rust',
};

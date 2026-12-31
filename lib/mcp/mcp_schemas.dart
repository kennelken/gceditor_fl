import 'package:gceditor/model/db/db_model_shared.dart';

typedef JsonMap = Map<String, Object?>;

/// Helpers for declaring json schemas of the tools.
abstract class S {
  static JsonMap string(String description) => {'type': 'string', 'description': description};
  static JsonMap integer(String description, {int? min, int? max}) =>
      {'type': 'integer', 'description': description, if (min != null) 'minimum': min, if (max != null) 'maximum': max};
  static JsonMap number(String description) => {'type': 'number', 'description': description};
  static JsonMap boolean(String description) => {'type': 'boolean', 'description': description};
  static JsonMap any(String description) => {'description': description};
  static JsonMap oneOf(Iterable<String> values, String description) => {'type': 'string', 'enum': values.toList(), 'description': description};
  static JsonMap strings(String description, {int? min}) => list({'type': 'string'}, description, min: min);
  static JsonMap list(JsonMap items, String description, {int? min}) =>
      {'type': 'array', 'items': items, 'description': description, if (min != null) 'minItems': min};
  static JsonMap object(Map<String, JsonMap> properties, {List<String> required = const [], String? description}) => {
        'type': 'object',
        if (description != null) 'description': description,
        'properties': properties,
        if (required.isNotEmpty) 'required': required,
        'additionalProperties': false,
      };
  static JsonMap map(String description) => {'type': 'object', 'description': description, 'additionalProperties': true};

  static final classTypes = ClassType.values.where((e) => e != ClassType.undefined).map((e) => e.name);
  static final generatorTypes = GeneratorType.values.where((e) => e != GeneratorType.undefined).map((e) => e.name);

  static final projectPath = string('Path to the project .json file, absolute path is recommended');
  static final group = string('Id of the group (folder) to put it into. The root by default');

  static final field = object({
    'id': string('Field id'),
    'type': string('E.g. int, string, reference<Item>, list<string>, dictionary<Stat,float>, listInline<Drop>. See get_guide topic "types"'),
    'description': string('Field description'),
    'default': any('Default value, in the same format as cell values'),
    'unique': boolean('Report a problem if two rows have the same value'),
    'export': boolean('"Export column" flag, true by default. Stored only, the current generators ignore it'),
  }, required: [
    'id',
    'type'
  ]);

  static final row = object({
    'id': string('Row id. Must be unique across ALL tables of the project, so prefix it with the entity name: Weapon_Sword, not Sword. Random if omitted'),
    'values': map('Cell values by field id. Omitted fields get their defaults'),
  });

  static final enumValue = object({
    'id': string('Enum value id'),
    'description': string('Description'),
  }, required: [
    'id'
  ]);

  static final fromFiles = object({
    'enabled': boolean('Set to false to turn the scanning off and keep the current values'),
    'path_regex': string(r'Regex for the relative file path, e.g. Assets/Prefabs/(.*)\.prefab'),
    'name_template': string(r'Value id built from the regex groups, e.g. $1'),
    'path_template': string(r'Optional value description built from the regex groups, e.g. $0'),
    'exclude_path_regex': string('Skip the files with a matching path'),
    'include_content_regex': string('Take only the files with matching content'),
    'exclude_content_regex': string('Skip the files with matching content'),
  }, description: 'Fill the enum by scanning files. See get_guide topic "enums_from_files"');

  static final generator = object({
    'type': oneOf(generatorTypes, 'Generator type'),
    'file_name': string('Output file name without extension, ModelRoot by default'),
    'file_extension': string('Output file extension without a dot'),
    'namespace': string('csharp, java: namespace or package'),
    'prefix': string('csharp, java, gdscript, rust: prefix of the generated class names, "Model" by default'),
    'prefix_interface': string('csharp, java: prefix of the generated interface names, "IModel" by default'),
    'postfix': string('csharp, java, gdscript, rust: postfix of the generated class names'),
    'indentation': string('json: indentation, a tab by default'),
    'use_bevy_math': boolean('rust: use bevy_math geometry types, true by default'),
    'use_glam': boolean('rust: use glam geometry types (with local Rect/IRect), false by default'),
    'use_serde': boolean('rust: derive serde Serialize/Deserialize, true by default'),
    'use_fory': boolean('rust: derive fory ForyEnum/ForyStruct, false by default'),
    'use_global_root': boolean('rust: keep the loaded root in a global so that generated methods take no root, true by default'),
    'embed_data': boolean('csharp, java, gdscript, rust: embed all table data directly in code instead of parsing JSON, false by default'),
  }, required: [
    'type'
  ]);

  static final settings = {
    'output_path': string('Folder for the generated files, relative to the project file. Empty string resets it to "output"'),
    'history_path': string('Folder for the history files, relative to the project file. Empty string resets it to "history"'),
    'time_zone': number('Hours to shift the dates by when they are displayed in the application, a multiple of 0.5'),
    'app_files_path': string('Folders to scan for the enums filled from files, relative to the project file, ";" separated'),
    'app_files_exclude_regex': string('Regex for the relative paths to skip while scanning'),
    'auto_generate_enum_values': boolean('Rescan the enums filled from files before running generators'),
    'generators': list(generator, 'Replaces the whole list of generators'),
  };
}

import 'package:gceditor/mcp/mcp_types.dart';

const mcpInstructions = '''
gceditor manages typed config data (game balance, content, app settings) stored in a single project json file and generates json + C#/Java/GDScript/Rust code from it.
Call get_guide first if you are not familiar with gceditor. Use get_project to inspect an existing project or create_project to start a new one.
Typical flow: create_enum / create_class -> create_table / add_rows -> validate_project -> update_settings (generators) -> run_generators.
IMPORTANT, plan row ids before adding data: a row id must be unique across ALL tables of the project, not only within its table. Prefix row ids with the entity name from the very beginning: Weapon_Sword, Enemy_Goblin, Level_1 (not Sword, Goblin, 1).
Never edit the project file by hand: cells are stored by column position, so manual edits easily corrupt the data.''';

final Map<String, String> mcpGuideTopics = {
  'overview': '''
# gceditor overview
A project is one json file. It contains:
- **Classes** (the schema). class_type is one of:
  - `referenceType`: a regular class. Supports a single parent class and any number of interfaces.
  - `valueType`: a struct. No parent and no subclasses. Good for listInline items.
  - `interface`: a set of fields shared between classes. Can not have a table or a parent.
- **Enums**: lists of ids. Can be filled automatically by scanning files (see topic "enums_from_files").
- **Tables** (the data). A table holds rows of exactly one class. A class may have several tables.
- **Rows**. A row has an id and a value for every field of the table's class, including the inherited ones.
- **Groups**: folders for classes/enums (kind "classes") and for tables (kind "tables"). They only organize the tree.
- **Settings**: output folder, generators, etc.

Rules:
- Ids match `^[a-zA-Z_][a-zA-Z_0-9]+\$` (at least 2 characters).
- Classes, enums, tables and groups share one id namespace. E.g. a class `Item` and a table `Items`, but not both `Item`.
- **Row ids are unique across ALL tables**, not only within a table, because references are resolved by the row id alone.
  Two tables can not both have a row `Fire`. Prefix the ids with the entity name: `Element_Fire`, `Spell_Fire`.
  Do it for every table from the start, even if there are no conflicts yet. When importing existing data, convert the ids and the references to them the same way.
  If the original id is needed at runtime, store it in a separate string field, e.g. `key`.
- Row ids can not be plain numbers: use `Level_1` instead of `1`.
- Enum value ids only have to be unique within their enum and do not conflict with row ids.
- Field ids are unique within a class including its parents and interfaces.
- A `reference<Class>` cell holds the id of a row from any table of that class or of its subclasses. An empty string means null.
- A `reference<Enum>` cell holds an enum value id and can not be empty.''',
  'types': '''
# Field types
Built-in types: ${McpTypes.builtInTypes.join(', ')}.
Composite types:
- `reference<X>`: X is a class or an enum. The short form `X` is accepted too.
- `list<T>`, `set<T>`: T is a built-in type (except text) or reference<X>.
- With the csharp generator a value type can not have a reference field to itself, directly or through other value types (collections are fine).
- `dictionary<K,V>`: K and V follow the same rule as T. With the rust generator K can not be float, double, color, vector2, vector3, vector4 or rectangle.
- `listInline<X>`: a list of X objects stored directly in the cell. X must be a class without a parent and interfaces, with non-collection fields only.
Collections can not be nested. Use listInline or a separate table instead.

# Cell values (the same format is used for reading and writing)
| type | json |
|---|---|
| bool | true / false |
| int, long, float, double | number |
| string, text | string |
| reference | row id or enum value id; "" for null |
| date | "yyyy.MM.dd HH:mm", stored in UTC |
| duration | "1d 2h 30m 15s 500ms", any part can be omitted |
| color | "#AARRGGBB"; "#RRGGBB" and an ARGB integer are accepted too |
| vector2, vector3, vector4 (and ...Int) | "x:1 y:2 z:3 w:4"; {"x":1,"y":2} is accepted too |
| rectangle, rectangleInt | "x:0 y:0 w:10 h:10"; an object is accepted too |
| list, set | [value, ...] |
| dictionary | {"key": value} |
| listInline | [{"field": value, ...}, ...]; omitted fields get their defaults |''',
  'workflow': '''
# Building a project
1. create_project.
2. create_enum for the closed sets of values, create_class for the entities. A referenced class must exist before the field that references it. For mutual references create both classes first, then use add_fields.
3. Choose a row id prefix for every table (`Weapon_`, `Enemy_`, ...), because row ids are unique across all tables.
4. create_table for every class that holds data. Fill the referenced tables first.
5. Check `problems` in every response. References to rows that are not created yet are reported there, they disappear once the rows are added.
6. update_settings to configure output_path and generators, then run_generators.

# Modifying a project
- get_project shows the structure, get_classes the schema, get_rows the data, search finds ids and usages.
- Every modifying tool is atomic: if anything in the call is invalid, nothing is saved. Prefer one call with many rows/fields to many calls.
- Existing data survives schema changes: new fields are filled with their defaults, renaming an id updates all references to it.
- Changing a field type converts the values where possible and resets the rest to the default.
- Deleting rows or enum values does not touch the cells that reference them: they are reported as invalidReference problems.
- undo reverts the last modification made by this server process.

# The desktop application
The gceditor application reads the project file only when it opens a project and overwrites the file on the next change made in it.
Do not modify a project while it is open there. Ask the user to close it first and to reopen it afterwards.''',
  'generators': '''
# Generators
Configured by update_settings (`generators` replaces the whole list) and executed by run_generators. Files are written to `output_path` (relative to the project file, "output" by default).
The generated JSON loaders report problems of the data, missing fields included, to an error handler and go on loading. The default handler logs them; pass your own for anything else.
| type | default file | options |
|---|---|---|
| json | ModelRoot.json | indentation |
| csharp | ModelRoot.cs | namespace, prefix, prefix_interface, postfix, embed_data |
| java | ModelRoot.java | namespace, prefix, prefix_interface, postfix, embed_data |
| gdscript | ModelRoot.gd | prefix, postfix, embed_data |
| rust | ModelRoot.rs | prefix, postfix, use_bevy_math, use_glam, use_serde, use_fory, use_global_root, embed_data |

- `json` exports the data. The code generators export the classes and the parser of that json, so a project normally has the json generator plus one per language.
- prefix/postfix are added to the generated class names: class `Item` becomes `ModelItem` by default.
- The Java file must be named after its root class: prefix + "Root" + postfix, i.e. `ModelRoot` by default.
- export_list of a class generates a list with all its items in every language, export_list of a table in C#, Java, and Rust.
- The "export" flag of a field is stored in the project, but the current generators ignore it.
- GDScript does not support interfaces. Rust turns reference types into structs, GDScript turns value types into classes.
- Rust: `use_serde: false` omits `serde` derives, while `serde_json` is still used by `parse_with_context`.
- A file is rewritten only if its payload has changed.
- C# usage: `var config = ModelRoot.Parse(jsonText);`''',
  'enums_from_files': '''
# Enums filled from files
Useful for referencing assets (prefabs, sprites, ...) by id. Pass `from_files` to create_enum or update_enum:
- path_regex: matched against file paths relative to the project folder, with "/" separators. E.g. `Assets/Prefabs/(.*)\\.prefab`
- name_template: enum value id, `\$1` is the first group. Invalid characters are replaced by "_".
- path_template: optional, stored as the value description and exported to json as "pathByEnum". `\$0` is the whole match.
- exclude_path_regex, include_content_regex, exclude_content_regex: optional filters.
The scanned folders are set by update_settings: app_files_path (relative to the project folder, ";" separated, "." by default) and app_files_exclude_regex (hidden files by default).
The first value is always `Undefined`. The values are rescanned by update_enum (rescan=true) and before run_generators if auto_generate_enum_values is on.''',
};

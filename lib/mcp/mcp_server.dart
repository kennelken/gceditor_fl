import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/server.dart';
import 'package:gceditor/mcp/mcp_error.dart';
import 'package:gceditor/mcp/mcp_guide.dart';
import 'package:gceditor/mcp/mcp_operations.dart';
import 'package:gceditor/mcp/mcp_project.dart';
import 'package:gceditor/mcp/mcp_schemas.dart';
import 'package:gceditor/mcp/mcp_types.dart';
import 'package:gceditor/mcp/mcp_values.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/class_meta_group.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db/table_meta_group.dart';
import 'package:gceditor/model/db_model_problems.dart';
import 'package:gceditor/model/state/db_model_factory.dart';
import 'package:gceditor/server/generators/generators_executor.dart';
import 'package:path/path.dart' as path;

/// MCP server that lets AI agents create, inspect, modify and export gceditor projects without running the application.
base class GceditorMcpServer extends MCPServer with ToolsSupport {
  static const version = '1.0.0';
  static const _maxReportedProblems = 20;
  static const _maxPageSize = 500;

  final McpProjectStorage storage;

  GceditorMcpServer(super.channel, {required this.storage})
      : super.fromStreamChannel(
          implementation: Implementation(name: 'gceditor', version: version),
          instructions: mcpInstructions,
        ) {
    _registerReadTools();
    _registerSchemaTools();
    _registerDataTools();
    _registerProjectTools();
  }

  void _registerReadTools() {
    _tool(
      'get_guide',
      'Explains how gceditor works: project structure, field types and cell value formats, workflow, generators. '
          'Read it before the first modification of a project.',
      {'topic': S.oneOf(mcpGuideTopics.keys, 'Return a single topic. All topics by default')},
      readOnly: true,
      withProject: false,
      (args) => args['topic'] == null ? mcpGuideTopics.values.join('\n\n') : mcpGuideTopics[args['topic']]!,
    );

    _tool(
      'get_project',
      'Returns the structure of a project: settings, generators, trees of classes and tables with sizes, number of problems. '
          'Use it first to get familiar with an existing project.',
      {},
      readOnly: true,
      (args) {
        final project = _open(args);
        final model = project.model;
        return {
          'project_path': project.file.path,
          'settings': _settingsToJson(project),
          'classes': model.classes.map((e) => _classToTree(model, e)).toList(),
          'tables': model.tables.map(_tableToTree).toList(),
          'problems': _problemsSummary(project.computeModelProblems()),
        };
      },
    );

    _tool(
      'get_classes',
      'Returns complete definitions of classes (own and inherited fields with types and defaults, tables, usages) and enums (values).',
      {'ids': S.strings('Ids of the classes and enums. All of them by default')},
      readOnly: true,
      (args) {
        final project = _open(args);
        final model = project.model;
        final ids = (args['ids'] as List?)?.cast<String>() ?? [...model.cache.allEnums.map((e) => e.id), ...model.cache.allClasses.map((e) => e.id)];
        return ids.map((id) {
          final entity = model.cache.getClass(id);
          return entity is ClassMetaEntityEnum ? _enumToJson(entity) : _classToJson(model, project.getClass(id));
        }).toList();
      },
    );

    _tool(
      'get_rows',
      'Returns rows of a table with the values by field id.',
      {
        'table_id': S.string('Table id'),
        'row_ids': S.strings('Return only these rows'),
        'fields': S.strings('Return only these fields. All fields by default'),
        'offset': S.integer('Number of rows to skip, 0 by default', min: 0),
        'limit': S.integer('Max number of rows to return, 50 by default', min: 1, max: _maxPageSize),
      },
      required: ['table_id'],
      readOnly: true,
      (args) {
        final project = _open(args);
        final table = project.getTable(args['table_id'] as String);
        final fields = project.getTableFields(table);
        final fieldIds = (args['fields'] as List?)?.cast<String>();
        if (fieldIds != null) //
          McpValues.checkFieldNames(fieldIds, fields, table.id);

        var rows = table.rows;
        if (args['row_ids'] != null) {
          final rowIds = (args['row_ids'] as List).cast<String>();
          final missing = rowIds.where((id) => !rows.any((e) => e.id == id));
          if (missing.isNotEmpty) //
            throw McpError('Table "${table.id}" does not have row(s) ${missing.join(', ')}');
          rows = rows.where((e) => rowIds.contains(e.id)).toList();
        }

        final offset = args['offset'] as int? ?? 0;
        final page = rows.skip(offset).take(args['limit'] as int? ?? 50).toList();
        return {
          'table_id': table.id,
          'class_id': table.classId,
          'total': rows.length,
          if (offset + page.length < rows.length) 'next_offset': offset + page.length,
          'rows': page
              .map((row) => {
                    'id': row.id,
                    'values': {
                      for (var i = 0; i < fields.length; i++)
                        if (fieldIds?.contains(fields[i].id) ?? true) fields[i].id: McpValues.toJson(project.model, fields[i], row.values[i])
                    },
                  })
              .toList(),
        };
      },
    );

    _tool(
      'search',
      'Finds text in ids, descriptions and cell values. Use exact=true with an id to find all its usages, e.g. before deleting a row.',
      {
        'query': S.string('Text to find, case insensitive'),
        'exact': S.boolean('Match whole ids and whole values only, case sensitive'),
        'limit': S.integer('Max number of results, 50 by default', min: 1, max: _maxPageSize),
      },
      required: ['query'],
      readOnly: true,
      (args) => _search(_open(args), args['query'] as String, args['exact'] == true, args['limit'] as int? ?? 50),
    );

    _tool(
      'validate_project',
      'Lists the problems of a project: broken references, invalid or repeating values, features not supported by the configured generators.',
      {'limit': S.integer('Max number of problems to return, 100 by default', min: 1, max: _maxPageSize)},
      readOnly: true,
      (args) {
        final project = _open(args);
        final problems = project.computeModelProblems();
        return {
          ..._problemsSummary(problems),
          'items': problems.take(args['limit'] as int? ?? 100).map((e) => _problemToJson(project.model, e)).toList(),
        };
      },
    );
  }

  void _registerSchemaTools() {
    _edit(
      'create_class',
      'Creates a class with its fields. Referenced classes and enums must already exist (except for the class itself).',
      {
        'id': S.string('Class id'),
        'description': S.string('Description'),
        'class_type': S.oneOf(S.classTypes, 'referenceType by default'),
        'parent': S.string('Id of the parent class to inherit fields from'),
        'interfaces': S.strings('Ids of the interfaces to implement'),
        'fields': S.list(S.field, 'Own fields, without the inherited ones'),
        'export_list': S.boolean('Generate a list with all the items of this class'),
        'group': S.group,
      },
      required: ['id'],
      (project, args) => project.createClass(args),
    );

    _edit(
      'update_class',
      'Changes type, parent or interfaces of a class. Only the specified arguments are applied. Fields are modified by add_fields, update_field and delete_fields, '
          'id and description by edit_entity. Values of the fields that are no longer inherited are lost.',
      {
        'id': S.string('Class id'),
        'class_type': S.oneOf(S.classTypes, 'New class type'),
        'parent': S.string('Id of the new parent class, an empty string removes the parent'),
        'interfaces': S.strings('The complete new list of interfaces'),
        'export_list': S.boolean('Generate a list with all the items of this class'),
      },
      required: ['id'],
      destructive: true,
      (project, args) => project.updateClass(args),
    );

    _edit(
      'add_fields',
      'Adds fields to a class. The existing rows get the default values.',
      {
        'class_id': S.string('Class id'),
        'fields': S.list(S.field, 'Fields to add', min: 1),
        'index': S.integer('Position among own fields of the class. The end by default', min: 0),
      },
      required: ['class_id', 'fields'],
      (project, args) =>
          project.addFields(args['class_id'] as String, (args['fields'] as List).map((e) => (e as Map).cast<String, Object?>()).toList(),
              index: args['index'] as int?),
    );

    _edit(
      'update_field',
      'Changes a field of a class. Only the specified arguments are applied. If the type is changed, the existing values are converted when possible '
          'and reset to the default otherwise.',
      {
        'class_id': S.string('Id of the class that declares the field'),
        'id': S.string('Current field id'),
        'new_id': S.string('New field id'),
        'type': S.string('New type, e.g. int, reference<Item>, list<string>'),
        'description': S.string('New description'),
        'default': S.any('New default value. It is used for the new rows only'),
        'unique': S.boolean('Report a problem if two rows have the same value'),
        'export': S.boolean('"Export column" flag. Stored only, the current generators ignore it'),
        'index': S.integer('New position among own fields of the class', min: 0),
      },
      required: ['class_id', 'id'],
      destructive: true,
      (project, args) => project.updateField(args),
    );

    _edit(
      'delete_fields',
      'Deletes fields of a class together with their values in all tables.',
      {'class_id': S.string('Id of the class that declares the fields'), 'ids': S.strings('Field ids', min: 1)},
      required: ['class_id', 'ids'],
      destructive: true,
      (project, args) => project.deleteFields(args['class_id'] as String, (args['ids'] as List).cast<String>()),
    );

    _edit(
      'create_enum',
      'Creates an enum with either the listed values or the values taken from file names.',
      {
        'id': S.string('Enum id'),
        'description': S.string('Description'),
        'values': S.list(S.enumValue, 'Values'),
        'from_files': S.fromFiles,
        'group': S.group,
      },
      required: ['id'],
      (project, args) {
        project.createEnum(args);
        return {'values_count': project.getEnum(args['id'] as String).values.length};
      },
    );

    _edit(
      'update_enum',
      'Adds, renames, describes and deletes values of an enum. Renaming a value updates all the cells that use it.',
      {
        'id': S.string('Enum id'),
        'add_values': S.list(S.enumValue, 'Values to add'),
        'update_values': S.list(
          S.object({
            'id': S.string('Current value id'),
            'new_id': S.string('New value id'),
            'description': S.string('New description'),
          }, required: [
            'id'
          ]),
          'Values to modify',
        ),
        'delete_values': S.strings('Ids of the values to delete'),
        'from_files': S.fromFiles,
        'rescan': S.boolean('Scan the files again using the current from_files settings'),
      },
      required: ['id'],
      destructive: true,
      (project, args) {
        project.updateEnum(args);
        return {'values_count': project.getEnum(args['id'] as String).values.length};
      },
    );

    _edit(
      'create_group',
      'Creates a folder for classes and enums or for tables.',
      {
        'id': S.string('Group id'),
        'kind': S.oneOf(['classes', 'tables'], 'What the group is for'),
        'description': S.string('Description'),
        'group': S.string('Id of the parent group. The root by default'),
      },
      required: ['id', 'kind'],
      (project, args) => project.createGroup(args),
    );

    _edit(
      'edit_entity',
      'Renames, describes or moves a class, enum, table or group. Renaming updates all the references.',
      {
        'id': S.string('Current id'),
        'new_id': S.string('New id'),
        'description': S.string('New description'),
        'group': S.string('Id of the group to move to, an empty string for the root'),
        'index': S.integer('Position inside of the group', min: 0),
      },
      required: ['id'],
      (project, args) => project.editEntity(args),
    );

    _edit(
      'delete_entities',
      'Deletes classes, enums, tables (with all their rows) and groups. Fails if a class or an enum is still used or a group is not empty, '
          'unless everything that depends on it is listed too.',
      {'ids': S.strings('Ids to delete, in any order', min: 1)},
      required: ['ids'],
      destructive: true,
      (project, args) => project.deleteEntities((args['ids'] as List).cast<String>()),
    );
  }

  void _registerDataTools() {
    _edit(
      'create_table',
      'Creates a table for the rows of a class, optionally with rows. Row ids must be unique across ALL tables, use a prefix per table, e.g. Weapon_Sword.',
      {
        'id': S.string('Table id'),
        'class_id': S.string('Class of the rows, not an interface'),
        'description': S.string('Description'),
        'rows': S.list(S.row, 'Rows'),
        'export_list': S.boolean('Generate a list with all the items of this table (C#, Java, and Rust)'),
        'group': S.group,
      },
      required: ['id', 'class_id'],
      (project, args) => project.createTable(args),
    );

    _edit(
      'update_table',
      'Changes the class of a table. The values of the fields with the same id are kept, the others are lost. Use edit_entity to rename or move a table.',
      {
        'id': S.string('Table id'),
        'class_id': S.string('New class of the rows'),
        'export_list': S.boolean('Generate a list with all the items of this table (C#, Java, and Rust)'),
      },
      required: ['id'],
      destructive: true,
      (project, args) => project.updateTable(args),
    );

    _edit(
      'add_rows',
      'Adds rows to a table. Row ids must be unique across ALL tables, use a prefix per table, e.g. Weapon_Sword.',
      {
        'table_id': S.string('Table id'),
        'rows': S.list(S.row, 'Rows to add', min: 1),
        'index': S.integer('Position to insert at. The end by default', min: 0),
      },
      required: ['table_id', 'rows'],
      (project, args) => {
        'row_ids': project.addRows(args['table_id'] as String, (args['rows'] as List).map((e) => (e as Map).cast<String, Object?>()).toList(),
            index: args['index'] as int?)
      },
    );

    _edit(
      'update_rows',
      'Changes cell values, ids and positions of rows. Only the specified fields are modified. Changing a row id updates the cells that reference it.',
      {
        'table_id': S.string('Table id'),
        'rows': S.list(
          S.object({
            'id': S.string('Current row id'),
            'new_id': S.string('New row id, unique across ALL tables'),
            'values': S.map('New cell values by field id'),
            'index': S.integer('New position in the table', min: 0),
          }, required: [
            'id'
          ]),
          'Rows to modify',
          min: 1,
        ),
      },
      required: ['table_id', 'rows'],
      destructive: true,
      (project, args) => {
        'changed_cells': project.updateRows(args['table_id'] as String, (args['rows'] as List).map((e) => (e as Map).cast<String, Object?>()).toList())
      },
    );

    _edit(
      'delete_rows',
      'Deletes rows. The cells that reference them are not modified and reported as problems.',
      {'table_id': S.string('Table id'), 'row_ids': S.strings('Row ids', min: 1)},
      required: ['table_id', 'row_ids'],
      destructive: true,
      (project, args) => project.deleteRows(args['table_id'] as String, (args['row_ids'] as List).cast<String>()),
    );
  }

  void _registerProjectTools() {
    _tool(
      'create_project',
      'Creates a new project file. Fails if the file already exists.',
      {
        'template': S.oneOf(['empty', 'sample'], 'empty by default. "sample" contains example classes and tables'),
        ...S.settings,
        'generators': S.list(S.generator, 'Generators to configure, only json by default'),
      },
      (args) {
        final model = args['template'] == 'sample' ? DbModelFactory().createDefaultDbModel() : DbModel();
        final project = storage.create(args['project_path'] as String, model);
        if (args['template'] != 'sample' || args['generators'] != null) {
          model.settings.generators = [];
          args['generators'] ??= [
            {'type': GeneratorType.json.name}
          ];
        }
        project.updateSettings(args);
        return _save(project, 'create_project', {'project_path': project.file.path});
      },
    );

    _edit(
      'update_settings',
      'Changes project settings and generators. Only the specified arguments are applied.',
      S.settings,
      (project, args) {
        project.updateSettings(args);
        return {'settings': _settingsToJson(project)};
      },
    );

    _tool(
      'run_generators',
      'Exports the project: runs the configured generators and writes json and code files to the output folder. '
          'Refuses to run if the project has problems of severity "error".',
      {
        'types': S.list({'type': 'string', 'enum': S.generatorTypes.toList()}, 'Run only the generators of these types. All by default'),
        'output_path': S.string('Write to this folder instead of the configured one, relative to the project file'),
        'ignore_errors': S.boolean('Run even if the project has errors'),
      },
      _runGenerators,
    );

    _tool(
      'undo',
      'Reverts the last modification of the project made by this server process. Can be called repeatedly. Generated files are not reverted.',
      {},
      destructive: true,
      (args) {
        final action = storage.undo(args['project_path'] as String);
        return {'reverted': action, 'problems': _problemsSummary(_open(args).computeModelProblems())};
      },
    );
  }

  Future<Object> _runGenerators(JsonMap args) async {
    final project = _open(args);
    final types = (args['types'] as List?)?.cast<String>();
    final generators = (project.model.settings.generators ?? []).where((e) => types?.contains(e.$type!.name) ?? true).toList();
    if (generators.isEmpty) {
      throw McpError(types == null
          ? 'No generators are configured. Use update_settings to add them'
          : 'The project does not have generators of type ${types.join(', ')}. Use update_settings to add them');
    }

    if (project.model.settings.autoGenerateEnumValues) {
      for (final id in project.model.cache.allEnums.where((e) => e.autoByFile).map((e) => e.id).toList()) //
        project.scanEnum(id);
    }

    final problems = project.computeModelProblems();
    final errors = problems.where((e) => e.severity == ProblemSeverity.error);
    if (errors.isNotEmpty && args['ignore_errors'] != true) {
      final items = errors.take(_maxReportedProblems).map((e) => _problemToJson(project.model, e)).toList();
      throw McpError('Nothing was generated, because the project has ${errors.length} error(s). '
          'Fix them or pass ignore_errors=true.\n${_encode(items)}');
    }
    storage.save(project, 'run_generators (enums update)');

    final outputFolder = args['output_path'] == null ? project.outputFolder : project.resolvePath(args['output_path'] as String);
    final results = <JsonMap>[];
    for (final generator in generators) {
      final file = File(path.join(outputFolder, '${generator.fileName}.${generator.fileExtension}'));
      final previousContent = file.existsSync() ? file.readAsStringSync() : null;
      final result = await executeGenerator(model: project.model, generatorData: generator, outputFolder: outputFolder, user: storage.user);
      results.add({
        'type': generator.$type!.name,
        'file': file.path,
        if (result.success)
          'status': previousContent == null ? 'created' : (previousContent == file.readAsStringSync() ? 'unchanged' : 'updated')
        else ...{'status': 'failed', 'error': result.error},
      });
    }

    final response = {'generators': results, 'problems': _problemsSummary(problems)};
    if (results.any((e) => e['status'] == 'failed')) //
      throw McpError(_encode(response));
    return response;
  }

  // ---- infrastructure

  McpProject _open(JsonMap args) => storage.open(args['project_path'] as String);

  /// Registers a tool that modifies a project: loads it, applies the changes and saves it only if all of them are successful.
  void _edit(
    String name,
    String description,
    Map<String, JsonMap> properties,
    Object? Function(McpProject project, JsonMap args) action, {
    List<String> required = const [],
    bool destructive = false,
  }) {
    _tool(name, description, properties, required: required, destructive: destructive, (args) {
      final project = _open(args);
      final result = action(project, args);
      return _save(project, name, result is JsonMap ? result : {});
    });
  }

  JsonMap _save(McpProject project, String action, JsonMap result) {
    final contentBefore = project.content;
    final saved = storage.save(project, action);
    final problems = project.computeModelProblems();

    final knownProblems = contentBefore == null || problems.isEmpty ? <String>{} : computeProblems(contentBefore).map(_problemKey).toSet();
    final newProblems = problems.where((e) => !knownProblems.contains(_problemKey(e))).toList();
    return {
      'saved': saved,
      if (!saved) 'note': 'Nothing has changed',
      ...result,
      'problems': _problemsSummary(problems),
      if (newProblems.isNotEmpty) 'new_problems': newProblems.take(_maxReportedProblems).map((e) => _problemToJson(project.model, e)).toList(),
    };
  }

  void _tool(
    String name,
    String description,
    Map<String, JsonMap> properties,
    FutureOr<Object> Function(JsonMap args) action, {
    List<String> required = const [],
    bool withProject = true,
    bool readOnly = false,
    bool destructive = false,
  }) {
    final schema = S.object(
      {if (withProject) 'project_path': S.projectPath, ...properties},
      required: [if (withProject) 'project_path', ...required],
    );

    registerTool(
      Tool(
        name: name,
        description: description,
        inputSchema: ObjectSchema.fromMap(schema),
        annotations: ToolAnnotations(readOnlyHint: readOnly, destructiveHint: destructive, openWorldHint: false),
      ),
      (request) => _queue(() async {
        try {
          final result = await action({...?request.arguments});
          return CallToolResult(content: [TextContent(text: result is String ? result : _encode(result))]);
        } on McpError catch (e) {
          return _error(e.message);
        } on FileSystemException catch (e) {
          return _error('$e');
        } catch (e, callstack) {
          stderr.writeln('Tool "$name" failed: $e\n$callstack');
          return _error('Internal error, nothing was saved: $e');
        }
      }),
    );
  }

  static CallToolResult _error(String message) => CallToolResult(isError: true, content: [TextContent(text: message)]);

  static String _encode(Object value) => jsonEncode(value);

  Future<void> _lastCall = Future.value();

  /// Clients may send several calls at once, but they must not overlap because they work with the same files.
  Future<T> _queue<T>(Future<T> Function() action) {
    final result = _lastCall.then((_) => action());
    _lastCall = result.then((_) {}, onError: (_) {});
    return result;
  }

  // ---- json representation

  static JsonMap _settingsToJson(McpProject project) {
    final settings = project.model.settings;
    return {
      'output_folder': project.outputFolder,
      'time_zone': settings.timeZone,
      'app_files_path': settings.appFilesPath,
      'app_files_exclude_regex': settings.appFilesPathExcludeRegex,
      'auto_generate_enum_values': settings.autoGenerateEnumValues,
      'generators': (settings.generators ?? []).map((e) {
        // the same names as in update_settings
        return e.toJson().map((key, value) => MapEntry(key.replaceAll('\$', '').replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}'), value))
          ..removeWhere((key, _) => key == 'geometry_classes' || key == 'json_serializer');
      }).toList(),
    };
  }

  static JsonMap _classToTree(DbModel model, ClassMeta entity) => {
        'id': entity.id,
        'kind': switch (entity) {
          ClassMetaGroup() => 'group',
          ClassMetaEntityEnum() => 'enum',
          final ClassMetaEntity e when e.classType == ClassType.interface => 'interface',
          _ => 'class',
        },
        if (entity.description.isNotEmpty) 'description': entity.description,
        if (entity is ClassMetaEntity && entity.parent != null) 'parent': entity.parent,
        if (entity is ClassMetaEntity && entity.interfaces.isNotEmpty) 'interfaces': entity.interfaces,
        if (entity is ClassMetaEntity) 'fields_count': model.cache.getAllFields(entity).length,
        if (entity is ClassMetaEntityEnum) 'values_count': entity.values.length,
        if (entity is ClassMetaGroup) 'entries': entity.entries.map((e) => _classToTree(model, e)).toList(),
      };

  static JsonMap _tableToTree(TableMeta entity) => {
        'id': entity.id,
        'kind': entity is TableMetaGroup ? 'group' : 'table',
        if (entity.description.isNotEmpty) 'description': entity.description,
        if (entity is TableMetaEntity) 'class_id': entity.classId,
        if (entity is TableMetaEntity && entity.exportList != null) 'export_list': entity.exportList,
        if (entity is TableMetaEntity) 'rows_count': entity.rows.length,
        if (entity is TableMetaGroup) 'entries': entity.entries.map(_tableToTree).toList(),
      };

  static JsonMap _enumToJson(ClassMetaEntityEnum entity) => {
        'id': entity.id,
        'kind': 'enum',
        'description': entity.description,
        'values': entity.values.map((e) => {'id': e.id, if (e.description.isNotEmpty) 'description': e.description}).toList(),
        if (entity.autoByFile)
          'from_files': {
            'path_regex': entity.filePathRegex,
            'name_template': entity.enumNameFromRegex,
            'path_template': entity.pathValueFromRegex,
            'exclude_path_regex': entity.filePathRegexExclude,
            'include_content_regex': entity.fileContentRegexInclude,
            'exclude_content_regex': entity.fileContentRegexExclude,
          },
      };

  static JsonMap _classToJson(DbModel model, ClassMetaEntity entity) => {
        'id': entity.id,
        'kind': 'class',
        'class_type': entity.classType.name,
        'description': entity.description,
        'parent': entity.parent,
        'interfaces': entity.interfaces,
        'export_list': entity.exportList,
        'fields': entity.fields.map((e) => _fieldToJson(model, e)).toList(),
        'inherited_fields':
            model.cache.getInheritedFields(entity).map((e) => {..._fieldToJson(model, e), 'declared_in': model.cache.getFieldOwner(e)?.id}).toList(),
        'derived_classes': model.cache.getImplementingClasses(entity).map((e) => e.id).toList(),
        'tables': model.cache.allDataTables.where((e) => e.classId == entity.id).map((e) => e.id).toList(),
      };

  static JsonMap _fieldToJson(DbModel model, ClassMetaFieldDescription field) => {
        'id': field.id,
        'type': McpTypes.format(field),
        if (field.description.isNotEmpty) 'description': field.description,
        if (field.defaultValue.isNotEmpty) 'default': McpValues.toJson(model, field, model.cache.getDefaultValue(field)),
        if (field.isUniqueValue) 'unique': true,
        if (!field.toExport) 'export': false,
      };

  static JsonMap _problemsSummary(List<DbModelProblem> problems) {
    final errors = problems.where((e) => e.severity == ProblemSeverity.error).length;
    return {'errors': errors, 'warnings': problems.length - errors};
  }

  static JsonMap _problemToJson(DbModel model, DbModelProblem problem) {
    final rowIndex = problem.rowIndex;
    return {
      'severity': problem.severity.name,
      'type': problem.type.name,
      if (problem.classId != null) 'class_id': problem.classId,
      if (problem.tableId != null) 'table_id': problem.tableId,
      if (problem.tableId != null && rowIndex != null) 'row_id': model.cache.getTable<TableMetaEntity>(problem.tableId)?.rows[rowIndex].id,
      if (problem.fieldId != null) 'field': problem.fieldId,
      if (problem.innerListRowIndex != null) 'item_index': problem.innerListRowIndex,
      if (problem.value != null) 'value': problem.value,
      if (problem.details != null) 'details': problem.details,
    };
  }

  static String _problemKey(DbModelProblem e) =>
      [e.type.name, e.classId, e.tableId, e.fieldId, e.rowIndex, e.innerListRowIndex, e.innerListColumnIndex, e.value, e.details].join('|');

  static JsonMap _search(McpProject project, String query, bool exact, int limit) {
    if (query.isEmpty) //
      throw McpError('query is empty');
    final model = project.model;
    final results = <JsonMap>[];
    var total = 0;

    final lowerQuery = query.toLowerCase();
    bool matches(Object? value) => exact ? value?.toString() == query : (value?.toString().toLowerCase().contains(lowerQuery) ?? false);
    bool matchesDeep(Object? value) => switch (value) {
          final List<Object?> list => list.any(matchesDeep),
          final Map<Object?, Object?> map => map.values.any(matchesDeep),
          _ => matches(value),
        };
    void add(JsonMap result) {
      total++;
      if (results.length < limit) //
        results.add(result);
    }

    for (final entity in <IIdentifiable>[...model.cache.allClassesMetas, ...model.cache.allTablesMetas]) {
      if (matches(entity.id) || matches((entity as IDescribable).description))
        add({'kind': entity is ClassMetaEntityEnum ? 'enum' : (entity is IMetaGroup ? 'group' : (entity is ClassMeta ? 'class' : 'table')), 'id': entity.id});
      if (entity is ClassMetaEntityEnum) {
        for (final value in entity.values) {
          if (matches(value.id) || matches(value.description)) //
            add({'kind': 'enum_value', 'enum_id': entity.id, 'id': value.id});
        }
      }
      if (entity is ClassMetaEntity) {
        if (entity.parent != null && matches(entity.parent) || entity.interfaces.any(matches)) //
          add({'kind': 'class_inheritance', 'id': entity.id, 'parent': entity.parent, 'interfaces': entity.interfaces});
        for (final field in entity.fields) {
          final classIds = [field.typeInfo, field.keyTypeInfo, field.valueTypeInfo].map((e) => e?.classId);
          if (matches(field.id) || matches(field.description) || classIds.any(matches)) //
            add({'kind': 'field', 'class_id': entity.id, 'id': field.id, 'type': McpTypes.format(field)});
        }
      }
      if (entity is TableMetaEntity) {
        if (matches(entity.classId)) //
          add({'kind': 'table_class', 'id': entity.id, 'class_id': entity.classId});
        if (entity.classId.isEmpty) //
          continue;
        final fields = project.getTableFields(entity);
        for (final row in entity.rows) {
          if (matches(row.id)) //
            add({'kind': 'row', 'table_id': entity.id, 'id': row.id});
          for (var i = 0; i < fields.length; i++) {
            final value = McpValues.toJson(model, fields[i], row.values[i]);
            // dictionary keys may be ids as well
            final keys = fields[i].typeInfo.type == ClassFieldType.dictionary && value is Map ? value.keys : const <Object?>[];
            if (matchesDeep(value) || keys.any(matches)) //
              add({'kind': 'cell', 'table_id': entity.id, 'row_id': row.id, 'field': fields[i].id, 'value': value});
          }
        }
      }
    }
    return {'total': total, 'results': results};
  }
}

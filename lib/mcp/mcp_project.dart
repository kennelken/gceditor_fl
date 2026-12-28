import 'dart:convert';
import 'dart:io';

import 'package:gceditor/consts/config.dart';
import 'package:gceditor/mcp/mcp_error.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/db_cmd/base_db_cmd.dart';
import 'package:gceditor/model/db_model_problems.dart';
import 'package:gceditor/model/db_network/history_item_data_entry.dart';
import 'package:gceditor/model/project_context.dart';
import 'package:path/path.dart' as path;

/// Access to the project files. Keeps nothing but the undo stack in memory: every operation starts with reading the file,
/// so the changes made by other tools between the calls are never lost.
class McpProjectStorage {
  static const _maxUndoDepth = 50;

  final String user;

  /// Name of the history file to write the commands to. The history is disabled if empty.
  final String historyTag;

  final _undoStacks = <String, List<_UndoEntry>>{};

  McpProjectStorage({required this.user, required this.historyTag});

  static File resolveFile(String projectPath) {
    if (projectPath.trim().isEmpty) //
      throw McpError('project_path is empty');
    final file = File(path.normalize(path.absolute(projectPath)));
    return file.existsSync() ? File(file.resolveSymbolicLinksSync()) : file;
  }

  McpProject open(String projectPath) {
    final file = resolveFile(projectPath);
    if (!file.existsSync()) //
      throw McpError('Project file "${file.path}" does not exist. Use create_project to create it');

    final content = file.readAsStringSync();
    return McpProject._(file, content, _parse(content, file.path));
  }

  McpProject create(String projectPath, DbModel model) {
    final file = resolveFile(projectPath);
    if (path.extension(file.path) != '.${Config.projectFileExtension}') //
      throw McpError('project_path must be a path to a .${Config.projectFileExtension} file');
    if (file.existsSync()) //
      throw McpError('"${file.path}" already exists');
    file.parent.createSync(recursive: true);
    return McpProject._(file, null, model);
  }

  static DbModel _parse(String content, String filePath) {
    try {
      final json = jsonDecode(content);
      if (json is! Map<String, dynamic> || json['classes'] is! List || json['tables'] is! List || json['settings'] is! Map) //
        throw McpError('"classes", "tables" or "settings" is missing');

      final model = DbModel.fromJson(json);
      model.cache.allClasses; // builds the cache, so fails on broken inheritance
      return model;
    } catch (e) {
      throw McpError('"$filePath" is not a valid gceditor project: $e');
    }
  }

  /// Writes the project file and the history. Returns false if there is nothing to save.
  bool save(McpProject project, String action) {
    final content = Config.fileJsonOptions.convert(project.model.toJson());
    if (content == project.content) //
      return false;

    _parse(content, project.file.path); // never replace the file with something the application is not able to open

    if ((project.file.existsSync() ? project.file.readAsStringSync() : null) != project.content) //
      throw McpError('"${project.file.path}" was changed by another process during the operation. Nothing was saved, try again');

    _writeAtomically(project.file, content);
    _appendHistory(project);

    final stack = _undoStacks.putIfAbsent(project.file.path, () => []);
    stack.add(_UndoEntry(
      action: action,
      before: project.content,
      after: content,
      commandIds: project._history.map((e) => e.id).toSet(),
      historyFile: _historyFile(project),
    ));
    if (stack.length > _maxUndoDepth) //
      stack.removeAt(0);
    project._content = content;
    return true;
  }

  /// Returns the name of the reverted action.
  String undo(String projectPath) {
    final file = resolveFile(projectPath);
    final stack = _undoStacks[file.path];
    if (stack == null || stack.isEmpty || stack.last.before == null) //
      throw McpError('Nothing to undo: only the modifications made by this server process can be reverted');

    final entry = stack.last;
    if (!file.existsSync() || file.readAsStringSync() != entry.after) //
      throw McpError('Can not undo "${entry.action}": the project was changed by another process since then');

    _writeAtomically(file, entry.before!);
    stack.removeLast();

    final historyFile = entry.historyFile;
    if (historyFile != null && historyFile.existsSync() && entry.commandIds.isNotEmpty) {
      final lines = LineSplitter.split(historyFile.readAsStringSync())
          .where((line) => line.trim().isNotEmpty && !entry.commandIds.contains(jsonDecode(line)['id']))
          .map((line) => '$line\n');
      _writeAtomically(historyFile, lines.join());
    }
    return entry.action;
  }

  File? _historyFile(McpProject project) => historyTag.isEmpty
      ? null
      : File(path.join(
          project.resolvePath(project.model.settings.historyPath ?? Config.newHistoryListDefaultName),
          '$historyTag.${Config.historyFileExtension}',
        ));

  void _appendHistory(McpProject project) {
    final file = _historyFile(project);
    if (file == null || project._history.isEmpty) //
      return;
    file.parent.createSync(recursive: true);
    final lines = project._history.map((e) => '${Config.streamJsonOptions.convert({
              ...e.json,
              'time': DateTime.now().toUtc().toIso8601String(),
              'user': user,
            })}\n');
    file.writeAsStringSync(lines.join(), mode: FileMode.append, flush: true);
  }

  static void _writeAtomically(File file, String content) {
    final temp = File('${file.path}.$pid.tmp');
    try {
      temp.writeAsStringSync(content, flush: true);
      temp.renameSync(file.path);
    } catch (_) {
      if (temp.existsSync()) //
        temp.deleteSync();
      rethrow;
    }
  }
}

/// A project loaded for a single operation.
class McpProject {
  final File file;
  DbModel model;
  String? _content;
  final _history = <({String id, Map<String, dynamic> json})>[];

  McpProject._(this.file, this._content, this.model);

  /// The content of the file the project was loaded from. Null if the project is not saved yet.
  String? get content => _content;

  String resolvePath(String value) => path.normalize(path.join(file.parent.path, value));

  String get outputFolder => resolvePath(model.settings.outputPath ?? Config.newOutputListDefaultName);

  /// Executes a command the same way the application does.
  ///
  /// [structural] has to be set for the commands that add or convert columns: such commands reuse the same value object in many rows,
  /// so the model has to be rebuilt before the next command.
  void execute(BaseDbCmd command, {bool structural = false}) {
    final previousProjectFile = ProjectContext.projectFile;
    ProjectContext.projectFile = file;
    try {
      final result = command.execute(model);
      if (!result.success) //
        throw McpError(result.error!.split('.\nclasstack:').first);
    } finally {
      ProjectContext.projectFile = previousProjectFile;
    }

    final entry = HistoryItemDataEntry.values(id: command.id, command: command, time: DateTime.now().toUtc(), user: '');
    // encode right away, because the following commands may modify the objects this command holds
    _history.add((id: command.id, json: jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>));

    if (structural) //
      model = DbModel.fromJson(jsonDecode(jsonEncode(model.toJson())));
  }

  List<DbModelProblem> computeModelProblems() => computeProblems(jsonEncode(model.toJson()));

  ClassMetaEntity getClass(String id) {
    final result = model.cache.getClass(id);
    if (result is ClassMetaEntity) //
      return result;
    throw McpError('Class "$id" does not exist. Classes: ${_ids(model.cache.allClasses.map((e) => e.id))}');
  }

  ClassMetaEntityEnum getEnum(String id) {
    final result = model.cache.getClass(id);
    if (result is ClassMetaEntityEnum) //
      return result;
    throw McpError('Enum "$id" does not exist. Enums: ${_ids(model.cache.allEnums.map((e) => e.id))}');
  }

  TableMetaEntity getTable(String id) {
    final result = model.cache.getTable(id);
    if (result is TableMetaEntity) //
      return result;
    throw McpError('Table "$id" does not exist. Tables: ${_ids(model.cache.allDataTables.map((e) => e.id))}');
  }

  List<ClassMetaFieldDescription> getTableFields(TableMetaEntity table) {
    if (table.classId.isEmpty) //
      throw McpError('Table "${table.id}" does not have a class. Use update_table to set it');
    return model.cache.getAllFieldsByClassId(table.classId)!;
  }

  static String _ids(Iterable<String> ids) => ids.isEmpty ? 'none' : ids.join(', ');
}

class _UndoEntry {
  final String action;
  final String? before;
  final String after;
  final Set<String> commandIds;
  final File? historyFile;

  _UndoEntry({
    required this.action,
    required this.before,
    required this.after,
    required this.commandIds,
    required this.historyFile,
  });
}

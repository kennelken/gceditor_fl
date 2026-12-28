import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:gceditor/consts/config.dart';
import 'package:gceditor/mcp/mcp_project.dart';
import 'package:gceditor/mcp/mcp_server.dart';
import 'package:gceditor/model/log_level.dart';

/// Stdio MCP server. Must not import anything that depends on Flutter, otherwise it can not be compiled by `dart compile exe`.
void main(List<String> args) {
  final parser = ArgParser()
    ..addOption('user', defaultsTo: 'mcp', help: 'user name to write to the history and to the generated files')
    ..addOption('history_tag', defaultsTo: Config.newHistoryDefaultTag, help: 'file name to save commands history to. Empty value disables the history')
    ..addFlag('version', negatable: false, help: 'print the version')
    ..addFlag('help', abbr: 'h', negatable: false, help: 'show a list of arguments');

  final ArgResults options;
  try {
    options = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln('${e.message}\n${parser.usage}');
    exitCode = 64;
    return;
  }

  if (options['help'] == true) {
    print('gceditor MCP server (stdio)\n\n${parser.usage}');
    return;
  }
  if (options['version'] == true) {
    print(GceditorMcpServer.version);
    return;
  }

  // stdout belongs to the protocol, so nothing else is allowed to write there
  AppLog.handler = (level, message) => stderr.writeln('${level.name}: $message');
  runZoned(
    () => GceditorMcpServer(
      stdioChannel(input: stdin, output: stdout),
      storage: McpProjectStorage(user: options['user'] as String, historyTag: options['history_tag'] as String),
    ),
    zoneSpecification: ZoneSpecification(print: (_, __, ___, line) => stderr.writeln(line)),
  );
}

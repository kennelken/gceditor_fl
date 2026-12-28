import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/consts/config.dart';
import 'package:gceditor/mcp/mcp_project.dart';
import 'package:gceditor/mcp/mcp_server.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db_network/history_item_data_entry.dart';
import 'package:gceditor/model/project_context.dart';
import 'package:stream_channel/stream_channel.dart';

void main() {
  late Directory folder;
  late String projectPath;
  late MCPClient client;
  late ServerConnection connection;

  setUp(() async {
    folder = Directory(Directory.systemTemp.createTempSync('gceditor_mcp_test').resolveSymbolicLinksSync());
    projectPath = '${folder.path}/project.json';

    final channel = StreamChannelController<String>();
    GceditorMcpServer(channel.foreign, storage: McpProjectStorage(user: 'tester', historyTag: 'main'));
    client = MCPClient(Implementation(name: 'test', version: '1'));
    connection = client.connectServer(channel.local);
    await connection.initialize(InitializeRequest(
      protocolVersion: ProtocolVersion.latestSupported,
      capabilities: client.capabilities,
      clientInfo: client.implementation,
    ));
    connection.notifyInitialized();
  });

  tearDown(() async {
    await client.shutdown();
    folder.deleteSync(recursive: true);
  });

  Future<CallToolResult> callRaw(String tool, Map<String, Object?> args) =>
      connection.callTool(CallToolRequest(name: tool, arguments: {if (tool != 'get_guide') 'project_path': projectPath, ...args}));

  String textOf(CallToolResult result) => (result.content.single as TextContent).text;

  Future<dynamic> call(String tool, [Map<String, Object?> args = const {}]) async {
    final result = await callRaw(tool, args);
    expect(result.isError ?? false, isFalse, reason: '$tool: ${textOf(result)}');
    return jsonDecode(textOf(result));
  }

  Future<String> callFailing(String tool, Map<String, Object?> args) async {
    final before = File(projectPath).existsSync() ? File(projectPath).readAsStringSync() : null;
    final result = await callRaw(tool, args);
    expect(result.isError, isTrue, reason: '$tool should fail: ${textOf(result)}');
    expect(File(projectPath).existsSync() ? File(projectPath).readAsStringSync() : null, before, reason: 'a failed call must not modify the project');
    return textOf(result);
  }

  Future<Map<String, dynamic>> rowValues(String tableId, String rowId) async =>
      (await call('get_rows', {
        'table_id': tableId,
        'row_ids': [rowId]
      }))['rows'][0]['values'];

  Future<void> createRpgProject() async {
    await call('create_project', {
      'output_path': 'gen',
      'generators': [
        for (final type in ['json', 'csharp', 'java']) {'type': type}
      ],
    });
    await call('create_enum', {
      'id': 'Stat',
      'values': [
        {'id': 'Hp'},
        {'id': 'Attack', 'description': 'damage'}
      ]
    });
    await call('create_class', {
      'id': 'Drop',
      'class_type': 'valueType',
      'fields': [
        {'id': 'chance', 'type': 'float', 'default': 0.5},
        {'id': 'stat', 'type': 'Stat', 'default': 'Hp'},
      ]
    });
    await call('create_class', {
      'id': 'INamed',
      'class_type': 'interface',
      'fields': [
        {'id': 'title', 'type': 'string', 'default': 'none'}
      ]
    });
    await call('create_class', {
      'id': 'Item',
      'interfaces': ['INamed'],
      'fields': [
        {'id': 'price', 'type': 'int', 'default': 5},
        {'id': 'next', 'type': 'reference<Item>'},
      ]
    });
    await call('create_class', {
      'id': 'Weapon',
      'parent': 'Item',
      'fields': [
        {
          'id': 'stats',
          'type': 'dictionary<Stat,float>',
          'default': {'Hp': 1.5}
        },
        {'id': 'drops', 'type': 'listInline<Drop>'},
        {
          'id': 'tags',
          'type': 'list<string>',
          'default': ['a', 'b']
        },
      ]
    });
    await call('create_table', {
      'id': 'Items',
      'class_id': 'Item',
      'rows': [
        {
          'id': 'Potion',
          'values': {'price': 3}
        }
      ]
    });
    await call('create_table', {
      'id': 'Weapons',
      'class_id': 'Weapon',
      'rows': [
        {
          'id': 'Sword',
          'values': {
            'price': 100,
            'next': 'Potion',
            'stats': {'Attack': 10},
            'drops': [
              {'chance': 0.1},
              {'stat': 'Attack'}
            ]
          }
        },
        {'id': 'Bow'}
      ]
    });
  }

  test('Every tool has a description and a valid schema, the guide covers all topics', () async {
    final tools = (await connection.listTools(ListToolsRequest())).tools;
    expect(tools.length, 25);
    for (final tool in tools) {
      expect(tool.description, isNotEmpty);
      expect(tool.inputSchema.required ?? [], everyElement(isIn(tool.inputSchema.properties!.keys)), reason: tool.name);
    }
    final guide = textOf(await callRaw('get_guide', {}));
    for (final header in ['# gceditor overview', '# Field types', '# Building a project', '# Generators', '# Enums filled from files']) //
      expect(guide, contains(header));
  });

  test('A project can be created from scratch, filled and exported', () async {
    await createRpgProject();

    expect(await rowValues('Weapons', 'Sword'), {
      'title': 'none',
      'price': 100,
      'next': 'Potion',
      'stats': {'Attack': 10},
      'drops': [
        {'chance': 0.1, 'stat': 'Hp'},
        {'chance': 0.5, 'stat': 'Attack'}
      ],
      'tags': ['a', 'b'],
    });

    final result = await call('run_generators');
    expect(result['generators'].map((e) => e['status']), everyElement('created'));
    final json = jsonDecode(File('${folder.path}/gen/ModelRoot.json').readAsStringSync());
    expect(json['generationUser'], 'tester');
    expect(json['tables']['Weapons'][0]['price'], 100);
    expect(File('${folder.path}/gen/ModelRoot.cs').readAsStringSync(), contains('class ModelWeapon'));
    expect(File('${folder.path}/gen/ModelRoot.java').readAsStringSync(), contains('class ModelWeapon'));

    expect((await call('run_generators'))['generators'].map((e) => e['status']), everyElement('unchanged'));
    expect(ProjectContext.projectFile, isNull);
  });

  test('Values of all types survive a round trip', () async {
    await call('create_project');
    final cases = <String, List<(Object?, Object?)>>{
      'bool': [(true, true), (0, false)],
      'int': [(-5, -5), (3.0, 3), ('7', 7)],
      'long': [(9007199254740991, 9007199254740991)],
      'float': [(1.25, 1.25), (2, 2)],
      'double': [(1e100, 1e100)],
      'string': [('a "quoted" \n', 'a "quoted" \n')],
      'text': [('multi\nline', 'multi\nline')],
      'date': [('2026.01.02 03:04', '2026.01.02 03:04')],
      'duration': [('1d 2h 3m 4s 5ms', '1d 2h 3m 4s 5ms')],
      'color': [('#FF0000', '#FFFF0000'), ('#0080FF00', '#0080FF00'), (0xFF00FF00, '#FF00FF00')],
      'vector2': [
        ({'x': 1.5, 'y': 2.5}, 'x:1.5 y:2.5')
      ],
      'vector2Int': [('x:1 y:-2', 'x:1 y:-2')],
      'vector3': [('x:1.5 y:2.5 z:3.5', 'x:1.5 y:2.5 z:3.5')],
      'vector3Int': [('x:1 y:2 z:3', 'x:1 y:2 z:3')],
      'vector4': [('x:1.5 y:2.5 z:3.5 w:4.5', 'x:1.5 y:2.5 z:3.5 w:4.5')],
      'vector4Int': [('x:1 y:2 z:3 w:4', 'x:1 y:2 z:3 w:4')],
      'rectangle': [
        ({'x': 0.5, 'y': 0.5, 'w': 10.5, 'h': 5.5}, 'x:0.5 y:0.5 w:10.5 h:5.5')
      ],
      'rectangleInt': [('x:0 y:0 w:10 h:5', 'x:0 y:0 w:10 h:5')],
      'set<int>': [
        ([1, 2], [1, 2])
      ],
      'list<color>': [
        (['#112233'], ['#FF112233'])
      ],
      'dictionary<string,bool>': [
        ({'a': true, 'b': false}, {'a': true, 'b': false})
      ],
      'dictionary<int,string>': [
        ({'1': 'one'}, {'1': 'one'})
      ],
    };

    var index = 0;
    for (final MapEntry(key: type, value: values) in cases.entries) {
      final id = 'Case${index++}';
      // the same value is used as a default to check that it is stored correctly too
      await call('create_class', {
        'id': id,
        'fields': [
          {'id': 'value', 'type': type, 'default': values.first.$1}
        ]
      });
      await call('create_table', {
        'id': '${id}Table',
        'class_id': id,
        'rows': [
          {'id': '${id}Default'},
          for (var i = 0; i < values.length; i++)
            {
              'id': '${id}Row$i',
              'values': {'value': values[i].$1}
            }
        ]
      });
      final rows = (await call('get_rows', {'table_id': '${id}Table'}))['rows'] as List;
      expect(rows.map((e) => e['values']['value']), [values.first.$2, ...values.map((e) => e.$2)], reason: type);
    }
    expect((await call('validate_project'))['errors'], 0);
  });

  test('Existing data survives schema changes', () async {
    await createRpgProject();

    await call('add_fields', {
      'class_id': 'Drop',
      'index': 0,
      'fields': [
        {'id': 'amount', 'type': 'int', 'default': 7}
      ]
    });
    await call('add_fields', {
      'class_id': 'Item',
      'index': 1,
      'fields': [
        {'id': 'weight', 'type': 'double', 'default': 1.5}
      ]
    });
    await call('update_field', {'class_id': 'Item', 'id': 'price', 'new_id': 'cost', 'type': 'string', 'index': 1});
    // "Item" itself and its subclass have tables with a different number of columns
    await call('create_class', {
      'id': 'Entity',
      'fields': [
        {'id': 'level', 'type': 'int', 'default': 1}
      ]
    });
    await call('update_class', {'id': 'Item', 'parent': 'Entity'});
    await call('update_rows', {
      'table_id': 'Items',
      'rows': [
        {'id': 'Potion', 'new_id': 'Elixir'}
      ]
    });
    await call('update_enum', {
      'id': 'Stat',
      'update_values': [
        {'id': 'Attack', 'new_id': 'Damage'}
      ]
    });
    await call('edit_entity', {'id': 'Drop', 'new_id': 'Loot'});

    expect(await rowValues('Weapons', 'Sword'), {
      'level': 1,
      'title': 'none',
      'weight': 1.5,
      'cost': '100',
      'next': 'Elixir',
      'stats': {'Damage': 10},
      'drops': [
        {'amount': 7, 'chance': 0.1, 'stat': 'Hp'},
        {'amount': 7, 'chance': 0.5, 'stat': 'Damage'}
      ],
      'tags': ['a', 'b'],
    });
    expect((await call('validate_project'))['errors'], 0);

    // a new default must not reset the existing listInline cells
    await call('update_field', {
      'class_id': 'Weapon',
      'id': 'drops',
      'default': [
        {'amount': 1}
      ]
    });
    expect((await rowValues('Weapons', 'Sword'))['drops'], hasLength(2));

    await call('update_class', {'id': 'Weapon', 'parent': ''});
    expect((await rowValues('Weapons', 'Sword')).keys, ['stats', 'drops', 'tags']);
  });

  test('Invalid calls are rejected and nothing is saved', () async {
    await createRpgProject();

    Map<String, Object?> rows(List<Object?> rows) => {'table_id': 'Items', 'rows': rows};
    Map<String, Object?> field(String classId, String type) => {
          'class_id': classId,
          'fields': [
            {'id': 'extra', 'type': type}
          ]
        };

    final cases = <(String, Map<String, Object?>, String)>[
      ('create_project', {}, 'already exists'),
      ('add_rows', rows([{'id': 'Valid'}, {'id': 'Broken', 'values': {'price': 'abc'}}]), 'Row "Broken", price: "abc" is not a valid value of type "int"'),
      ('add_rows', rows([{'id': 'Sword'}]), 'already exists in table "Weapons"'),
      ('add_rows', rows([{'id': '1x'}]), 'is invalid'),
      ('add_rows', rows([{'values': {'cost': 1}}]), 'Available fields: title, price, next'),
      ('add_rows', rows([{'valuez': {}}]), 'valuez'),
      ('add_rows', {'table_id': 'Nope', 'rows': [{}]}, 'Tables: Items, Weapons'),
      ('add_fields', field('Item', 'Unknown'), 'neither a built-in type nor an existing class'),
      ('add_fields', field('Item', 'list<list<int>>'), 'can not be nested'),
      ('add_fields', field('Item', 'listInline<Weapon>'), 'can not be used in listInline'),
      ('add_fields', field('Drop', 'list<int>'), 'can not have a complex type'),
      ('add_fields', {'class_id': 'Item', 'fields': [{'id': 'tags', 'type': 'int'}]}, 'already exists in class "Weapon"'),
      ('update_class', {'id': 'Item', 'parent': 'Item'}, 'parent of itself'),
      ('update_class', {'id': 'Item', 'parent': 'Weapon'}, 'child'),
      ('update_field', {'class_id': 'Weapon', 'id': 'price', 'description': ''}, 'declared in "Item"'),
      ('delete_entities', {'ids': ['Item']}, 'Item'),
      ('create_table', {'id': 'Named', 'class_id': 'INamed'}, 'interface'),
      ('update_settings', {'generators': [{'type': 'json', 'prefix': 'A'}]}, 'does not support prefix'),
    ];
    for (final (tool, args, message) in cases) //
      expect(await callFailing(tool, args), contains(message), reason: tool);

    // all the conflicts are reported at once together with a suggestion
    final conflicts = await callFailing('add_rows', rows([{'id': 'Sword'}, {'id': 'Bow'}, {'id': 'Fresh'}, {'id': 'Fresh'}, {'id': '1'}]));
    expect(
      conflicts,
      allOf([
        startsWith('4 row id(s)'),
        contains('"Sword" already exists in table "Weapons"'),
        contains('"Bow" already exists in table "Weapons"'),
        contains('"Fresh" is repeated'),
        contains('"1" is invalid'),
        contains('"Item_Sword"'),
      ]),
    );

    // a parent of another class can not be deleted even if nothing else uses it
    await call('create_class', {'id': 'Base'});
    await call('create_class', {'id': 'Derived', 'parent': 'Base'});
    expect(await callFailing('delete_entities', {'ids': ['Base']}), contains('parent of class "Derived"'));
    await call('delete_entities', {'ids': ['Base', 'Derived']});
  });

  test('Generators do not run while the project has errors', () async {
    await createRpgProject();
    final result = await call('delete_rows', {'table_id': 'Items', 'row_ids': ['Potion']});
    expect(result['new_problems'].single, containsPair('row_id', 'Sword'));

    expect(await callFailing('run_generators', {}), contains('invalidReference'));
    expect(Directory('${folder.path}/gen').existsSync(), isFalse);
    await call('run_generators', {'ignore_errors': true, 'types': ['json']});
    expect(Directory('${folder.path}/gen').listSync(), hasLength(1));
  });

  test('History reproduces the project in the application, undo removes the reverted commands from it', () async {
    await call('create_project');
    final initialJson = File(projectPath).readAsStringSync();

    await call('create_enum', {'id': 'Kind', 'values': [{'id': 'Aa'}, {'id': 'Bb'}]});
    await call('create_class', {'id': 'Base', 'fields': [{'id': 'kind', 'type': 'Kind', 'default': 'Aa'}]});
    await call('create_class', {'id': 'Item', 'fields': [{'id': 'next', 'type': 'Item'}]});
    await call('create_table', {'id': 'Items', 'class_id': 'Item', 'rows': [{'id': 'First'}, {'id': 'Second', 'values': {'next': 'First'}}]});
    await call('update_class', {'id': 'Item', 'parent': 'Base'});
    await call('create_group', {'id': 'Folder', 'kind': 'classes'});
    await call('edit_entity', {'id': 'Item', 'new_id': 'Thing', 'group': 'Folder'});
    final jsonBeforeUndo = File(projectPath).readAsStringSync();
    await call('update_rows', {'table_id': 'Items', 'rows': [{'id': 'First', 'new_id': 'Renamed', 'index': 1}]});
    expect((await call('undo'))['reverted'], 'update_rows');
    expect(File(projectPath).readAsStringSync(), jsonBeforeUndo);

    final model = DbModel.fromJson(jsonDecode(initialJson));
    final entries = LineSplitter.split(File('${folder.path}/history/main.hf').readAsStringSync()).map((e) => HistoryItemDataEntry.fromJson(jsonDecode(e)));
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final result = entry.command.execute(model);
      expect(result.success, isTrue, reason: '${entry.command.$type}: ${result.error}');
    }
    expect(Config.fileJsonOptions.convert(model.toJson()), jsonBeforeUndo);
  });

  test('Undo does not overwrite the changes made by others', () async {
    await createRpgProject();
    await call('add_rows', {'table_id': 'Items', 'rows': [{'id': 'Extra'}]});
    final json = jsonDecode(File(projectPath).readAsStringSync());
    json['settings']['timeZone'] = 3.0;
    File(projectPath).writeAsStringSync(jsonEncode(json));

    expect(await callFailing('undo', {}), contains('changed by another process'));
    expect((await call('get_project'))['settings']['time_zone'], 3.0);
  });

  test('Parallel calls do not lose changes', () async {
    await createRpgProject();
    await Future.wait([
      for (var i = 0; i < 10; i++)
        call('add_rows', {'table_id': 'Items', 'rows': [{'id': 'Parallel$i'}]})
    ]);
    expect((await call('get_rows', {'table_id': 'Items', 'limit': 1})), allOf(containsPair('total', 11), containsPair('next_offset', 1)));
  });

  test('Enums can be filled from files and are refreshed by generators', () async {
    File('${folder.path}/Assets/Sword.prefab').createSync(recursive: true);
    await call('create_project');
    final result = await call('create_enum', {
      'id': 'Prefab',
      'from_files': {'path_regex': r'Assets/(.*)\.prefab', 'name_template': r'$1', 'path_template': r'$0'}
    });
    expect(result['values_count'], 2);

    File('${folder.path}/Assets/Bow.prefab').createSync();
    await call('run_generators');
    final json = jsonDecode(File('${folder.path}/output/ModelRoot.json').readAsStringSync());
    expect(json['pathByEnum']['Prefab'], {'Undefined': '', 'Bow': 'Assets/Bow.prefab', 'Sword': 'Assets/Sword.prefab'});
  });

  test('The server does not depend on Flutter, so it can be compiled to a standalone executable', () {
    final visited = <String>{};
    void visit(String filePath) {
      if (!visited.add(filePath)) //
        return;
      final source = File(filePath).readAsStringSync();
      for (final match in RegExp(r"^(?:import|export) '([^']+)'", multiLine: true).allMatches(source)) {
        final uri = match.group(1)!;
        expect(uri == 'dart:ui' || uri.contains('flutter'), isFalse, reason: '$filePath imports $uri');
        if (uri.startsWith('package:gceditor/')) {
          visit(uri.replaceFirst('package:gceditor/', 'lib/'));
        } else if (!uri.contains(':')) {
          visit(File(filePath).parent.uri.resolve(uri).toFilePath());
        }
      }
    }

    visit('bin/gceditor_mcp.dart');
    expect(visited.length, greaterThan(50));
  });
}

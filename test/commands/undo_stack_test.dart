import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/client/client_app.dart';
import 'package:gceditor/consts/config.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db_cmd/base_db_cmd.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_copypaste.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_cell_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_table_row_id.dart';
import 'package:gceditor/model/db_network/authentication_data.dart';
import 'package:gceditor/model/model_root.dart';
import 'package:gceditor/model/state/app_state.dart';
import 'package:gceditor/model/state/auth_list_state.dart';
import 'package:gceditor/model/state/client_state.dart';
import 'package:gceditor/model/state/server_state.dart';
import 'package:gceditor/server/server_app.dart';
import 'package:gceditor/utils/utils.dart';

import 'command_test_utils.dart';

/// Undo and redo the way a user does it: through the client, the network, and the server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory folder;
  late File projectFile;

  DbModel serverModel() => providerContainer.read(serverStateProvider).state.model;
  ClientOwnCommandsStateNotifier history() => providerContainer.read(clientOwnCommandsStateProvider);

  /// Waits until both sides have the expected state.
  Future<void> expectState(String expected, String reason) async {
    final watch = Stopwatch()..start();
    await Utils.waitWhile(
      () => watch.elapsedMilliseconds < 3000 && (toNormalizedText(clientModel) != expected || toNormalizedText(serverModel()) != expected),
      const Duration(milliseconds: 5),
    );
    expectSameText(toNormalizedText(serverModel()), expected, '$reason: wrong server state');
    expectSameText(toNormalizedText(clientModel), expected, '$reason: wrong client state');
    expect(toText(clientModel), toText(serverModel()), reason: '$reason: client and server are different');
    checkIntegrity(serverModel(), reason: reason);
  }

  /// Executes the command and returns the new state.
  Future<String> execute(BaseDbCmd command) async {
    final expected = DbModel.fromJson(jsonDecode(toText(serverModel())));
    expect(transfer(command).execute(expected).success, isTrue);
    expect(history().addCommand(command), isTrue);
    final result = toNormalizedText(expected);
    await expectState(result, command.$type!.name);
    return result;
  }

  setUpAll(() async {
    HttpOverrides.global = null; // the test binding blocks real connections
    folder = Directory.systemTemp.createTempSync('gceditor_undo_stack_test');
    projectFile = File('${folder.path}/project.json');
    final model = buildModel()..settings.saveDelay = 0;
    projectFile.writeAsStringSync(Config.fileJsonOptions.convert(model.toJson()));

    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();

    final appState = providerContainer.read(appStateProvider).state;
    appState.projectFile = projectFile;
    final authData = AuthenticationData.values(login: 'admin', secret: 'admin12345678', password: 'admin12345678');

    final server = ServerApp(port: port, projectFile: projectFile);
    expect(await server.init(), isNull);
    await providerContainer.read(authListStateProvider).registerNewLogin(authData.login, authData.secret);

    history(); // is created before the model is received, the same way as in the application
    final client = ClientApp(ipAddress: 'localhost', port: port, authData: authData);
    expect(await client.init(), isNull);
    appState.clientApp = client;
  });

  tearDownAll(() async {
    await Future<void>.delayed(const Duration(milliseconds: 500)); // let the server finish saving
    folder.deleteSync(recursive: true);
  });

  test('several steps back and forth, a new command drops the redo steps', () async {
    final states = [toNormalizedText(serverModel())];
    states.add(await execute(DbCmdAddClassField.values(entityId: 'Item', index: 0, field: field('extra', ClassFieldType.int, defaultValue: '5'))));
    states.add(await execute(DbCmdEditClassField.values(entityId: 'Item', fieldId: 'prices', newType: typeOf(ClassFieldType.int), newDefaultValue: '')));
    states.add(await execute(DbCmdEditTableRowId.values(tableId: 'Items', oldId: 'Potion', newId: 'Elixir')));
    states.add(await execute(
        DbCmdCopyPaste.values(fromTableId: 'Weapons', toTableId: 'Items', fromIndices: [0], toIndices: [1], cut: true, replace: true).prepareCommand(clientModel)));

    for (var i = states.length - 2; i >= 0; i--) {
      history().undo();
      await expectState(states[i], 'undo to $i');
    }
    expect(history().state.nextUndoCommand, isNull);
    history().undo(); // nothing to undo
    await expectState(states[0], 'undo at the beginning');

    for (var i = 1; i < states.length; i++) {
      history().redo();
      await expectState(states[i], 'redo to $i');
    }
    expect(history().state.nextRedoCommand, isNull);
    history().redo(); // nothing to redo
    await expectState(states.last, 'redo at the end');

    history().undo();
    history().undo();
    await expectState(states[2], 'two undo in a row');
    await execute(DbCmdEditTableCellValue.values(tableId: 'Others', fieldId: 'note', rowId: 'OtherA', value: simple('new branch')));
    expect(history().state.nextRedoCommand, isNull);
    history().undo();
    history().undo();
    history().undo();
    await expectState(states[0], 'undo of the new branch');
  });

  test('an invalid command does not get into the history', () async {
    final before = toNormalizedText(serverModel());
    final undoCommand = history().state.nextUndoCommand;
    final isAdded =
        history().addCommand(DbCmdEditTableCellValue.values(tableId: 'Others', fieldId: 'note', rowId: 'missing', value: simple('text')));
    expect(isAdded, isFalse);
    expect(history().state.nextUndoCommand, undoCommand);
    await expectState(before, 'invalid command');
  });

  test('the history is limited, the oldest commands are dropped', () async {
    const count = Config.dbCmdBufferLength + 5;
    final states = <String>[];
    for (var i = 0; i < count; i++) //
      states.add(await execute(DbCmdEditTableCellValue.values(tableId: 'Others', fieldId: 'note', rowId: 'OtherB', value: simple('text $i'))));

    var undoCount = 0;
    while (history().state.nextUndoCommand != null) {
      history().undo();
      undoCount++;
    }
    expect(undoCount, Config.dbCmdBufferLength);
    await expectState(states[count - Config.dbCmdBufferLength - 1], 'undo of everything');
    while (history().state.nextRedoCommand != null) //
      history().redo();
    await expectState(states.last, 'redo of everything');
  });

  test('the project file contains the last state', () async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final saved = DbModel.fromJson(jsonDecode(projectFile.readAsStringSync()));
    expectSameText(toText(saved), toText(serverModel()), 'saved file');
  });
}

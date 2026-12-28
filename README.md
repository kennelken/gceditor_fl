# gceditor
<img src="https://kennelken.github.io/Icon-192.png" width="120">

----
<b>gceditor</b> is a client/server application for creating a persistent data of an application (config/model).
It can generate <b>json, java, c#</b> files for the model which makes it very useful for c#-based applications/games.

The application is written in dart (flutter) and contains both the backend and frontend logic. The client is available as a native desktop application and a web application.

It does not require to setup any complex environment because it stores data in json files so it should fit small and medium projects.

## Main Screen
<center><img src="https://kennelken.github.io/gceditor_overview.png" width="700"></center>

## Features
* <b>Json</b>, <b>C#</b>, <b>Java</b> generators produce files that can be imported and parsed in c# environment as simple as
```
	var config = ModelRoot.Parse(<json file content as string>);
```
* All vital data types are supported, including <b>simple types</b>, <b>reference types</b>, <b>enums</b>, <b>lists</b>, <b>sets</b>, <b>dictionaries</b>
* A lot of useful helpers: <b>Find</b> with advanced settings, <b>pin</b> items, <b>problems</b> view.
* Possibility to <b>undo</b> any action.
* All generated classes are <b>partial</b>. They can be expanded if needed.
* <b>Classes</b> support inheritance.
* Clients establish <b>socket</b> connection with the server which guarantees high responsiveness of a client to the changes made by  other clients.
* Shortcuts for <b>git</b> commit and push for saving the progress.
* <b>History</b> of made changes that can be used to reproduce the changes in other branches.
* Possibility to run the application in <b>standalone</b> mode - perfect for solo developers.
* <b>Copy/paste</b> data rows, including interacting with external spreadsheets applications via Clipboard.
* Available as both standalone application and web application (client mode only)
* Config files created by <b>gceditor</b> are ready to use with <b>Unity</b>.
* <b>Git-friendly</b> generated Json, c#, Java files
* Full set of <b>cli arguments</b>
* <b>Client</b> application is available for <b>Windows</b>, <b>Linux</b>, <b>macOS</b>, <b>Web</b>
* <b>Server</b> mode is available for <b>Windows</b>, <b>Linux</b>, <b>macOS</b>
* <b>MCP server</b> that allows AI agents to create, modify and export projects. See [MCP server](#mcp-server-for-ai-agents)

## Screenshots

<details>
	<summary>Data types (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_datatypes.png" width="700">
</details>

<details>
	<summary>Find (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_find.png" width="700">
</details>

<details>
	<summary>Pin items (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_pin.png" width="700">
</details>

<details>
	<summary>Problems (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_problems.png" width="700">
</details>

<details>
	<summary>References (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_reference.png" width="700">
</details>

<details>
	<summary>Settings (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_settings.png" width="700">
</details>

<details>
	<summary>History (click to expand)</summary>
	<img src="https://kennelken.github.io/gceditor_history.png" width="700">
</details>

# Usage
## Binaries from the Releases section
Latest binaries are available in the Releases section here https://github.com/kennelken/gceditor_fl/releases
## From the source code
To build the application from the source code you need:
* Install flutter from https://docs.flutter.dev/get-started/install
* Build the project with the following commands from the corresponding OS:
```
	// windows
	flutter config --enable-windows-desktop
	flutter build windows --release

	// linux
	sudo apt install clang libgtk-3-dev ninja-build -y
	flutter config --enable-linux-desktop
	flutter build linux --release

	// macos
	flutter config --enable-macos-desktop
	flutter build macos --release

	// any OS
	flutter build web --release
```

# MCP server for AI agents
`gceditor_mcp` is a standalone [MCP](https://modelcontextprotocol.io) server (stdio). It works directly with project files and does not need a running application or a display.
It executes the same commands, validation and generators as the application, so everything an agent does is written to the history and can be opened in the application afterwards.

Build it:
```
	flutter pub get
	mkdir -p mcp_bin
	dart compile exe bin/gceditor_mcp.dart -o mcp_bin/gceditor_mcp
```
The result is a native executable for the current OS (add the `.exe` extension on Windows). The `mcp_bin` folder is ignored by git.

The default path of the compiled server is `mcp_bin/gceditor_mcp` in the root of this repository.

Register it in Claude Code for all your projects (run from the root of this repository):
```
	claude mcp add gceditor --scope user -- "$PWD/mcp_bin/gceditor_mcp"
```
Without `--scope user` it is registered only for the folder the command is run from. Check the connection with `claude mcp list`, remove the server with `claude mcp remove gceditor`.

Other MCP clients are usually configured with json. The path must be absolute:
```
	{
		"mcpServers": {
			"gceditor": { "command": "/absolute/path/to/gceditor_fl/mcp_bin/gceditor_mcp", "args": [] }
		}
	}
```
Restart the client session after registering or rebuilding the server.

Arguments: `--user` is the name written to the history and to the generated files ("mcp" by default), `--history_tag` is the history file name ("main" by default, `--history_tag=` disables the history).

| Purpose | Tools |
|---|---|
| Learn and inspect | `get_guide`, `get_project`, `get_classes`, `get_rows`, `search`, `validate_project` |
| Project | `create_project`, `update_settings`, `run_generators`, `undo` |
| Classes and enums | `create_class`, `update_class`, `add_fields`, `update_field`, `delete_fields`, `create_enum`, `update_enum` |
| Tables and rows | `create_table`, `update_table`, `add_rows`, `update_rows`, `delete_rows` |
| Tree | `create_group`, `edit_entity`, `delete_entities` |

* Every modification is atomic: if any part of a call is invalid, nothing is saved. The response lists the problems introduced by the change.
* `run_generators` refuses to export a project with errors unless `ignore_errors` is set.
* <b>Do not modify a project while it is open in the application.</b> The application reads the file only when the project is opened and overwrites it on the next change.

The code reachable from `bin/gceditor_mcp.dart` must not import Flutter, otherwise the server can not be compiled. It is verified by `test/mcp_server_test.dart`.

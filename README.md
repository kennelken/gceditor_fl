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
`gceditor_mcp` is a standalone [MCP](https://modelcontextprotocol.io) server (stdio). It allows AI agents to create, inspect, modify, validate and export gceditor projects.
It works directly with project files and does not need a running application, a display or an installed Flutter.
It executes the same commands, validation and generators as the application, so everything an agent does is written to the history and can be opened in the application afterwards.

## Install
### Download
Download `gceditor_<os>_<version>.zip` from the [Releases](https://github.com/kennelken/gceditor_fl/releases) section and unpack it to a permanent location. The archive contains both the application and the MCP server, which is the single executable `gceditor_mcp` (`gceditor_mcp.exe` on Windows) in the `gceditor` folder of the archive.

The macOS build is for Apple Silicon only and is not signed. If macOS blocks it, run `xattr -d com.apple.quarantine gceditor_mcp`. On an Intel Mac build it from the source code.
### Build from the source code
Run from the root of this repository (requires Flutter):
```
	flutter pub get
	mkdir -p mcp_bin
	dart compile exe bin/gceditor_mcp.dart -o mcp_bin/gceditor_mcp
```
The default path of the result is `mcp_bin/gceditor_mcp`, the folder is ignored by git. It is a native executable for the current OS. On Windows use `mkdir mcp_bin` and add the `.exe` extension.

## Register
The server is started by the MCP client, there is no need to run it manually. The path must be absolute.

Claude Code, for all your projects:
```
	claude mcp add gceditor --scope user -- /absolute/path/to/gceditor_mcp
```
If you have built it from the source code, the path is `"$PWD/mcp_bin/gceditor_mcp"` when the command is run from the root of this repository.
Without `--scope user` it is registered only for the folder the command is run from. Check the connection with `claude mcp list`, remove the server with `claude mcp remove gceditor`.

Other MCP clients are usually configured with json:
```
	{
		"mcpServers": {
			"gceditor": { "command": "/absolute/path/to/gceditor_mcp", "args": [] }
		}
	}
```
Restart the client session after registering, updating or rebuilding the server.

Optional arguments:

| Argument | Default | Description |
|---|---|---|
| `--user` | `mcp` | name written to the history and to the generated files |
| `--history_tag` | `main` | name of the history file, `--history_tag=` disables the history |
| `--version`, `--help` | | print the information and exit |

## Use
Ask the agent in plain language, for example:
* "Use gceditor to create an RPG config in ~/rpg/project.json with items, weapons and enemies, then generate json and C#."
* "Use gceditor to look at ~/rpg/project.json and explain its structure."
* "Add a rarity enum to the items in ~/rpg/project.json and run the generators."

The agent learns the rest from the server itself: `get_guide` describes the project structure, field types, value formats and generators.

| Purpose | Tools |
|---|---|
| Learn and inspect | `get_guide`, `get_project`, `get_classes`, `get_rows`, `search`, `validate_project` |
| Project | `create_project`, `update_settings`, `run_generators`, `undo` |
| Classes and enums | `create_class`, `update_class`, `add_fields`, `update_field`, `delete_fields`, `create_enum`, `update_enum` |
| Tables and rows | `create_table`, `update_table`, `add_rows`, `update_rows`, `delete_rows` |
| Tree | `create_group`, `edit_entity`, `delete_entities` |

## Good to know
* <b>Do not modify a project while it is open in the application.</b> The application reads the file only when the project is opened and overwrites it on the next change.
* <b>Row ids must be unique across all tables</b>, not only within a table. Prefix them with the entity name: `Weapon_Sword`, `Enemy_Goblin`.
* Every modification is atomic: if any part of a call is invalid, nothing is saved. The response lists the problems introduced by the change.
* `undo` reverts only the changes made since the server was started. Keep projects in git.
* `run_generators` refuses to export a project with errors unless `ignore_errors` is set. The files are written to the output folder of the project, `output` next to the project file by default.

## Development
The code of the server is in `lib/mcp`, the entry point is `bin/gceditor_mcp.dart`. The code reachable from it must not import Flutter, otherwise the server can not be compiled. It is verified by `test/mcp_server_test.dart`.

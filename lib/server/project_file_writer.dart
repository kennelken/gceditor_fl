import 'dart:io';

/// Writes the project file, and only when what it would hold has changed.
///
/// The file may be changed by others while the project is open (the MCP server, git, a script). As long as nothing was
/// changed in the application, it must not put its own, older copy over theirs.
class ProjectFileWriter {
  final File file;

  /// What the application last read from the file or wrote to it, in the form that it would write.
  String? _knownContent;

  ProjectFileWriter(this.file);

  /// Call with the content that stands for the model as it was read.
  void remember(String content) => _knownContent = content;

  /// Returns whether the file was written.
  Future<bool> write(String content) async {
    if (content == _knownContent) //
      return false;

    await file.writeAsString(content, flush: true);
    _knownContent = content;
    return true;
  }
}

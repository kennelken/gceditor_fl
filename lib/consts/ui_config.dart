import 'package:flutter/services.dart';
import 'package:gceditor/consts/config.dart';

/// Flutter-dependent part of the configuration. Keep it out of `config.dart`, which has to stay usable from pure Dart.
class UiConfig {
  static const minWidowSize = Size(800, 600);

  static final List<FilteringTextInputFormatter> filterCellTypeText = [FilteringTextInputFormatter.allow(Config.validCharactersForCellTypeText)];
  static final List<FilteringTextInputFormatter> filterCellTypeInt = [FilteringTextInputFormatter.allow(Config.validCharactersForCellTypeInt)];
  static final List<FilteringTextInputFormatter> filterCellTypeFloat = [FilteringTextInputFormatter.allow(Config.validCharactersForCellTypeFloat)];
  static final List<FilteringTextInputFormatter> filterCellTypeDate = [FilteringTextInputFormatter.allow(Config.validCharactersForDate)];
  static final List<FilteringTextInputFormatter> filterCellTypeDuration = [FilteringTextInputFormatter.allow(Config.validCharactersForDuration)];
  static final List<FilteringTextInputFormatter> filterCellTypeVector2 = [FilteringTextInputFormatter.allow(Config.validCharactersForVector2)];
  static final List<FilteringTextInputFormatter> filterCellTypeVector2Int = [FilteringTextInputFormatter.allow(Config.validCharactersForVector2Int)];
  static final List<FilteringTextInputFormatter> filterCellTypeVector3 = [FilteringTextInputFormatter.allow(Config.validCharactersForVector3)];
  static final List<FilteringTextInputFormatter> filterCellTypeVector3Int = [FilteringTextInputFormatter.allow(Config.validCharactersForVector3Int)];
  static final List<FilteringTextInputFormatter> filterCellTypeVector4 = [FilteringTextInputFormatter.allow(Config.validCharactersForVector4)];
  static final List<FilteringTextInputFormatter> filterCellTypeVector4Int = [FilteringTextInputFormatter.allow(Config.validCharactersForVector4Int)];
  static final List<FilteringTextInputFormatter> filterCellTypeRectangle = [FilteringTextInputFormatter.allow(Config.validCharactersForRectangle)];
  static final List<FilteringTextInputFormatter> filterCellTypeRectangleInt = [FilteringTextInputFormatter.allow(Config.validCharactersForRectangleInt)];
  static final List<FilteringTextInputFormatter> filterTimeZone = [FilteringTextInputFormatter.allow(Config.validCharactersForTimezone)];
  static final List<FilteringTextInputFormatter> filterIndentationForJson = [FilteringTextInputFormatter.allow(Config.validIndentationForJson)];
  static final List<FilteringTextInputFormatter> filterId = [FilteringTextInputFormatter.allow(Config.validCharactersForId)];
  static final List<FilteringTextInputFormatter> filterNamespace = [FilteringTextInputFormatter.allow(Config.validCharactersForNamespace)];
}

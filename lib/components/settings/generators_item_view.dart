import 'package:custom_pop_up_menu/custom_pop_up_menu.dart';
import 'package:flutter/material.dart';
import 'package:gceditor/components/properties/primitives/delete_button.dart';
import 'package:gceditor/components/tooltip_wrapper.dart';
import 'package:gceditor/consts/consts.dart';
import 'package:gceditor/consts/loc.dart';
import 'package:gceditor/consts/ui_config.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/generator_csharp.dart';
import 'package:gceditor/model/db/generator_gdscript.dart';
import 'package:gceditor/model/db/generator_json.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/model/model_root.dart';
import 'package:gceditor/model/state/client_state.dart';
import 'package:gceditor/model/state/style_state.dart';
import 'package:gceditor/utils/utils.dart';

class GeneratorsItemView extends StatefulWidget {
  final ValueChanged<BaseGenerator> onChange;
  final VoidCallback onDelete;
  final BaseGenerator generator;
  final int index;

  static get itemHeight => 30.0 * kScale;
  static get itemPadding => 4.0 * kScale;
  static get itemTotalHeight => (itemHeight + 2 * itemPadding) * kScale;

  const GeneratorsItemView({
    super.key,
    required this.generator,
    required this.index,
    required this.onChange,
    required this.onDelete,
  });

  @override
  GeneratorsItemViewState createState() => GeneratorsItemViewState();
}

class GeneratorsItemViewState extends State<GeneratorsItemView> {
  late BaseGenerator _generatorCopy;
  late TextEditingController _fileNameController;
  late FocusNode _fileNameFocusNode;
  late TextEditingController _fileExtensionController;
  late FocusNode _fileExtensionFocusNode;
  late TextEditingController _indentationController;
  late FocusNode _indentationFocusNode;
  late TextEditingController _namespaceController;
  late FocusNode _namespaceFocusNode;
  late TextEditingController _prefixController;
  late FocusNode _prefixFocusNode;
  late TextEditingController _prefixInterfaceController;
  late FocusNode _prefixInterfaceFocusNode;
  late TextEditingController _postfixController;
  late FocusNode _postfixFocusNode;
  late final CustomPopupMenuController _rustOptionsPopupController;

  @override
  void initState() {
    super.initState();

    _fileNameController = TextEditingController();
    _fileNameFocusNode = FocusNode();
    _fileNameFocusNode.addListener(_handleFileNameFocusChanged);

    _fileExtensionController = TextEditingController();
    _fileExtensionFocusNode = FocusNode();
    _fileExtensionFocusNode.addListener(_handleFileExtensionFocusChanged);

    _indentationController = TextEditingController();
    _indentationFocusNode = FocusNode();
    _indentationFocusNode.addListener(_handleIndentationFocusChanged);

    _namespaceController = TextEditingController();
    _namespaceFocusNode = FocusNode();
    _namespaceFocusNode.addListener(_handleNamespaceFocusChanged);

    _prefixController = TextEditingController();
    _prefixFocusNode = FocusNode();
    _prefixFocusNode.addListener(_handlePrefixFocusChanged);

    _prefixInterfaceController = TextEditingController();
    _prefixInterfaceFocusNode = FocusNode();
    _prefixInterfaceFocusNode.addListener(_handlePrefixInterfaceFocusChanged);

    _postfixController = TextEditingController();
    _postfixFocusNode = FocusNode();
    _postfixFocusNode.addListener(_handlePostfixFocusChanged);

    _rustOptionsPopupController = CustomPopupMenuController();

    providerContainer.read(clientStateProvider).addListener(_handleClientStateChange);

    _handleClientStateChange();
  }

  @override
  void deactivate() {
    super.deactivate();

    _fileNameFocusNode.removeListener(_handleFileNameFocusChanged);
    _indentationFocusNode.removeListener(_handleIndentationFocusChanged);
    _namespaceFocusNode.removeListener(_handleNamespaceFocusChanged);
    _prefixFocusNode.removeListener(_handlePrefixFocusChanged);
    _prefixInterfaceFocusNode.removeListener(_handlePrefixInterfaceFocusChanged);
    _postfixFocusNode.removeListener(_handlePostfixFocusChanged);
    providerContainer.read(clientStateProvider).removeListener(_handleClientStateChange);
  }

  @override
  void dispose() {
    super.dispose();
    _fileNameController.dispose();
    _indentationController.dispose();
    _namespaceController.dispose();
    _prefixController.dispose();
    _prefixInterfaceController.dispose();
    _postfixController.dispose();
    _rustOptionsPopupController.dispose();
  }

  void _handleClientStateChange() {
    _generatorCopy = BaseGenerator.decode(BaseGenerator.encode(widget.generator).clone());
    _fileNameController.text = _generatorCopy.fileName;
    _fileExtensionController.text = _generatorCopy.fileExtension;

    switch (_generatorCopy.$type!) {
      case GeneratorType.undefined:
        throw Exception('Unexpected generator type "${_generatorCopy.$type!.name}"');

      case GeneratorType.json:
        _indentationController.text = (_generatorCopy as GeneratorJson).indentation;
        break;

      case GeneratorType.csharp:
      case GeneratorType.java:
        _namespaceController.text = (_generatorCopy as GeneratorCsharp).namespace;
        _prefixController.text = (_generatorCopy as GeneratorCsharp).prefix;
        _prefixInterfaceController.text = (_generatorCopy as GeneratorCsharp).prefixInterface;
        _postfixController.text = (_generatorCopy as GeneratorCsharp).postfix;
        break;

      case GeneratorType.gdscript:
        _prefixController.text = (_generatorCopy as GeneratorGdscript).prefix;
        _postfixController.text = (_generatorCopy as GeneratorGdscript).postfix;
        break;

      case GeneratorType.rust:
        _prefixController.text = (_generatorCopy as GeneratorRust).prefix;
        _postfixController.text = (_generatorCopy as GeneratorRust).postfix;
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: GeneratorsItemView.itemPadding),
      child: Container(
        height: GeneratorsItemView.itemHeight,
        color: kColorPrimaryDarker,
        child: Padding(
          padding: EdgeInsets.only(left: 5 * kScale, right: 30 * kScale),
          child: Row(
            children: [
              Expanded(
                flex: 10,
                child: Row(
                  children: [
                    Text(
                      '${widget.index}.',
                      style: kStyle.kTextExtraSmall.copyWith(color: kTextColorLight),
                    ),
                    SizedBox(width: 4 * kScale),
                    Expanded(
                      child: Text(
                        _generatorCopy.$type!.name,
                        style: kStyle.kTextExtraSmall.copyWith(color: kTextColorLight),
                      ),
                    ),
                    ..._getOptions(),
                  ],
                ),
              ),
              Expanded(
                flex: 8,
                child: TooltipWrapper(
                  message: Loc.get.generatorFileNameLabel,
                  child: TextField(
                    textAlign: TextAlign.end,
                    controller: _fileNameController,
                    focusNode: _fileNameFocusNode,
                    decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                      hintText: Loc.get.generatorFileNameLabel,
                      hintStyle: kStyle.kTextExtraSmall.copyWith(
                        color: kColorPrimaryLight,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                  width: 100 * kScale,
                  child: TextField(
                    textAlign: TextAlign.end,
                    controller: _fileExtensionController,
                    focusNode: _fileExtensionFocusNode,
                    decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                      hintText: Loc.get.generatorFileExtensionLabel,
                      hintStyle: kStyle.kTextExtraSmall.copyWith(
                        color: kColorPrimaryLight,
                      ),
                    ),
                  )),
              SizedBox(
                width: 20 * kScale,
                child: DeleteButton(
                  size: 17 * kScale,
                  onAction: _handleDeleteClick,
                  tooltipText: Loc.get.delete,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleFileNameFocusChanged() {
    if (_fileNameFocusNode.hasFocus) //
      return;

    if (_generatorCopy.fileName == _fileNameController.text) //
      return;

    _generatorCopy.fileName = _fileNameController.text;
    widget.onChange(_generatorCopy);
  }

  void _handleFileExtensionFocusChanged() {
    if (_fileExtensionFocusNode.hasFocus) //
      return;

    if (_generatorCopy.fileExtension == _fileExtensionController.text) //
      return;

    _generatorCopy.fileExtension = _fileExtensionController.text;
    widget.onChange(_generatorCopy);
  }

  void _handleIndentationFocusChanged() {
    if (_indentationFocusNode.hasFocus) //
      return;

    if ((_generatorCopy as GeneratorJson).indentation == _indentationController.text) //
      return;

    (_generatorCopy as GeneratorJson).indentation = _indentationController.text;
    widget.onChange(_generatorCopy);
  }

  void _handleNamespaceFocusChanged() {
    if (_namespaceFocusNode.hasFocus) //
      return;

    if ((_generatorCopy as GeneratorCsharp).namespace == _namespaceController.text) //
      return;

    (_generatorCopy as GeneratorCsharp).namespace = _namespaceController.text;
    widget.onChange(_generatorCopy);
  }

  void _handlePrefixFocusChanged() {
    if (_prefixFocusNode.hasFocus) //
      return;

    if (_generatorCopy is GeneratorCsharp) {
      if ((_generatorCopy as GeneratorCsharp).prefix == _prefixController.text) return;
      (_generatorCopy as GeneratorCsharp).prefix = _prefixController.text;
      widget.onChange(_generatorCopy);
    } else if (_generatorCopy is GeneratorGdscript) {
      if ((_generatorCopy as GeneratorGdscript).prefix == _prefixController.text) return;
      (_generatorCopy as GeneratorGdscript).prefix = _prefixController.text;
      widget.onChange(_generatorCopy);
    } else if (_generatorCopy is GeneratorRust) {
      if ((_generatorCopy as GeneratorRust).prefix == _prefixController.text) return;
      (_generatorCopy as GeneratorRust).prefix = _prefixController.text;
      widget.onChange(_generatorCopy);
    }
  }

  void _handlePrefixInterfaceFocusChanged() {
    if (_prefixInterfaceFocusNode.hasFocus) //
      return;

    if ((_generatorCopy as GeneratorCsharp).prefixInterface == _prefixInterfaceController.text) //
      return;

    (_generatorCopy as GeneratorCsharp).prefixInterface = _prefixInterfaceController.text;
    widget.onChange(_generatorCopy);
  }

  void _handlePostfixFocusChanged() {
    if (_postfixFocusNode.hasFocus) //
      return;

    if (_generatorCopy is GeneratorCsharp) {
      if ((_generatorCopy as GeneratorCsharp).postfix == _postfixController.text) return;
      (_generatorCopy as GeneratorCsharp).postfix = _postfixController.text;
      widget.onChange(_generatorCopy);
    } else if (_generatorCopy is GeneratorGdscript) {
      if ((_generatorCopy as GeneratorGdscript).postfix == _postfixController.text) return;
      (_generatorCopy as GeneratorGdscript).postfix = _postfixController.text;
      widget.onChange(_generatorCopy);
    } else if (_generatorCopy is GeneratorRust) {
      if ((_generatorCopy as GeneratorRust).postfix == _postfixController.text) return;
      (_generatorCopy as GeneratorRust).postfix = _postfixController.text;
      widget.onChange(_generatorCopy);
    }
  }

  List<Widget> _getOptions() {
    switch (_generatorCopy.$type!) {
      case GeneratorType.undefined:
        throw Exception('Unexpected generator type "${_generatorCopy.$type!}"');

      case GeneratorType.json:
        return [
          TooltipWrapper(
            message: Loc.get.indentationLabel,
            child: SizedBox(
              width: 100 * kScale,
              child: TextField(
                controller: _indentationController,
                focusNode: _indentationFocusNode,
                inputFormatters: UiConfig.filterIndentationForJson,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.indentationLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
        ];

      case GeneratorType.csharp:
      case GeneratorType.java:
        return [
          TooltipWrapper(
            message: Loc.get.namespaceLabel,
            child: SizedBox(
              width: 85 * kScale,
              child: TextField(
                controller: _namespaceController,
                focusNode: _namespaceFocusNode,
                inputFormatters: UiConfig.filterNamespace,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.namespaceLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          TooltipWrapper(
            message: Loc.get.prefixLabel,
            child: SizedBox(
              width: 75 * kScale,
              child: TextField(
                controller: _prefixController,
                focusNode: _prefixFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.prefixLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          TooltipWrapper(
            message: Loc.get.prefixInterfaceLabel,
            child: SizedBox(
              width: 75 * kScale,
              child: TextField(
                controller: _prefixInterfaceController,
                focusNode: _prefixInterfaceFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.prefixInterfaceLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          TooltipWrapper(
            message: Loc.get.postfixLabel,
            child: SizedBox(
              width: 75 * kScale,
              child: TextField(
                controller: _postfixController,
                focusNode: _postfixFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.postfixLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          _buildOptionsDropdown(() {
            GeneratorCsharp current() => _generatorCopy as GeneratorCsharp;
            return [
              (label: 'embed data', get: () => current().embedData, set: (v) => current().embedData = v),
            ];
          }),
          SizedBox(width: 5 * kScale),
        ];

      case GeneratorType.gdscript:
        return [
          TooltipWrapper(
            message: Loc.get.prefixLabel,
            child: SizedBox(
              width: 100 * kScale,
              child: TextField(
                controller: _prefixController,
                focusNode: _prefixFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.prefixLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          TooltipWrapper(
            message: Loc.get.postfixLabel,
            child: SizedBox(
              width: 100 * kScale,
              child: TextField(
                controller: _postfixController,
                focusNode: _postfixFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.postfixLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          _buildOptionsDropdown(() {
            GeneratorGdscript current() => _generatorCopy as GeneratorGdscript;
            return [
              (label: 'embed data', get: () => current().embedData, set: (v) => current().embedData = v),
            ];
          }),
          SizedBox(width: 5 * kScale),
        ];

      case GeneratorType.rust:
        return [
          TooltipWrapper(
            message: Loc.get.prefixLabel,
            child: SizedBox(
              width: 75 * kScale,
              child: TextField(
                controller: _prefixController,
                focusNode: _prefixFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.prefixLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          TooltipWrapper(
            message: Loc.get.postfixLabel,
            child: SizedBox(
              width: 75 * kScale,
              child: TextField(
                controller: _postfixController,
                focusNode: _postfixFocusNode,
                inputFormatters: UiConfig.filterId,
                decoration: kStyle.kInputTextStyleSettingsProperties.copyWith(
                  hintText: Loc.get.postfixLabel,
                  hintStyle: kStyle.kTextUltraSmall.copyWith(
                    color: kColorPrimaryLight,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 5 * kScale),
          _buildOptionsDropdown(() {
            GeneratorRust current() => _generatorCopy as GeneratorRust;
            return [
              (label: 'bevy_math', get: () => current().useBevyMath, set: (v) => current().useBevyMath = v),
              (label: 'glam', get: () => current().useGlam, set: (v) => current().useGlam = v),
              (label: 'serde', get: () => current().useSerde, set: (v) => current().useSerde = v),
              (label: 'Fory', get: () => current().useFory, set: (v) => current().useFory = v),
              (label: 'global root', get: () => current().useGlobalRoot, set: (v) => current().useGlobalRoot = v),
              (label: 'embed data', get: () => current().embedData, set: (v) => current().embedData = v),
            ];
          }),
          SizedBox(width: 5 * kScale),
        ];
    }
  }

  Widget _buildOptionsDropdown(List<({String label, bool Function() get, void Function(bool) set})> Function() getOptions) {
    final options = getOptions();
    final enabledCount = options.where((o) => o.get()).length;
    final totalCount = options.length;

    return CustomPopupMenu(
      arrowColor: kColorAccentBlue2,
      controller: _rustOptionsPopupController,
      pressType: PressType.singleClick,
      menuBuilder: () {
        return StatefulBuilder(
          builder: (context, setPopupState) {
            final currentOptions = getOptions();
            return Container(
              width: 165 * kScale,
              padding: EdgeInsets.symmetric(vertical: 4 * kScale),
              decoration: BoxDecoration(
                color: kColorAccentBlue2,
                borderRadius: BorderRadius.circular(4 * kScale),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: currentOptions.map((opt) {
                  void toggle() {
                    opt.set(!opt.get());
                    setPopupState(() {});
                    setState(() {});
                    widget.onChange(BaseGenerator.decode(BaseGenerator.encode(_generatorCopy).clone()));
                  }

                  return InkWell(
                    onTap: toggle,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8 * kScale, vertical: 4 * kScale),
                      child: Row(
                        children: [
                          kStyle.wrapCheckbox(
                            Checkbox(
                              value: opt.get(),
                              onChanged: (_) => toggle(),
                            ),
                          ),
                          SizedBox(width: 6 * kScale),
                          Expanded(
                            child: Text(
                              opt.label,
                              style: kStyle.kTextExtraSmall.copyWith(color: kTextColorLight),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            );
          },
        );
      },
      child: Container(
        height: GeneratorsItemView.itemHeight,
        padding: EdgeInsets.symmetric(horizontal: 8 * kScale),
        decoration: BoxDecoration(
          color: kColorPrimary,
          borderRadius: BorderRadius.circular(4 * kScale),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Options ($enabledCount/$totalCount)',
              style: kStyle.kTextExtraSmall.copyWith(color: kTextColorLight),
            ),
            SizedBox(width: 4 * kScale),
            Icon(
              Icons.arrow_drop_down,
              size: 16 * kScale,
              color: kTextColorLight,
            ),
          ],
        ),
      ),
    );
  }

  void _handleDeleteClick() {
    widget.onDelete();
  }
}

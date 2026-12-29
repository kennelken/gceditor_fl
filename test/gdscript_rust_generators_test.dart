import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/components/properties/primitives/drop_down_selector.dart';
import 'package:gceditor/components/settings/generators_item_view.dart';
import 'package:gceditor/consts/config.dart';
import 'package:gceditor/main.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/class_meta_field_description.dart';
import 'package:gceditor/model/db/data_table_cell_dictionary_item.dart';
import 'package:gceditor/model/db/data_table_cell_list_inline_item.dart';
import 'package:gceditor/model/db/data_table_cell_value.dart';
import 'package:gceditor/model/db/data_table_row.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db/enum_value.dart';
import 'package:gceditor/model/db/generator_csharp.dart';
import 'package:gceditor/model/db/generator_gdscript.dart';
import 'package:gceditor/model/db/generator_java.dart';
import 'package:gceditor/model/db/generator_rust.dart';
import 'package:gceditor/model/db/table_meta_entity.dart';
import 'package:gceditor/model/model_root.dart';
import 'package:gceditor/model/state/client_problems_state.dart';
import 'package:gceditor/model/state/db_model_factory.dart';
import 'package:gceditor/model/state/string_wrapper.dart';
import 'package:gceditor/model/state/style_state.dart';
import 'package:gceditor/server/generators/generator_csharp_runner.dart';
import 'package:gceditor/server/generators/generator_gdscript_runner.dart';
import 'package:gceditor/server/generators/generator_java_runner.dart';
import 'package:gceditor/server/generators/generator_rust_runner.dart';
import 'package:gceditor/server/generators/generators_job.dart';

void main() {
  test('Newly created GDScript and Rust generators have correct default settings', () {
    final gd = DbModelFactory.generator(GeneratorType.gdscript) as GeneratorGdscript;
    expect(gd.fileName, 'ModelRoot');
    expect(gd.fileExtension, 'gd');
    expect(gd.prefix, 'Model');
    expect(gd.postfix, '');
    expect(gd.$type, GeneratorType.gdscript);

    final rust = DbModelFactory.generator(GeneratorType.rust) as GeneratorRust;
    expect(rust.fileName, 'ModelRoot');
    expect(rust.fileExtension, 'rs');
    expect(rust.prefix, 'Model');
    expect(rust.postfix, '');
    expect(rust.useBevyMath, isTrue);
    expect(rust.useGlam, isFalse);
    expect(rust.useSerde, isTrue);
    expect(rust.useFory, isFalse);
    expect(rust.$type, GeneratorType.rust);
  });

  test('GDScript generator produces valid Godot 4 code', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_gdscript_test');
    try {
      final dbModel = DbModel();

      final enumEntity = ClassMetaEntityEnum()
        ..id = 'Element'
        ..values = [
          EnumValue()..id = 'Fire',
          EnumValue()..id = 'Water',
        ];
      dbModel.classes.add(enumEntity);

      final structClass = ClassMetaEntity()
        ..id = 'StatMod'
        ..classType = ClassType.valueType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'amount'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
        ];
      dbModel.classes.add(structClass);

      final heroClass = ClassMetaEntity()
        ..id = 'Hero'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'level'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'name'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
          ClassMetaFieldDescription()
            ..id = 'pos'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2),
          ClassMetaFieldDescription()
            ..id = 'color'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.color),
          ClassMetaFieldDescription()
            ..id = 'element'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Element'),
          ClassMetaFieldDescription()
            ..id = 'target'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Hero'),
          ClassMetaFieldDescription()
            ..id = 'scores'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.list)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'modifiers'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.listInline)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'StatMod'),
        ];
      dbModel.classes.add(heroClass);

      final table = TableMetaEntity()
        ..id = 'heroes'
        ..classId = 'Hero';
      dbModel.tables.add(table);
      dbModel.cache.invalidate();

      final gdGen = GeneratorGdscript()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelRoot'
        ..fileExtension = 'gd';

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-10-04', user: 'TestUser');
      final runner = GeneratorGdscriptRunner();
      final result = await runner.execute(tempDir.path, dbModel, gdGen, additionalInfo);
      expect(result.success, isTrue, reason: result.error);

      final file = File('${tempDir.path}/ModelRoot.gd');
      expect(file.existsSync(), isTrue);
      final code = file.readAsStringSync();

      expect(code.contains('@warning_ignore_start("unused_parameter")'), isTrue);
      expect(code.contains('@warning_ignore_start("int_as_enum_without_cast")'), isTrue);
      expect(code.contains('@warning_ignore_start("int_as_enum_without_match")'), isTrue);
      expect(code.contains('@warning_ignore_start("shadowed_variable")'), isTrue);
      expect(code.contains('class_name ModelRoot extends RefCounted'), isTrue);
      expect(code.contains('class ModelHero extends BaseModelItem:'), isTrue);
      expect(code.contains('class ModelStatMod extends BaseModelItem:'), isTrue);
      expect(code.contains('func is_value_type() -> bool:'), isTrue);
      expect(code.contains('var level: int = 0'), isTrue);
      expect(code.contains('var name: String = ""'), isTrue);
      expect(code.contains('var pos: Vector2 = Vector2.ZERO'), isTrue);
      expect(code.contains('var color: Color = Color(0, 0, 0, 1)'), isTrue);
      expect(code.contains('var target: ModelHero = null'), isTrue);
      expect(code.contains('func clone() -> ModelHero:'), isTrue);
      expect(code.contains('static func parse(json_text: String'), isTrue);
      expect(code.contains('JSON.parse_string(json_text)'), isTrue);
      expect(code.contains('func get_hero(id: String) -> ModelHero:'), isTrue);
      expect(code.contains('func get_all_hero() -> Array:'), isTrue);
      expect(code.contains('func get_all_statmod() -> Array:'), isTrue);
      expect(code.contains('class ParserContext extends RefCounted:'), isTrue);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Rust generator produces valid Rust code with bevy_math and serde', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_rust_test');
    try {
      final dbModel = DbModel();

      final enumEntity = ClassMetaEntityEnum()
        ..id = 'Element'
        ..values = [
          EnumValue()..id = 'Fire',
          EnumValue()..id = 'Water',
        ];
      dbModel.classes.add(enumEntity);

      final structClass = ClassMetaEntity()
        ..id = 'StatMod'
        ..classType = ClassType.valueType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'amount'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
        ];
      dbModel.classes.add(structClass);

      final heroClass = ClassMetaEntity()
        ..id = 'Hero'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'level'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'name'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
          ClassMetaFieldDescription()
            ..id = 'pos'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2),
          ClassMetaFieldDescription()
            ..id = 'element'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Element'),
          ClassMetaFieldDescription()
            ..id = 'target'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Hero'),
          ClassMetaFieldDescription()
            ..id = 'scores'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.list)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'modifiers'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.listInline)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'StatMod'),
        ];
      dbModel.classes.add(heroClass);

      final table = TableMetaEntity()
        ..id = 'heroes'
        ..classId = 'Hero';
      dbModel.tables.add(table);
      dbModel.cache.invalidate();

      final iface = ClassMetaEntity()
        ..id = 'Character'
        ..classType = ClassType.interface
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'title'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
        ];
      dbModel.classes.add(iface);

      final unitClass = ClassMetaEntity()
        ..id = 'Unit'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'hp'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
        ];
      dbModel.classes.add(unitClass);
      heroClass.parent = 'Unit';
      heroClass.interfaces = ['Character'];

      final rustGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_root'
        ..fileExtension = 'rs'
        ..useBevyMath = true
        ..useSerde = true;

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-10-04', user: 'TestUser');
      final runner = GeneratorRustRunner();
      final result = await runner.execute(tempDir.path, dbModel, rustGen, additionalInfo);
      expect(result.success, isTrue, reason: result.error);

      final file = File('${tempDir.path}/model_root.rs');
      expect(file.existsSync(), isTrue);
      final code = file.readAsStringSync();

      expect(code.contains('use bevy_math::{IVec2, IVec3, IVec4, IRect, Rect, Vec2, Vec3, Vec4};'), isTrue);
      expect(code.contains('use serde::{Deserialize, Serialize};'), isTrue);
      expect(code.contains('pub struct ModelHero {'), isTrue);
      expect(code.contains('pub struct ModelStatMod {'), isTrue);
      expect(code.contains('pub struct ModelHeroId {'), isTrue);
      expect(code.contains('pub enum ModelUnitId {'), isTrue);
      expect(code.contains('pub target: Option<ModelHeroId>'), isTrue);
      expect(code.contains('pub pos: Vec2'), isTrue);
      expect(code.contains('pub fn target<\'a>(&self, root: &\'a ModelRoot) -> Option<&\'a ModelHero>'), isTrue);
      expect(code.contains('pub trait ModelCharacter {'), isTrue);
      expect(code.contains('fn title(&self) -> &str;'), isTrue);
      expect(code.contains('pub trait ModelUnitTrait {'), isTrue);
      expect(code.contains('fn hp(&self) -> i32;'), isTrue);
      expect(code.contains('pub trait ModelHeroTrait: ModelUnitTrait + ModelCharacter {'), isTrue);
      expect(code.contains('impl ModelCharacter for ModelHero {'), isTrue);
      expect(code.contains('impl ModelUnitTrait for ModelHero {'), isTrue);
      expect(code.contains('impl ModelHeroTrait for ModelHero {'), isTrue);
      expect(code.contains('pub trait ModelModelItem: Sized'), isTrue);
      expect(code.contains('impl ModelModelItem for ModelHero'), isTrue);
      expect(code.contains('pub trait ModelCollection<\'a> {'), isTrue);
      expect(code.contains('pub trait ModelItemLookup<\'a> {'), isTrue);
      expect(code.contains('impl<\'a> ModelCollection<\'a> for ModelHero'), isTrue);
      expect(code.contains('impl<\'a> ModelItemLookup<\'a> for ModelHero'), isTrue);
      expect(code.contains('pub enum ModelCharacterRef<\'a> {'), isTrue);
      expect(code.contains('pub enum ModelUnitRef<\'a> {'), isTrue);
      expect(code.contains('pub enum ModelHeroRef<\'a> {'), isTrue);
      expect(code.contains('pub enum ModelItemRef<\'a> {'), isTrue);
      expect(code.contains('impl<\'a> ModelCharacter for ModelCharacterRef<\'a>'), isTrue);
      expect(code.contains('impl<\'a> ModelUnitTrait for ModelUnitRef<\'a>'), isTrue);
      expect(code.contains('impl<\'a> ModelCollection<\'a> for ModelCharacterRef<\'a>'), isTrue);
      expect(code.contains('impl<\'a> ModelItemLookup<\'a> for ModelCharacterRef<\'a>'), isTrue);
      expect(code.contains('pub fn get<\'a, T: ModelItemLookup<\'a>>(&\'a self, id: &str) -> Option<T::Output>'), isTrue);
      expect(code.contains('pub fn get_all<\'a, T: ModelCollection<\'a>>(&\'a self) -> T::Output'), isTrue);
      expect(code.contains('pub fn parse(json_text: &str) -> Result<Self, String>'), isTrue);
      expect(code.contains('pub struct ParserContext'), isTrue);
      expect(code.contains(RegExp(r'^#region', multiLine: true)), isFalse);
      expect(code.contains(RegExp(r'^#endregion', multiLine: true)), isFalse);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Problems list reports errors and warnings for Godot and Rust generator restrictions', () {
    final dbModel = DbModel();

    // 1. Interface
    final iface = ClassMetaEntity()
      ..id = 'Character'
      ..classType = ClassType.interface;
    dbModel.classes.add(iface);

    // 2. Base class
    final baseClass = ClassMetaEntity()
      ..id = 'Unit'
      ..classType = ClassType.referenceType;
    dbModel.classes.add(baseClass);

    // 3. Class implementing interface and with inheritance
    final derived = ClassMetaEntity()
      ..id = 'Hero'
      ..parent = 'Unit'
      ..interfaces = ['Character']
      ..classType = ClassType.referenceType;
    dbModel.classes.add(derived);

    // 3. Value type
    final valueType = ClassMetaEntity()
      ..id = 'StatMod'
      ..classType = ClassType.valueType;
    dbModel.classes.add(valueType);

    dbModel.cache.invalidate();

    // When only C# generator is present, no generator errors/warnings should be generated
    dbModel.settings.generators = [
      DbModelFactory.generator(GeneratorType.csharp),
    ];
    var problems = computeProblems(jsonEncode(dbModel.toJson()));
    expect(problems.any((p) => p.type == ProblemType.unsupportedInheritance), isFalse);
    expect(problems.any((p) => p.type == ProblemType.unsupportedInterface), isFalse);
    expect(problems.any((p) => p.type == ProblemType.unsupportedValueType), isFalse);
    expect(problems.any((p) => p.type == ProblemType.unsupportedReferenceType), isFalse);

    // When Godot generator is added:
    dbModel.settings.generators = [
      DbModelFactory.generator(GeneratorType.gdscript),
    ];
    problems = computeProblems(jsonEncode(dbModel.toJson()));

    // Inheritance is supported in GDScript, so no unsupportedInheritance error
    final godotInhErrors = problems.where((p) => p.type == ProblemType.unsupportedInheritance);
    expect(godotInhErrors.isEmpty, isTrue);

    // Interface should be an ERROR
    final godotIfaceErrors = problems.where((p) => p.type == ProblemType.unsupportedInterface);
    expect(godotIfaceErrors.isNotEmpty, isTrue);
    expect(godotIfaceErrors.every((p) => p.severity == ProblemSeverity.error), isTrue);
    expect(godotIfaceErrors.every((p) => p.details == 'GDScript'), isTrue);
    expect(godotIfaceErrors.first.getDescription(), contains('GDScript'));

    // Value types should be a WARNING (will be replaced with RefCounted)
    final godotValueTypeWarnings = problems.where((p) => p.type == ProblemType.unsupportedValueType);
    expect(godotValueTypeWarnings.isNotEmpty, isTrue);
    expect(godotValueTypeWarnings.first.severity, ProblemSeverity.warning);
    expect(godotValueTypeWarnings.first.classId, 'StatMod');
    expect(godotValueTypeWarnings.first.details, 'GDScript');
    expect(godotValueTypeWarnings.first.getDescription(), contains('GDScript'));

    // When Rust generator is added:
    dbModel.settings.generators = [
      DbModelFactory.generator(GeneratorType.rust),
    ];
    problems = computeProblems(jsonEncode(dbModel.toJson()));

    // Inheritance is supported via traits in Rust, so no error
    expect(problems.any((p) => p.type == ProblemType.unsupportedInheritance), isFalse);

    // Interfaces are supported via traits in Rust, so no error
    expect(problems.any((p) => p.type == ProblemType.unsupportedInterface), isFalse);

    // Reference types should be a WARNING (will be replaced with struct)
    final rustRefTypeWarnings = problems.where((p) => p.type == ProblemType.unsupportedReferenceType);
    expect(rustRefTypeWarnings.isNotEmpty, isTrue);
    expect(rustRefTypeWarnings.every((p) => p.severity == ProblemSeverity.warning), isTrue);
    expect(rustRefTypeWarnings.every((p) => p.details == 'Rust'), isTrue);
    expect(rustRefTypeWarnings.first.getDescription(), contains('Rust'));
    expect(rustRefTypeWarnings.map((p) => p.classId).toSet(), containsAll(['Hero', 'Unit']));

    // When both Godot and Rust generators are present:
    dbModel.settings.generators = [
      DbModelFactory.generator(GeneratorType.gdscript),
      DbModelFactory.generator(GeneratorType.rust),
    ];
    problems = computeProblems(jsonEncode(dbModel.toJson()));
    final allInhErrors = problems.where((p) => p.type == ProblemType.unsupportedInheritance).toList();
    expect(allInhErrors.isEmpty, isTrue);

    final allIfaceErrors = problems.where((p) => p.type == ProblemType.unsupportedInterface).toList();
    expect(allIfaceErrors.isNotEmpty, isTrue);
    expect(allIfaceErrors.every((p) => p.details == 'GDScript'), isTrue);
  });

  testWidgets('GeneratorsItemView renders Rust generator dropdowns matching item height', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    providerContainer.read(styleStateProvider).init();
    final rust = DbModelFactory.generator(GeneratorType.rust) as GeneratorRust;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: providerContainer,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1200,
                child: StatefulBuilder(
                  builder: (context, setTestState) {
                    var current = rust;
                    return GeneratorsItemView(
                      generator: current,
                      index: 0,
                      onChange: (updated) {
                        setTestState(() {
                          current = updated as GeneratorRust;
                        });
                      },
                      onDelete: () {},
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final optionsText = find.text('Options (2/5)');
    expect(optionsText, findsOneWidget);

    await tester.tap(optionsText);
    await tester.pumpAndSettle();

    expect(find.text('bevy_math'), findsOneWidget);
    expect(find.text('glam'), findsOneWidget);
    expect(find.text('serde'), findsOneWidget);
    expect(find.text('Fory'), findsOneWidget);
    expect(find.text('embed data'), findsOneWidget);

    await tester.tap(find.text('Fory'));
    await tester.pumpAndSettle();
    expect(find.text('Options (3/5)'), findsOneWidget);
    expect(find.text('glam'), findsOneWidget);

    await tester.tap(find.text('glam'));
    await tester.pumpAndSettle();
    expect(find.text('Options (4/5)'), findsOneWidget);
    expect(find.text('Fory'), findsOneWidget);
  });

  testWidgets('GeneratorsItemView renders C# and Java embed data options dropdown', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    providerContainer.read(styleStateProvider).init();

    for (final genType in [GeneratorType.csharp, GeneratorType.java, GeneratorType.gdscript]) {
      final initial = DbModelFactory.generator(genType);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: providerContainer,
          child: MaterialApp(
            navigatorKey: navigatorKey,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 1200,
                  child: StatefulBuilder(
                    builder: (context, setTestState) {
                      var current = initial;
                      return GeneratorsItemView(
                        key: ValueKey(genType),
                        generator: current,
                        index: 0,
                        onChange: (updated) {
                          setTestState(() {
                            current = updated;
                          });
                        },
                        onDelete: () {},
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final optionsText = find.text('Options (0/1)');
      expect(optionsText, findsOneWidget);

      await tester.tap(optionsText);
      await tester.pumpAndSettle();

      expect(find.text('embed data'), findsOneWidget);
      await tester.tap(find.text('embed data'));
      await tester.pumpAndSettle();
      expect(find.text('Options (1/1)'), findsOneWidget);
    }
  });

  test('Rust generator output compiles in testing_gceditor/bevy project if available', () async {
    final projectFile = File('/run/media/kennel32/c/projects/testing_gceditor/config/project.json');
    if (!projectFile.existsSync()) return;

    final jsonText = projectFile.readAsStringSync();
    final model = DbModel.fromJson(jsonDecode(jsonText));

    final rustGen = model.settings.generators?.firstWhere(
      (g) => g.$type == GeneratorType.rust,
      orElse: () => GeneratorRust(),
    ) as GeneratorRust?;
    if (rustGen == null) return;

    final additionalInfo = GeneratorAdditionalInformation(
      date: '2026-10-05',
      user: 'TestUser',
    );
    final runner = GeneratorRustRunner();
    final result = await runner.execute(
      '/run/media/kennel32/c/projects/testing_gceditor/config/output',
      model,
      rustGen,
      additionalInfo,
    );
    expect(result.success, isTrue, reason: result.error);

    final cargoToml = File('/run/media/kennel32/c/projects/testing_gceditor/bevy/Cargo.toml');
    if (cargoToml.existsSync()) {
      final res = Process.runSync('cargo', ['check', '--manifest-path', cargoToml.path]);
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
    }

    final gdGen = model.settings.generators?.firstWhere(
      (g) => g.$type == GeneratorType.gdscript,
      orElse: () => GeneratorGdscript(),
    ) as GeneratorGdscript?;
    if (gdGen != null) {
      final gdRunner = GeneratorGdscriptRunner();
      final gdResult = await gdRunner.execute(
        '/run/media/kennel32/c/projects/testing_gceditor/config/output',
        model,
        gdGen,
        additionalInfo,
      );
      expect(gdResult.success, isTrue, reason: gdResult.error);
    }
  });

  test('Rust generator supports exportList for both classes and tables', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_rust_export_list_test');
    try {
      final dbModel = DbModel();

      final unitClass = ClassMetaEntity()
        ..id = 'Unit'
        ..classType = ClassType.referenceType
        ..exportList = true
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'hp'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
        ];
      dbModel.classes.add(unitClass);

      final heroClass = ClassMetaEntity()
        ..id = 'Hero'
        ..parent = 'Unit'
        ..classType = ClassType.referenceType
        ..exportList = true
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'name'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
        ];
      dbModel.classes.add(heroClass);

      final heroesTableA = TableMetaEntity()
        ..id = 'heroes_a'
        ..classId = 'Hero'
        ..exportList = true
        ..rows = [
          DataTableRow()..id = 'Knight',
          DataTableRow()..id = 'Mage',
        ];
      dbModel.tables.add(heroesTableA);

      final heroesTableB = TableMetaEntity()
        ..id = 'heroes_b'
        ..classId = 'Hero'
        ..exportList = false
        ..rows = [
          DataTableRow()..id = 'Archer',
        ];
      dbModel.tables.add(heroesTableB);

      dbModel.cache.invalidate();

      final rustGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_root'
        ..fileExtension = 'rs'
        ..useBevyMath = true
        ..useSerde = true;

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-12-29', user: 'TestUser');
      final runner = GeneratorRustRunner();
      final result = await runner.execute(tempDir.path, dbModel, rustGen, additionalInfo);
      expect(result.success, isTrue, reason: result.error);

      final code = File('${tempDir.path}/model_root.rs').readAsStringSync();

      // Class exportList structs (Hero has direct tables, Unit has implementing tables via Hero)
      expect(code.contains('pub struct ModelHeroClassItemsList {'), isTrue);
      expect(code.contains('pub struct ModelUnitClassItemsList {'), isTrue);
      // Both tables' rows appear in HeroClassItemsList (not overwritten by second table)
      expect(code.contains('pub knight: Option<String>,'), isTrue);
      expect(code.contains('pub mage: Option<String>,'), isTrue);
      expect(code.contains('pub archer: Option<String>,'), isTrue);
      // Reference accessors on class list structs
      expect(code.contains("pub fn knight<'a>(&self, root: &'a ModelRoot) -> Option<&'a ModelHero>"), isTrue);
      expect(code.contains("pub fn knight<'a>(&self, root: &'a ModelRoot) -> Option<ModelUnitRef<'a>>"), isTrue);

      // Table exportList struct (only heroes_a has exportList = true)
      expect(code.contains('pub struct Modelheroes_aTableItemsList {'), isTrue);
      expect(code.contains('pub struct Modelheroes_bTableItemsList {'), isFalse);

      // ItemsLists fields
      expect(code.contains('pub unit: ModelUnitClassItemsList,'), isTrue);
      expect(code.contains('pub hero: ModelHeroClassItemsList,'), isTrue);
      expect(code.contains('pub heroes_a: Modelheroes_aTableItemsList,'), isTrue);

      // Populated during parse_with_context
      expect(code.contains('if root.hero_by_id.contains_key("Knight")'), isTrue);
      expect(code.contains('root.lists.hero.knight = Some("Knight".to_string());'), isTrue);
      expect(code.contains('root.lists.unit.knight = Some("Knight".to_string());'), isTrue);
      expect(code.contains('if root.tables.heroes_a.iter().any(|item| item.id == "Knight")'), isTrue);
      expect(code.contains('root.lists.heroes_a.knight = Some("Knight".to_string());'), isTrue);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Rust generator handles multi-table classes, non-string dict keys, multiline docs, keywords, collection ref accessors, and error logging', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_rust_fixes_test');
    try {
      final dbModel = DbModel();

      final enumEntity = ClassMetaEntityEnum()
        ..id = 'Element'
        ..description = 'Line one\nLine two'
        ..values = [
          EnumValue()..id = 'Fire',
          EnumValue()..id = 'type',
        ];
      dbModel.classes.add(enumEntity);

      final iface = ClassMetaEntity()
        ..id = 'Named'
        ..classType = ClassType.interface
        ..description = 'Interface line 1\nInterface line 2'
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'match'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
        ];
      dbModel.classes.add(iface);

      final heroClass = ClassMetaEntity()
        ..id = 'Hero'
        ..classType = ClassType.referenceType
        ..description = 'Hero line 1\nHero line 2'
        ..interfaces = ['Named']
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'type'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'self'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.bool),
          ClassMetaFieldDescription()
            ..id = 'scores_by_level'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.dictionary)
            ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'allies'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.list)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Hero'),
          ClassMetaFieldDescription()
            ..id = 'named_allies'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.dictionary)
            ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Element')
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Hero'),
        ];
      dbModel.classes.add(heroClass);

      final tableA = TableMetaEntity()
        ..id = 'mod'
        ..classId = 'Hero';
      final tableB = TableMetaEntity()
        ..id = 'heroes_b'
        ..classId = 'Hero';
      dbModel.tables.addAll([tableA, tableB]);
      dbModel.cache.invalidate();

      final rustGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_root'
        ..fileExtension = 'rs'
        ..useBevyMath = true
        ..useSerde = true;

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-12-29', user: 'TestUser');
      final runner = GeneratorRustRunner();
      final result = await runner.execute(tempDir.path, dbModel, rustGen, additionalInfo);
      expect(result.success, isTrue, reason: result.error);

      final code = File('${tempDir.path}/model_root.rs').readAsStringSync();

      // Multi-line doc comments
      expect(code.contains('/// Line one\n/// Line two'), isTrue);
      expect(code.contains('/// Interface line 1\n/// Interface line 2'), isTrue);
      expect(code.contains('/// Hero line 1\n/// Hero line 2'), isTrue);

      // Keyword escaping
      expect(code.contains('r#type,'), isTrue);
      expect(code.contains('pub r#type: i32,'), isTrue);
      expect(code.contains('pub self_: bool,'), isTrue);
      expect(code.contains('fn r#match(&self) -> &str;'), isTrue);
      expect(code.contains('pub r#mod: Vec<ModelHero>,'), isTrue);

      // Multi-table (usize, usize) index & Collection<Vec<&'a Self>>
      expect(code.contains('hero_by_id: std::collections::HashMap<String, (usize, usize)>,'), isTrue);
      expect(code.contains('root.hero_by_id.insert(item.id.clone(), (0, idx));'), isTrue);
      expect(code.contains('root.hero_by_id.insert(item.id.clone(), (1, idx));'), isTrue);
      expect(code.contains("type Output = Vec<&'a Self>;"), isTrue);
      expect(code.contains('match table_idx { 0 => Some(&root.tables.r#mod[idx]), 1 => Some(&root.tables.heroes_b[idx]), _ => None, }'), isTrue);

      // Non-string dictionary key parsing
      expect(code.contains('k.parse::<i32>()'), isTrue);
      expect(code.contains('ModelElement::from_str(k)'), isTrue);

      // Collection reference accessors
      expect(code.contains("pub fn allies<'a>(&self, root: &'a ModelRoot) -> Vec<&'a ModelHero>"), isTrue);
      expect(code.contains("pub fn named_allies<'a>(&self, root: &'a ModelRoot) -> std::collections::HashMap<ModelElement, &'a ModelHero>"), isTrue);

      // ParserContext error logging
      expect(code.contains('context.log_error(format!("Failed to parse i32: {s}"))'), isTrue);
      expect(code.contains('context.log_error(format!("Unknown enum value'), isTrue);
      expect(code.contains('Dependencies required in Cargo.toml'), isFalse);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Rust generator supports glam, Fory derives, and removes dependency header comment', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_rust_glam_fory_test');
    try {
      final dbModel = DbModel();

      final enumEntity = ClassMetaEntityEnum()
        ..id = 'Element'
        ..values = [EnumValue()..id = 'Fire'];
      dbModel.classes.add(enumEntity);

      final heroClass = ClassMetaEntity()
        ..id = 'Hero'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'pos'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2),
        ];
      dbModel.classes.add(heroClass);
      dbModel.cache.invalidate();

      final rustGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_root'
        ..fileExtension = 'rs'
        ..useBevyMath = false
        ..useGlam = true
        ..useSerde = false
        ..useFory = true;

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-12-29', user: 'TestUser');
      final result = await GeneratorRustRunner().execute(tempDir.path, dbModel, rustGen, additionalInfo);
      expect(result.success, isTrue, reason: result.error);

      final code = File('${tempDir.path}/model_root.rs').readAsStringSync();
      expect(code.contains('Dependencies required in Cargo.toml'), isFalse);
      expect(code.contains('use bevy_math'), isFalse);
      expect(code.contains('use glam::{IVec2, IVec3, IVec4, Vec2, Vec3, Vec4};'), isTrue);
      expect(code.contains('use serde'), isFalse);
      expect(code.contains('use fory::{ForyEnum, ForyStruct};'), isTrue);
      expect(code.contains('pub fn register_model_types(fory: &mut fory::Fory, base_id: u32) -> Result<(), fory::Error>'), isTrue);
      expect(code.contains('#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, ForyEnum)]'), isTrue);
      expect(code.contains('#[derive(Clone, Debug, Default, PartialEq, ForyStruct)]'), isTrue);
      expect(code.contains('pub struct Rect {'), isTrue);
      expect(code.contains('pub struct IRect {'), isTrue);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Rust generator normalizes PascalCase fields to snake_case and emits fallback geometry when both flags are false', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_rust_snake_case_test');
    try {
      final dbModel = DbModel();

      final itemClass = ClassMetaEntity()
        ..id = 'InventoryItem'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'BasePrice1947'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'DisplayName'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
          ClassMetaFieldDescription()
            ..id = 'RequiredResearch'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'InventoryItem'),
        ];
      dbModel.classes.add(itemClass);
      dbModel.tables.add(TableMetaEntity()
        ..id = 'items'
        ..classId = 'InventoryItem');
      dbModel.cache.invalidate();

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-12-29', user: 'TestUser');

      // 1. useBevyMath=false, useGlam=false, useSerde=false, useFory=true
      final foryGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_fory'
        ..fileExtension = 'rs'
        ..useBevyMath = false
        ..useGlam = false
        ..useSerde = false
        ..useFory = true;

      final foryResult = await GeneratorRustRunner().execute(tempDir.path, dbModel, foryGen, additionalInfo);
      expect(foryResult.success, isTrue, reason: foryResult.error);

      final foryCode = File('${tempDir.path}/model_fory.rs').readAsStringSync();
      expect(foryCode.contains('use bevy_math'), isFalse);
      expect(foryCode.contains('use glam'), isFalse);
      expect(foryCode.contains('non_snake_case'), isFalse);
      expect(foryCode.contains('pub struct Vec2 {'), isTrue);
      expect(foryCode.contains('pub struct Rect {'), isTrue);
      expect(foryCode.contains('pub base_price1947: i32,'), isTrue);
      expect(foryCode.contains('pub display_name: String,'), isTrue);
      expect(foryCode.contains('pub required_research: Option<ModelInventoryItemId>,'), isTrue);
      expect(foryCode.contains('fn parse_f32_parts<const N: usize>'), isTrue);
      expect(foryCode.contains('#[serde(rename'), isFalse);
      expect(foryCode.contains('row_map.get("BasePrice1947")'), isTrue);
      expect(foryCode.contains("pub fn required_research<'a>(&self, root: &'a ModelRoot) -> Option<&'a ModelInventoryItem>"), isTrue);

      // 2. useSerde=true emits #[serde(rename = "...")]
      final serdeGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_serde'
        ..fileExtension = 'rs'
        ..useBevyMath = false
        ..useGlam = false
        ..useSerde = true
        ..useFory = true;

      final serdeResult = await GeneratorRustRunner().execute(tempDir.path, dbModel, serdeGen, additionalInfo);
      expect(serdeResult.success, isTrue, reason: serdeResult.error);

      final serdeCode = File('${tempDir.path}/model_serde.rs').readAsStringSync();
      expect(serdeCode.contains('#[serde(rename = "BasePrice1947")]'), isTrue);
      expect(serdeCode.contains('#[serde(rename = "DisplayName")]'), isTrue);
      expect(serdeCode.contains('#[serde(rename = "RequiredResearch")]'), isTrue);

      // 3. TablesList snake_case + Fory proxies with glam and bevy_math
      dbModel.tables.add(TableMetaEntity()
        ..id = 'BaseBuildings'
        ..classId = 'InventoryItem');
      itemClass.fields.add(ClassMetaFieldDescription()
        ..id = 'Pos'
        ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2));
      itemClass.fields.add(ClassMetaFieldDescription()
        ..id = 'Bounds'
        ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.rectangle));
      itemClass.fields.add(ClassMetaFieldDescription()
        ..id = 'GridCells'
        ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.list)
        ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2Int));
      itemClass.fields.add(ClassMetaFieldDescription()
        ..id = 'Anchors'
        ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.dictionary)
        ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string)
        ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2));
      dbModel.cache.invalidate();

      final glamForyGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_glam_fory'
        ..fileExtension = 'rs'
        ..useBevyMath = false
        ..useGlam = true
        ..useSerde = true
        ..useFory = true;

      final glamForyRes = await GeneratorRustRunner().execute(tempDir.path, dbModel, glamForyGen, additionalInfo);
      expect(glamForyRes.success, isTrue, reason: glamForyRes.error);
      final glamForyCode = File('${tempDir.path}/model_glam_fory.rs').readAsStringSync();
      expect(glamForyCode.contains('#[serde(rename = "BaseBuildings")]'), isTrue);
      expect(glamForyCode.contains('pub base_buildings: Vec<ModelInventoryItem>,'), isTrue);
      expect(glamForyCode.contains('#[fory(target = Vec2)]\npub struct Vec2Fory'), isTrue);
      expect(glamForyCode.contains('impl fory::Serializer for Vec4Fory'), isTrue);
      expect(glamForyCode.contains('#[fory(with = Vec2Fory)]\n    pub min: Vec2,'), isTrue);
      expect(glamForyCode.contains('#[fory(with = Vec2Fory)]\n    pub pos: Vec2,'), isTrue);
      expect(glamForyCode.contains('#[fory(list(element(with = IVec2Fory)))]\n    pub grid_cells: Vec<IVec2>,'), isTrue);
      expect(glamForyCode.contains('#[fory(map(value(with = Vec2Fory)))]\n    pub anchors: std::collections::HashMap<String, Vec2>,'), isTrue);
      expect(glamForyCode.contains('pub bounds: Rect,'), isTrue);

      final bevyForyGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_bevy_fory'
        ..fileExtension = 'rs'
        ..useBevyMath = true
        ..useGlam = false
        ..useSerde = false
        ..useFory = true;

      final bevyForyRes = await GeneratorRustRunner().execute(tempDir.path, dbModel, bevyForyGen, additionalInfo);
      expect(bevyForyRes.success, isTrue, reason: bevyForyRes.error);
      final bevyForyCode = File('${tempDir.path}/model_bevy_fory.rs').readAsStringSync();
      expect(bevyForyCode.contains('#[fory(target = Rect)]\npub struct RectFory'), isTrue);
      expect(bevyForyCode.contains('#[fory(with = RectFory)]\n    pub bounds: Rect,'), isTrue);
      expect(bevyForyCode.contains('impl fory::Serializer for Vec4Fory'), isTrue);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('embedData generates JSON-free Create()/create() code for Rust, C#, and Java', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_embed_test_');
    try {
      final dbModel = DbModel();
      dbModel.classes.clear();
      dbModel.tables.clear();

      final rarityEnum = ClassMetaEntityEnum()
        ..id = 'Rarity'
        ..autoByFile = true
        ..values = [
          EnumValue()
            ..id = 'Common'
            ..description = 'icons/common.png',
          EnumValue()
            ..id = 'Rare'
            ..description = 'icons/rare.png',
        ];

      final statClass = ClassMetaEntity()
        ..id = 'StatBonus'
        ..classType = ClassType.valueType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'Name'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
          ClassMetaFieldDescription()
            ..id = 'Value'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
        ];

      final itemClass = ClassMetaEntity()
        ..id = 'Item'
        ..classType = ClassType.referenceType
        ..exportList = true
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'Title'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
          ClassMetaFieldDescription()
            ..id = 'Power'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'Active'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.bool),
          ClassMetaFieldDescription()
            ..id = 'Rarity'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Rarity'),
          ClassMetaFieldDescription()
            ..id = 'Pos'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.vector2),
          ClassMetaFieldDescription()
            ..id = 'Tint'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.color),
          ClassMetaFieldDescription()
            ..id = 'Tags'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.list)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
          ClassMetaFieldDescription()
            ..id = 'Counts'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.dictionary)
            ..keyTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.int),
          ClassMetaFieldDescription()
            ..id = 'Bonuses'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.listInline)
            ..valueTypeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'StatBonus'),
          ClassMetaFieldDescription()
            ..id = 'UpgradeTo'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'Item'),
        ];

      final itemsTable = TableMetaEntity()
        ..id = 'Items'
        ..classId = 'Item'
        ..exportList = true
        ..rows = [
          DataTableRow()
            ..id = 'sword_1'
            ..values = [
              DataTableCellValue.simple('Iron Sword'),
              DataTableCellValue.simple(10),
              DataTableCellValue.simple(true),
              DataTableCellValue.simple('Common'),
              DataTableCellValue.simple('1.5;2.5'),
              DataTableCellValue.simple(0xFFFF0000),
              DataTableCellValue.list(['melee', 'starter']),
              DataTableCellValue.list([DataTableCellDictionaryItem.values(key: 'str', value: 5)]),
              DataTableCellValue.list([DataTableCellListInlineItem.values(values: ['ATK', 3])]),
              DataTableCellValue.simple('sword_2'),
            ],
          DataTableRow()
            ..id = 'sword_2'
            ..values = [
              DataTableCellValue.simple('Steel Sword'),
              DataTableCellValue.simple(25),
              DataTableCellValue.simple(false),
              DataTableCellValue.simple('Rare'),
              DataTableCellValue.simple('0;0'),
              DataTableCellValue.simple(0xFF00FF00),
              DataTableCellValue.list([]),
              DataTableCellValue.list([]),
              DataTableCellValue.list([]),
              DataTableCellValue.simple(''),
            ],
        ];

      dbModel.classes.addAll([rarityEnum, statClass, itemClass]);
      dbModel.tables.add(itemsTable);
      dbModel.cache.invalidate();

      final additionalInfo = GeneratorAdditionalInformation(
        date: '2026-12-30T00:00:00Z',
        user: 'test_user',
      );

      // 1. Rust embedData
      final rustGen = GeneratorRust()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'model_embed'
        ..fileExtension = 'rs'
        ..useBevyMath = false
        ..useGlam = false
        ..useSerde = false
        ..useFory = false
        ..embedData = true;
      final rustRes = await GeneratorRustRunner().execute(tempDir.path, dbModel, rustGen, additionalInfo);
      expect(rustRes.success, isTrue, reason: rustRes.error);
      final rustCode = File('${tempDir.path}/model_embed.rs').readAsStringSync();
      expect(rustCode.contains('serde_json'), isFalse);
      expect(rustCode.contains('ParserContext'), isFalse);
      expect(rustCode.contains('parse_with_context'), isFalse);
      expect(rustCode.contains('pub fn create() -> Self'), isTrue);
      expect(rustCode.contains('"Iron Sword".to_string()'), isTrue);
      expect(rustCode.contains('ModelRarity::Common'), isTrue);
      expect(rustCode.contains('Some(ModelItemId::new(1))'), isTrue);
      expect(rustCode.contains('ModelStatBonus { name: "ATK".to_string(), value: 3 }'), isTrue);
      expect(rustCode.contains('icons/common.png'), isTrue);

      // 2. C# embedData
      final csGen = GeneratorCsharp()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelEmbed'
        ..fileExtension = 'cs'
        ..embedData = true;
      final csRes = await GeneratorCsharpRunner().execute(tempDir.path, dbModel, csGen, additionalInfo);
      expect(csRes.success, isTrue, reason: csRes.error);
      final csCode = File('${tempDir.path}/ModelEmbed.cs').readAsStringSync();
      expect(csCode.contains('Newtonsoft.Json'), isFalse);
      expect(csCode.contains('System.Text.Json'), isFalse);
      expect(csCode.contains('GceditorJsonParser'), isFalse);
      expect(csCode.contains('public class CacheRoot'), isTrue);
      expect(csCode.contains('public class CacheRootItem<TKey, TValue>'), isTrue);
      expect(csCode.contains('public static ModelRoot Create('), isTrue);
      expect(csCode.contains('new ModelItem { Id = "sword_1", IsGlobal = true }'), isTrue);
      expect(csCode.contains('new ModelStatBonus { Id = "sword_1#000", IsGlobal = false, Name = "ATK", Value = 3 }'), isTrue);
      expect(csCode.contains('r_0_0.Title = "Iron Sword";'), isTrue);
      expect(csCode.contains('r_0_0.UpgradeTo = r_0_1;'), isTrue);
      expect(csCode.contains('icons/common.png'), isTrue);

      final csJsonGen = GeneratorCsharp()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelJson'
        ..fileExtension = 'cs'
        ..embedData = false;
      final csJsonRes = await GeneratorCsharpRunner().execute(tempDir.path, dbModel, csJsonGen, additionalInfo);
      expect(csJsonRes.success, isTrue, reason: csJsonRes.error);
      final csJsonCode = File('${tempDir.path}/ModelJson.cs').readAsStringSync();
      expect(csJsonCode.contains('value is JsonElement element && element.ValueKind == JsonValueKind.Array'), isTrue);
      expect(csJsonCode.contains('public class CacheRoot'), isTrue);

      // 3. Java embedData
      final javaGen = GeneratorJava()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelEmbed'
        ..fileExtension = 'java'
        ..embedData = true;
      final javaRes = await GeneratorJavaRunner().execute(tempDir.path, dbModel, javaGen, additionalInfo);
      expect(javaRes.success, isTrue, reason: javaRes.error);
      final javaCode = File('${tempDir.path}/ModelEmbed.java').readAsStringSync();
      expect(javaCode.contains('com.fasterxml.jackson'), isFalse);
      expect(javaCode.contains('ObjectMapper'), isFalse);
      expect(javaCode.contains('GceditorJsonParser'), isFalse);
      expect(javaCode.contains('public static ModelRoot Create('), isTrue);
      expect(javaCode.contains('r_0_0.Title = "Iron Sword";'), isTrue);
      expect(javaCode.contains('r_0_0.UpgradeTo = r_0_1;'), isTrue);
      expect(javaCode.contains('icons/common.png'), isTrue);

      // 4. GDScript embedData
      final gdGen = GeneratorGdscript()
        ..prefix = 'Model'
        ..postfix = ''
        ..fileName = 'ModelEmbed'
        ..fileExtension = 'gd'
        ..embedData = true;
      final gdRes = await GeneratorGdscriptRunner().execute(tempDir.path, dbModel, gdGen, additionalInfo);
      expect(gdRes.success, isTrue, reason: gdRes.error);
      final gdCode = File('${tempDir.path}/ModelEmbed.gd').readAsStringSync();
      expect(gdCode.contains('JSON.parse_string'), isFalse);
      expect(gdCode.contains('class ParserContext'), isFalse);
      expect(gdCode.contains('static func parse('), isFalse);
      expect(gdCode.contains('static func create(root: ModelRoot = null) -> ModelRoot:'), isTrue);
      expect(gdCode.contains('r_0_0.Title = "Iron Sword"'), isTrue);
      expect(gdCode.contains('r_0_0.UpgradeTo = r_0_1'), isTrue);
      expect(gdCode.contains('ModelRarity.Common'), isTrue);
      expect(gdCode.contains('icons/common.png'), isTrue);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Rust generator renames typed row-ID struct to RowId when item-reference enum <Class>Id exists', () async {
    final tempDir = Directory.systemTemp.createTempSync('gceditor_rowid_collision_');
    try {
      final dbModel = DbModel();
      dbModel.classes.clear();
      dbModel.tables.clear();

      final familyEnum = ClassMetaEntityEnum()
        ..id = 'WeaponFamilyId'
        ..values = [
          EnumValue()..id = 'Rifle',
          EnumValue()..id = 'Pistol',
        ];

      final familyClass = ClassMetaEntity()
        ..id = 'WeaponFamily'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'Name'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.string),
        ];

      final weaponClass = ClassMetaEntity()
        ..id = 'Weapon'
        ..classType = ClassType.referenceType
        ..fields = [
          ClassMetaFieldDescription()
            ..id = 'Family'
            ..typeInfo = ClassFieldDescriptionDataInfo.fromData(type: ClassFieldType.reference, classId: 'WeaponFamily'),
        ];

      dbModel.classes.addAll([familyEnum, familyClass, weaponClass]);
      dbModel.tables.addAll([
        TableMetaEntity()
          ..id = 'WeaponFamilies'
          ..classId = 'WeaponFamily'
          ..rows = [
            DataTableRow()
              ..id = 'Rifle'
              ..values = [DataTableCellValue.simple('Rifle')],
          ],
        TableMetaEntity()
          ..id = 'Weapons'
          ..classId = 'Weapon'
          ..rows = [
            DataTableRow()
              ..id = 'ak47'
              ..values = [DataTableCellValue.simple('Rifle')],
          ],
      ]);
      dbModel.cache.invalidate();

      final additionalInfo = GeneratorAdditionalInformation(date: '2026-12-30T00:00:00Z', user: 'test_user');

      for (final embed in [false, true]) {
        final rustGen = GeneratorRust()
          ..prefix = 'Model'
          ..postfix = ''
          ..fileName = embed ? 'model_embed' : 'model_json'
          ..fileExtension = 'rs'
          ..useBevyMath = false
          ..useGlam = false
          ..useSerde = false
          ..useFory = false
          ..embedData = embed;
        final res = await GeneratorRustRunner().execute(tempDir.path, dbModel, rustGen, additionalInfo);
        expect(res.success, isTrue, reason: res.error);
        final code = File('${tempDir.path}/${rustGen.fileName}.rs').readAsStringSync();
        expect(code.contains('pub enum ModelWeaponFamilyId {'), isTrue);
        expect(code.contains('pub struct ModelWeaponFamilyId {'), isFalse);
        expect(code.contains('pub struct ModelWeaponFamilyRowId {'), isTrue);
        expect(code.contains('pub family: Option<ModelWeaponFamilyRowId>,'), isTrue);
        expect(code.contains('ModelWeaponFamilyRowId::new('), isTrue);
      }
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });
}


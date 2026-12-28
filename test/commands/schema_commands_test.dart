import 'package:flutter_test/flutter_test.dart';
import 'package:gceditor/model/db/class_field_description_data_info.dart';
import 'package:gceditor/model/db/class_meta_entity.dart';
import 'package:gceditor/model/db/class_meta_entity_enum.dart';
import 'package:gceditor/model/db/db_model.dart';
import 'package:gceditor/model/db/db_model_shared.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_add_new_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_delete_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_edit_enum_value.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_class_field.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_class_interface.dart';
import 'package:gceditor/model/db_cmd/db_cmd_reorder_enum.dart';

import 'command_test_utils.dart';

void main() {
  late DbModel model;
  setUp(() => model = buildModel());

  test('The test model is consistent', () => checkIntegrity(model));

  group('addNewClass, deleteClass', () {
    test('class, enum and group can be added to the root and to a group', () {
      for (final type in [ClassMetaType.$class, ClassMetaType.$enum, ClassMetaType.$group]) {
        expectWorks(model, DbCmdAddNewClass.fromType(entityId: 'Root_${type.name.substring(1)}', type: type, index: 1, parentId: null));
        expectWorks(model, DbCmdAddNewClass.fromType(entityId: 'Nested_${type.name.substring(1)}', type: type, index: null, parentId: 'Classes'));
      }
    });

    test('invalid arguments are rejected', () {
      DbCmdAddNewClass add(String id, {int? index, String? parent}) =>
          DbCmdAddNewClass.fromType(entityId: id, type: ClassMetaType.$class, index: index, parentId: parent);
      expectRejected(model, add('Item'), 'already exists');
      expectRejected(model, add('Items'), 'already exists'); // ids are shared with tables
      for (final id in ['', 'A', '1abc', 'with space', 'with-dash']) //
        expectRejected(model, add(id), 'is invalid');
      expectRejected(model, add('New', index: -1));
      expectRejected(model, add('New', index: 100));
      expectRejected(model, add('New', parent: 'Missing'), 'does not exist');
      expectRejected(model, add('New', parent: 'Item'), 'is not a group');
    });

    test('an unused class can be deleted, a used one can not', () {
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'Missing'));
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'Classes'), 'is not empty');
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'Weapon'), 'is used in table');
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'Kind'), 'is used in class');
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'Loot'), 'is used in class');
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'INamed'), 'is used in class');
      expectWorks(model, DbCmdDeleteClass.values(entityId: 'IRare'));
    });

    test('a parent class can not be deleted', () {
      // "Base" is not used in tables and fields, only as a parent of "Item"
      expectRejected(model, DbCmdDeleteClass.values(entityId: 'Base'), 'Item');
    });
  });

  group('addClassField', () {
    test('the field is added to the tables of the class and of all its subclasses', () {
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Base', index: 0, field: field('weight', ClassFieldType.float, defaultValue: '2.5')));
      for (final id in ['Potion', 'Scroll', 'Gem', 'Sword', 'Bow']) //
        expect(valueOf(model, id, 'weight'), 2.5);
      expect(valueOf(model, 'Sword', 'damage'), 10.5);
    });

    test('a field of an interface is added to the subclasses of the implementing classes', () {
      // "Item" and "Weapon" get "INamed" through their parent class "Base"
      expectWorks(model, DbCmdAddClassField.values(entityId: 'INamed', index: 1, field: field('hint', ClassFieldType.string, defaultValue: 'h')));
      expect(valueOf(model, 'Potion', 'hint'), 'h');
      expect(valueOf(model, 'Sword', 'hint'), 'h');
      expect(valueOf(model, 'Sword', 'level'), 5);
    });

    test('a field of a class used in listInline is added to the inner values', () {
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Loot', index: 1, field: field('chance', ClassFieldType.float, defaultValue: '0.5')));
      expect(valueOf(model, 'Potion', 'loot'), [
        {'vs': [10, 0.5, 'Aa']},
        {'vs': [20, 0.5, 'Bb']}
      ]);
    });

    test('a field of a class used in listInline is added once even if the class has subclasses', () {
      expectWorks(model, DbCmdAddNewClass.fromType(entityId: 'SpecialLoot', type: ClassMetaType.$class, index: 0, parentId: null));
      model.cache.getClass<ClassMetaEntity>('Loot')!.classType = ClassType.referenceType;
      expectWorks(model, DbCmdEditClass.values(entityId: 'SpecialLoot', editParentClassId: true, parentClassId: 'Loot'));
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Loot', index: 0, field: field('chance', ClassFieldType.int)));
      expect(valueOf(model, 'Gem', 'loot'), [
        {'vs': [0, 30, 'Cc']}
      ]);
    });

    test('default values of a new column are independent in every row', () {
      final loot = field('extra', ClassFieldType.listInline, value: typeOf(ClassFieldType.reference, 'Loot'), defaultValue: '[{"vs":["5","Bb"]}]');
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Item', index: 0, field: loot));
      // modifies the inner values in place
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Loot', index: 0, field: field('chance', ClassFieldType.int, defaultValue: '9')));
      for (final id in ['Potion', 'Scroll', 'Gem', 'Sword']) {
        expect(valueOf(model, id, 'extra'), [
          {'vs': [9, 5, 'Bb']}
        ]);
      }
    });

    test('invalid arguments are rejected', () {
      DbCmdAddClassField add(String classId, String id, {int index = 0, ClassFieldType type = ClassFieldType.int}) => DbCmdAddClassField.values(
          entityId: classId, index: index, field: field(id, type, value: type == ClassFieldType.list ? typeOf(ClassFieldType.int) : null));
      expectRejected(model, add('Missing', 'abc'));
      expectRejected(model, add('Kind', 'abc'), 'is not a class');
      expectRejected(model, add('Item', '1'), 'is invalid');
      expectRejected(model, add('Item', 'abc', index: -1));
      expectRejected(model, add('Item', 'abc', index: 6));
      expectRejected(model, add('Item', 'kind'), 'already exists');
      expectRejected(model, add('Item', 'level'), 'already exists'); // inherited
      expectRejected(model, add('Item', 'damage'), 'already exists'); // declared in a subclass
      expectRejected(model, add('INamed', 'damage'), 'already exists'); // declared in a subclass of an implementing class
      expectRejected(model, add('Loot', 'abc', type: ClassFieldType.list)); // listInline can not contain collections
    });
  });

  group('deleteClassField', () {
    test('values are deleted from all tables and restored by undo', () {
      for (final (classId, fieldId) in [('Base', 'level'), ('INamed', 'title'), ('Item', 'loot'), ('Item', 'prices'), ('Weapon', 'damage')]) //
        expectWorks(model, DbCmdDeleteClassField.values(entityId: classId, fieldId: fieldId));
      expect(valuesOf(model, 'Sword'), ['Potion', 'Aa', []]);
    });

    test('undo restores the inner values of listInline', () {
      expectWorks(model, DbCmdDeleteClassField.values(entityId: 'Loot', fieldId: 'amount'));
      expect(valueOf(model, 'Potion', 'loot'), [
        {'vs': ['Aa']},
        {'vs': ['Bb']}
      ]);
    });

    test('undo restores the inner values of every column that uses the class', () {
      final second = field('loot2', ClassFieldType.listInline, value: typeOf(ClassFieldType.reference, 'Loot'), defaultValue: '[{"vs":["77","Cc"]}]');
      expectWorks(model, DbCmdAddClassField.values(entityId: 'Item', index: 0, field: second));
      expectWorks(model, DbCmdDeleteClassField.values(entityId: 'Loot', fieldId: 'amount'));
    });

    test('invalid arguments are rejected', () {
      expectRejected(model, DbCmdDeleteClassField.values(entityId: 'Missing', fieldId: 'level'));
      expectRejected(model, DbCmdDeleteClassField.values(entityId: 'Kind', fieldId: 'level'));
      expectRejected(model, DbCmdDeleteClassField.values(entityId: 'Item', fieldId: 'level')); // inherited
    });
  });

  group('editClassField', () {
    DbCmdEditClassField edit(
      String classId,
      String fieldId, {
      String? newId,
      ClassFieldDescriptionDataInfo? type,
      ClassFieldDescriptionDataInfo? key,
      ClassFieldDescriptionDataInfo? value,
      String? defaultValue,
    }) =>
        DbCmdEditClassField.values(
            entityId: classId, fieldId: fieldId, newId: newId, newType: type, newKeyType: key, newValueType: value, newDefaultValue: defaultValue);

    test('simple properties', () {
      expectWorks(model, DbCmdEditClassField.values(entityId: 'Item', fieldId: 'kind', newDescription: 'text', newIsUniqueValue: true, newToExportValue: false));
      expectWorks(model, edit('Weapon', 'damage', newId: 'power'));
      expect(valueOf(model, 'Sword', 'power'), 10.5);
    });

    test('values are converted when the type is changed', () {
      expectWorks(model, edit('Base', 'level', type: typeOf(ClassFieldType.string)));
      expect(valueOf(model, 'Sword', 'level'), '5');
      expectWorks(model, edit('Base', 'level', type: typeOf(ClassFieldType.float), defaultValue: '0'));
      expect(valueOf(model, 'Sword', 'level'), 5.0);
      expectWorks(model, edit('Other', 'level', type: typeOf(ClassFieldType.int), defaultValue: '7'));
      expect([valueOf(model, 'OtherA', 'level'), valueOf(model, 'OtherB', 'level')], [12, 7]);
    });

    test('collections can be converted to other types and back by undo', () {
      final string = typeOf(ClassFieldType.string);
      final int = typeOf(ClassFieldType.int);
      final loot = typeOf(ClassFieldType.reference, 'Loot');
      final variants = <(ClassFieldType, ClassFieldDescriptionDataInfo?, ClassFieldDescriptionDataInfo?)>[
        (ClassFieldType.int, null, null),
        (ClassFieldType.string, null, null),
        (ClassFieldType.list, null, string),
        (ClassFieldType.set, null, int),
        (ClassFieldType.dictionary, string, int),
        (ClassFieldType.listInline, null, loot),
        (ClassFieldType.vector2, null, null),
      ];
      for (final fieldId in ['tags', 'prices', 'loot', 'kind']) {
        for (final (type, key, value) in variants) {
          model = buildModel();
          expectWorks(model, edit('Item', fieldId, type: typeOf(type), key: key, value: value, defaultValue: ''));
        }
      }
    });

    test('values that do not fit the new type are replaced by the default', () {
      const values = ['99999999999', 'NaN', 'Infinity', '-Infinity', '1e400', ''];
      for (final type in [ClassFieldType.int, ClassFieldType.long, ClassFieldType.float, ClassFieldType.double, ClassFieldType.bool, ClassFieldType.color, ClassFieldType.date]) {
        for (final value in values) {
          model = buildModel();
          model.cache.getTableRow('OtherA')!.row.values[0] = simple(value);
          expectWorks(model, edit('Other', 'level', type: typeOf(type)));
        }
      }
    });

    test('changing only the default value keeps the existing values', () {
      expectWorks(model, edit('Base', 'level', defaultValue: '50'));
      expect(valueOf(model, 'Sword', 'level'), 5);
      expectWorks(model, edit('Item', 'loot', defaultValue: '[{"vs":["1","Cc"]}]'));
      expect(valueOf(model, 'Potion', 'loot'), hasLength(2));
      expect(valueOf(model, 'Scroll', 'loot'), isEmpty);
    });

    test('type of a field of a class used in listInline', () {
      expectWorks(model, edit('Loot', 'amount', type: typeOf(ClassFieldType.string)));
      expect(valueOf(model, 'Potion', 'loot')[0], {'vs': ['10', 'Aa']});
      expectWorks(model, edit('Loot', 'amount', newId: 'count', type: typeOf(ClassFieldType.vector2), defaultValue: ''));
      expect(valueOf(model, 'Potion', 'loot')[0]['vs'][0], startsWith('x:0'));
    });

    test('invalid arguments are rejected', () {
      final int = typeOf(ClassFieldType.int);
      final loot = typeOf(ClassFieldType.reference, 'Loot');
      expectRejected(model, edit('Missing', 'level', newId: 'abc'));
      expectRejected(model, edit('Kind', 'level', newId: 'abc'));
      expectRejected(model, edit('Item', 'missing', newId: 'abc'));
      expectRejected(model, edit('Base', 'level', newId: '1'));
      expectRejected(model, edit('Base', 'level', newId: 'title'));
      expectRejected(model, edit('Base', 'level', newId: 'damage')); // declared in a subclass
      expectRejected(model, edit('INamed', 'title', newId: 'damage')); // declared in a subclass of an implementing class
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.undefined)));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.reference)));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.reference, 'Missing'), defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.reference, 'Classes'), defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.list), defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.list), value: typeOf(ClassFieldType.reference, 'Missing'), defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.list), value: typeOf(ClassFieldType.list), defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.dictionary), value: int, defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.dictionary), key: typeOf(ClassFieldType.text), value: int, defaultValue: ''));
      expectRejected(model, edit('Base', 'level', type: typeOf(ClassFieldType.listInline), value: int, defaultValue: ''));
      for (final classId in ['Missing', 'Kind', 'INamed', 'Weapon', 'Base'])
        expectRejected(model, edit('Weapon', 'damage', type: typeOf(ClassFieldType.listInline), value: typeOf(ClassFieldType.reference, classId), defaultValue: ''));
      expectRejected(model, edit('Loot', 'amount', type: typeOf(ClassFieldType.list), value: int, defaultValue: '')); // used in listInline
      expectRejected(model, edit('Other', 'note', type: typeOf(ClassFieldType.listInline), value: typeOf(ClassFieldType.reference, 'Other'), defaultValue: '')); // itself
      expectRejected(model, edit('Item', 'loot', type: typeOf(ClassFieldType.listInline), value: loot, defaultValue: '[{"vs":["1"]}]'));
    });

    test('invalid default values are rejected', () {
      const invalidValues = {
        ClassFieldType.bool: ['abc', '2'],
        ClassFieldType.int: ['abc', '99999999999', 'NaN', 'Infinity'],
        ClassFieldType.long: ['abc', 'NaN'],
        ClassFieldType.float: ['abc', 'NaN', 'Infinity'],
        ClassFieldType.double: ['abc', 'NaN', '-Infinity'],
        ClassFieldType.color: ['abc', '-1', '4294967296'],
        ClassFieldType.date: ['abc', '2020-01-01'],
        ClassFieldType.duration: ['abc'],
        ClassFieldType.vector2: ['abc', 'x:1'],
        ClassFieldType.vector3Int: ['x:1.5 y:1 z:1'],
        ClassFieldType.rectangle: ['x:1 y:1'],
      };
      for (final MapEntry(key: type, value: values) in invalidValues.entries) {
        for (final value in values) //
          expectRejected(model, edit('Base', 'level', type: typeOf(type), defaultValue: value), 'Incorrect default value');
      }
    });

    test('valid default values of all types are used for the new rows', () {
      const values = {
        ClassFieldType.bool: ('true', 1),
        ClassFieldType.int: ('-5', -5),
        ClassFieldType.long: ('99999999999', 99999999999),
        ClassFieldType.float: ('1.5', 1.5),
        ClassFieldType.string: ('abc', 'abc'),
        ClassFieldType.color: ('4294901760', 4294901760),
        ClassFieldType.date: ('2020.01.02 03:04', '2020.01.02 03:04'),
        ClassFieldType.duration: ('1d 5s', '1d 5s'),
        ClassFieldType.vector2Int: ('x:1 y:2', 'x:1 y:2'),
      };
      for (final MapEntry(key: type, value: (text, expected)) in values.entries) {
        model = buildModel();
        expectWorks(model, edit('Base', 'level', type: typeOf(type), defaultValue: text));
        final field = model.cache.getField('level', model.cache.getClass('Base'))!;
        expect(model.cache.getDefaultValue(field).toJson(), expected);
      }
    });
  });

  group('editClass', () {
    test('parent can be removed and set for a class whose subclasses have tables', () {
      expectWorks(model, DbCmdEditClass.values(entityId: 'Item', editParentClassId: true, parentClassId: null));
      expect(valueOf(model, 'Sword', 'damage'), 10.5);
      expect(valuesOf(model, 'Sword'), hasLength(6));
      expectWorks(model, DbCmdEditClass.values(entityId: 'Item', editParentClassId: true, parentClassId: 'Base'));
      expect(valueOf(model, 'Sword', 'level'), 1);
    });

    test('class type', () {
      expectWorks(model, DbCmdEditClass.values(entityId: 'Other', classType: ClassType.valueType));
      expectWorks(model, DbCmdAddNewClass.fromType(entityId: 'Child', type: ClassMetaType.$class, index: 0, parentId: null));
      expectWorks(model, DbCmdEditClass.values(entityId: 'Child', editParentClassId: true, parentClassId: 'Base'));
      // an interface can not have a parent, so it is removed and has to be restored by undo
      expectWorks(model, DbCmdEditClass.values(entityId: 'Child', classType: ClassType.interface));
      expect(model.cache.getClass<ClassMetaEntity>('Child')!.parent, isNull);
    });

    test('export flag does not affect the data modified later', () {
      final command = DbCmdEditClass.values(entityId: 'Item', exportList: true);
      final undo = command.createUndoCmd(model);
      expect(command.execute(model).success, isTrue);
      model.cache.getTableRow('Potion')!.row.values[1] = simple(100); // changed by another user
      expect(undo.execute(model).success, isTrue);
      expect(valueOf(model, 'Potion', 'level'), 100);
    });

    test('invalid arguments are rejected', () {
      DbCmdEditClass parent(String id, String? parentId) => DbCmdEditClass.values(entityId: id, editParentClassId: true, parentClassId: parentId);
      expectRejected(model, DbCmdEditClass.values(entityId: 'Missing', exportList: true));
      expectRejected(model, DbCmdEditClass.values(entityId: 'Kind', exportList: true));
      expectRejected(model, parent('Base', 'Base')); // itself
      expectRejected(model, parent('Base', 'Weapon')); // cycle
      expectRejected(model, parent('Base', 'Missing'));
      expectRejected(model, parent('Base', 'Kind'));
      expectRejected(model, parent('Base', 'INamed'));
      expectRejected(model, parent('Base', 'Loot')); // valueType
      expectRejected(model, parent('Loot', 'Other')); // used in listInline
      expectRejected(model, parent('INamed', 'Other')); // interface
      expectRejected(model, parent('Other', 'Base'), 'level'); // the same field
      expectRejected(model, DbCmdEditClass.values(entityId: 'Item', classType: ClassType.valueType));
      expectRejected(model, DbCmdEditClass.values(entityId: 'Item', classType: ClassType.interface));
      expectRejected(model, DbCmdEditClass.values(entityId: 'Loot', classType: ClassType.interface));
      expectRejected(model, DbCmdEditClass.values(entityId: 'INamed', classType: ClassType.referenceType));
    });

    test('valueType can not get a parent', () {
      expectWorks(model, DbCmdAddNewClass.fromType(entityId: 'Struct', type: ClassMetaType.$class, index: 0, parentId: null));
      expectWorks(model, DbCmdEditClass.values(entityId: 'Struct', classType: ClassType.valueType));
      expectRejected(model, DbCmdEditClass.values(entityId: 'Struct', editParentClassId: true, parentClassId: 'Base'));
    });

    test('fields of the interfaces are checked against the new parent', () {
      expectWorks(model, DbCmdAddNewClass.fromType(entityId: 'Child', type: ClassMetaType.$class, index: 0, parentId: null));
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Child', index: 0, interfaceId: 'INamed'));
      // it is the same field, because "Base" implements the same interface
      expectWorks(model, DbCmdEditClass.values(entityId: 'Child', editParentClassId: true, parentClassId: 'Base'));
      expectWorks(model, DbCmdEditClass.values(entityId: 'Child', editParentClassId: true, parentClassId: null));
      expectWorks(model, DbCmdAddClassField.values(entityId: 'INamed', index: 0, field: field('note', ClassFieldType.int)));
      expectRejected(model, DbCmdEditClass.values(entityId: 'Child', editParentClassId: true, parentClassId: 'Other'), 'note');
    });
  });

  group('interfaces', () {
    test('can be added, replaced, reordered and deleted when subclasses have tables', () {
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Base', index: 1, interfaceId: 'IRare'));
      expect([valueOf(model, 'Potion', 'rarity'), valueOf(model, 'Sword', 'rarity')], [3, 3]);
      expect(valueOf(model, 'Sword', 'damage'), 10.5);
      expectWorks(model, DbCmdReorderClassInterface.values(entityId: 'Base', indexFrom: 0, indexTo: 2));
      expect(valuesOf(model, 'Sword').take(3), [3, 'Sword', 5]);
      expectWorks(model, DbCmdReorderClassInterface.values(entityId: 'Base', indexFrom: 1, indexTo: 0));
      expectWorks(model, DbCmdDeleteClassInterface.values(entityId: 'Base', index: 1));
      expectWorks(model, DbCmdEditClassInterface.values(entityId: 'Base', index: 0, interfaceId: 'IRare'));
      expect(valuesOf(model, 'Sword').take(2), [3, 5]);
    });

    test('an empty slot can be added and filled later', () {
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Weapon', index: 0, interfaceId: null));
      expectWorks(model, DbCmdEditClassInterface.values(entityId: 'Weapon', index: 0, interfaceId: 'IRare'));
      expect(valueOf(model, 'Bow', 'rarity'), 3);
      expectWorks(model, DbCmdEditClassInterface.values(entityId: 'Weapon', index: 0, interfaceId: null));
      expectWorks(model, DbCmdDeleteClassInterface.values(entityId: 'Weapon', index: 0));
    });

    test('values of a new column are independent in every row', () {
      expectWorks(model, DbCmdAddClassField.values(entityId: 'IRare', index: 0, field: field('bonus', ClassFieldType.listInline, value: typeOf(ClassFieldType.reference, 'Loot'), defaultValue: '[{"vs":["5","Bb"]}]')));
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Base', index: 1, interfaceId: 'IRare'));
      expectWorks(model, DbCmdDeleteClassField.values(entityId: 'Loot', fieldId: 'kind'));
      expect(valueOf(model, 'Gem', 'bonus'), [
        {'vs': [5]}
      ]);
    });

    test('invalid arguments are rejected', () {
      DbCmdAddClassInterface add(String id, String? interfaceId, {int index = 0}) =>
          DbCmdAddClassInterface.values(entityId: id, index: index, interfaceId: interfaceId);
      expectRejected(model, add('Missing', 'IRare'));
      expectRejected(model, add('Kind', 'IRare'));
      expectRejected(model, add('Item', 'Missing'));
      expectRejected(model, add('Item', 'Other')); // not an interface
      expectRejected(model, add('Item', 'IRare', index: 1));
      expectRejected(model, add('Item', 'IRare', index: -1));
      expectRejected(model, add('Loot', 'IRare')); // used in listInline
      expectRejected(model, add('Base', 'INamed', index: 1)); // already there
      expectRejected(model, add('INamed', 'INamed'));
      expectRejected(model, DbCmdDeleteClassInterface.values(entityId: 'Base', index: 1));
      expectRejected(model, DbCmdEditClassInterface.values(entityId: 'Base', index: 1, interfaceId: 'IRare'));
      expectRejected(model, DbCmdReorderClassInterface.values(entityId: 'Base', indexFrom: 0, indexTo: 0));
      expectRejected(model, DbCmdReorderClassInterface.values(entityId: 'Base', indexFrom: 0, indexTo: 2));
      expectRejected(model, DbCmdReorderClassInterface.values(entityId: 'Base', indexFrom: 1, indexTo: 0));
    });

    test('interfaces can not form a cycle', () {
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'IRare', index: 0, interfaceId: 'INamed'));
      expectRejected(model, DbCmdAddClassInterface.values(entityId: 'INamed', index: 0, interfaceId: 'IRare'));
    });

    test('a field added to an interface that is inherited twice is not duplicated', () {
      expectWorks(model, DbCmdDeleteClassField.values(entityId: 'INamed', fieldId: 'title'));
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Item', index: 0, interfaceId: 'INamed')); // "Base" implements it too
      expectWorks(model, DbCmdAddClassField.values(entityId: 'INamed', index: 0, field: field('hint', ClassFieldType.int, defaultValue: '4')));
      expect(valueOf(model, 'Sword', 'hint'), 4);
      expect(valueOf(model, 'Sword', 'level'), 5);
    });

    test('the same interface can be inherited in several ways without duplicating its fields', () {
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Item', index: 0, interfaceId: 'INamed')); // "Base" implements it too
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'IRare', index: 0, interfaceId: 'INamed'));
      expectWorks(model, DbCmdAddClassInterface.values(entityId: 'Base', index: 1, interfaceId: 'IRare'));
      expect(valueOf(model, 'Sword', 'title'), 'Sword');
      expectWorks(model, DbCmdDeleteClassInterface.values(entityId: 'Base', index: 0));
      expect(valueOf(model, 'Sword', 'title'), 'Sword');
    });

    test('an interface can not be added if the class or its subclasses have other fields with the same ids', () {
      expectWorks(model, DbCmdAddClassField.values(entityId: 'IRare', index: 0, field: field('damage', ClassFieldType.int)));
      for (final classId in ['Weapon', 'Item', 'Base']) // "damage" is declared in "Weapon"
        expectRejected(model, DbCmdAddClassInterface.values(entityId: classId, index: 0, interfaceId: 'IRare'), 'damage');
    });
  });

  group('reorderClassField', () {
    test('values are moved together with the columns', () {
      expectWorks(model, DbCmdReorderClassField.values(entityId: 'Item', fieldIndex: 0, indexDelta: 4));
      expect(valueOf(model, 'Potion', 'next'), 'Sword');
      expect(valueOf(model, 'Sword', 'damage'), 10.5);
      expectWorks(model, DbCmdReorderClassField.values(entityId: 'Item', fieldIndex: 3, indexDelta: -2));
      expect(valueOf(model, 'Potion', 'tags'), ['Aa', 'x']);
    });

    test('a column of a class used in listInline', () {
      expectWorks(model, DbCmdReorderClassField.values(entityId: 'Loot', fieldIndex: 0, indexDelta: 1));
      expect(valueOf(model, 'Gem', 'loot'), [
        {'vs': ['Cc', 30]}
      ]);
    });

    test('invalid arguments are rejected', () {
      for (final (index, delta) in [(0, 0), (-1, 1), (5, -1), (0, 5), (4, 1), (1, -2)]) //
        expectRejected(model, DbCmdReorderClassField.values(entityId: 'Item', fieldIndex: index, indexDelta: delta));
      expectRejected(model, DbCmdReorderClassField.values(entityId: 'Missing', fieldIndex: 0, indexDelta: 1));
      expectRejected(model, DbCmdReorderClassField.values(entityId: 'Kind', fieldIndex: 0, indexDelta: 1));
    });
  });

  group('enums', () {
    List<String> kinds() => model.cache.getClass<ClassMetaEntityEnum>('Kind')!.values.map((e) => e.id).toList();

    test('values can be added, edited, reordered and deleted', () {
      expectWorks(model, DbCmdAddEnumValue.values(entityId: 'Kind', index: 1, value: 'New', description: 'text'));
      expect(kinds(), ['Aa', 'New', 'Bb', 'Cc']);
      expectWorks(model, DbCmdReorderEnum.values(entityId: 'Kind', indexFrom: 0, indexTo: 4));
      expectWorks(model, DbCmdReorderEnum.values(entityId: 'Kind', indexFrom: 3, indexTo: 1));
      expect(kinds(), ['New', 'Aa', 'Bb', 'Cc']);
      expectWorks(model, DbCmdDeleteEnumValue.values(entityId: 'Kind', valueId: 'New'));
      expectWorks(model, DbCmdEditEnumValue.values(entityId: 'Kind', valueId: 'Aa', newDescription: ''));
      expectWorks(model, DbCmdEditEnumValue.values(entityId: 'Kind', newWidthRatio: 120));
    });

    test('renaming updates references in cells of all types, but not the texts', () {
      expectWorks(model, DbCmdEditEnumValue.values(entityId: 'Kind', valueId: 'Aa', newId: 'Renamed'));
      expect(valueOf(model, 'Potion', 'kind'), 'Renamed');
      expect(valueOf(model, 'Potion', 'loot')[0], {'vs': [10, 'Renamed']});
      expect(valueOf(model, 'Potion', 'prices')[0], {'k': 'Renamed', 'v': 1.5});
      expect(valueOf(model, 'Potion', 'tags'), ['Aa', 'x']);
    });

    test('invalid arguments are rejected', () {
      for (final id in ['Missing', 'Item']) {
        expectRejected(model, DbCmdAddEnumValue.values(entityId: id, index: 0, value: 'New'));
        expectRejected(model, DbCmdDeleteEnumValue.values(entityId: id, valueId: 'Aa'));
        expectRejected(model, DbCmdEditEnumValue.values(entityId: id, valueId: 'Aa', newId: 'New'));
        expectRejected(model, DbCmdReorderEnum.values(entityId: id, indexFrom: 0, indexTo: 2));
      }
      expectRejected(model, DbCmdAddEnumValue.values(entityId: 'Kind', index: 4, value: 'New'));
      expectRejected(model, DbCmdAddEnumValue.values(entityId: 'Kind', index: 0, value: 'Aa'));
      expectRejected(model, DbCmdAddEnumValue.values(entityId: 'Kind', index: 0, value: '1'));
      expectRejected(model, DbCmdDeleteEnumValue.values(entityId: 'Kind', valueId: 'Missing'));
      expectRejected(model, DbCmdEditEnumValue.values(entityId: 'Kind', valueId: 'Missing', newId: 'New'));
      expectRejected(model, DbCmdEditEnumValue.values(entityId: 'Kind', valueId: 'Aa', newId: 'Bb'));
      expectRejected(model, DbCmdEditEnumValue.values(entityId: 'Kind', newId: 'New'));
      expectRejected(model, DbCmdEditEnumValue.values(entityId: 'Kind', newWidthRatio: 1));
      for (final (from, to) in [(0, 0), (-1, 1), (3, 0), (0, 4), (0, -1)]) //
        expectRejected(model, DbCmdReorderEnum.values(entityId: 'Kind', indexFrom: from, indexTo: to));
    });
  });
}

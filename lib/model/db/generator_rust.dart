import 'package:gceditor/consts/config.dart';
import 'package:json_annotation/json_annotation.dart';

import 'db_model_shared.dart';

part 'generator_rust.g.dart';

@JsonSerializable()
class GeneratorRust extends BaseGenerator {
  @JsonKey(defaultValue: Config.defaultGeneratorRustPrefix)
  String prefix = Config.defaultGeneratorRustPrefix;

  @JsonKey(defaultValue: Config.defaultGeneratorRustPostfix)
  String postfix = Config.defaultGeneratorRustPostfix;

  @JsonKey(defaultValue: true)
  bool useBevyMath = true;

  @JsonKey(defaultValue: false)
  bool useGlam = false;

  @JsonKey(defaultValue: true)
  bool useSerde = true;

  @JsonKey(defaultValue: false)
  bool useFory = false;

  @JsonKey(defaultValue: false)
  bool embedData = false;

  GeneratorRust() {
    $type = GeneratorType.rust;
  }

  factory GeneratorRust.fromJson(Map<String, dynamic> json) => _$GeneratorRustFromJson(json);
  @override
  Map<String, dynamic> toJson() => _$GeneratorRustToJson(this);
}

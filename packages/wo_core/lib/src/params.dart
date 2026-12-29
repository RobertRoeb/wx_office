// Typed parameters of commands.

part of '../wo_core.dart';

/// The JSON type of a command parameter.
enum WoParamType {
  /// `true` or `false`.
  boolean,

  /// An integer (within 53 bits, see the rules of the project).
  integer,

  /// A floating point number.
  number,

  /// A string.
  string,

  /// A list of rows, each a list of strings (the cells of a table).
  rows,

  /// A list of objects, whose members are [WoParamSpec.members].
  objects,
}

/// Describes one parameter of a command, for the MCP server, scripting and
/// generated documentation.
class WoParamSpec {
  /// Creates the description of the parameter [name] of the given [type].
  const WoParamSpec(this.name, this.type,
      {this.description = '',
      this.required = true,
      this.values,
      this.minimum,
      this.maximum,
      this.members = const <WoParamSpec>[]});

  /// The name of the parameter, the key in the JSON map.
  final String name;

  /// The JSON type of the parameter.
  final WoParamType type;

  /// What the parameter means, in English (not translated: it is meant for
  /// developers and AI clients, not for users).
  final String description;

  /// Whether the parameter must be given.
  final bool required;

  /// The strings that are allowed, null for any.
  final List<String>? values;

  /// The smallest and the largest number allowed, null for any.
  final num? minimum;

  /// See [minimum].
  final num? maximum;

  /// The members of each object of a [WoParamType.objects].
  final List<WoParamSpec> members;

  /// The JSON schema of the parameter.
  Map<String, Object?> get jsonSchema => <String, Object?>{
        'type': switch (type) {
          WoParamType.boolean => 'boolean',
          WoParamType.integer => 'integer',
          WoParamType.number => 'number',
          WoParamType.string => 'string',
          WoParamType.rows || WoParamType.objects => 'array',
        },
        if (type == WoParamType.objects) 'items': _schemaOf(members),
        if (type == WoParamType.rows)
          'items': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
        if (description.isNotEmpty) 'description': description,
        'enum': ?values,
        'minimum': ?minimum,
        'maximum': ?maximum,
      };

  static Map<String, Object?> _schemaOf(List<WoParamSpec> specs) => <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{for (final WoParamSpec spec in specs) spec.name: spec.jsonSchema},
        'required': <String>[
          for (final WoParamSpec spec in specs)
            if (spec.required) spec.name,
        ],
        'additionalProperties': false,
      };
}

/// Converts the typed parameters [P] of a command from and to JSON maps.
///
/// The UI and tests call commands with typed parameters; the MCP server,
/// scripts and macro recording use JSON maps. A codec connects both.
///
/// ```dart
/// class WoFontSizeCodec extends WoParamCodec<({int halfPoints})> {
///   const WoFontSizeCodec();
///   @override
///   List<WoParamSpec> get specs => const <WoParamSpec>[
///     WoParamSpec('halfPoints', WoParamType.integer, description: 'Font size in half points'),
///   ];
///   @override
///   ({int halfPoints}) decode(WoParamReader reader) => (halfPoints: reader.integer('halfPoints'));
///   @override
///   Map<String, Object?> encode(({int halfPoints}) params) =>
///       <String, Object?>{'halfPoints': params.halfPoints};
/// }
/// ```
abstract class WoParamCodec<P extends Object> {
  /// Const constructor for subclasses.
  const WoParamCodec();

  /// The parameters, in the order they are documented.
  List<WoParamSpec> get specs;

  /// Creates the parameters from a JSON map; throws a [WoCommandException]
  /// (through [reader]) if a parameter is missing or has the wrong type.
  P decode(WoParamReader reader);

  /// Converts the parameters to a JSON map that [decode] accepts.
  Map<String, Object?> encode(P params);

  /// The JSON schema of the parameters: an object.
  Map<String, Object?> get jsonSchema => WoParamSpec._schemaOf(specs);

  /// Checks the parameters of [reader] against [specs]: throws a
  /// [WoCommandException] for one that is missing, unknown (a misspelled
  /// name) or not allowed.
  void check(WoParamReader reader) => _check(specs, reader);

  static void _check(List<WoParamSpec> specs, WoParamReader reader) {
    final Set<String> names = <String>{for (final WoParamSpec spec in specs) spec.name};
    for (final String name in reader.json.keys) {
      if (names.contains(name)) continue;
      throw WoCommandException('${reader.commandId}: there is no parameter "$name"'
          '${names.isEmpty ? '' : ' (there are ${names.join(', ')})'}');
    }
    for (final WoParamSpec spec in specs) {
      final Object? value = switch (spec.type) {
        WoParamType.boolean => reader.optionalBoolean(spec.name),
        WoParamType.integer => reader.optionalInteger(spec.name),
        WoParamType.number => reader.optionalNumber(spec.name),
        WoParamType.string => reader.optionalString(spec.name),
        WoParamType.rows => reader.optionalRows(spec.name),
        WoParamType.objects => reader.optionalObjects(spec.name),
      };
      if (value == null) {
        if (!spec.required) continue;
        throw WoCommandException('${reader.commandId}: parameter "${spec.name}" is missing');
      }
      if (value is List<WoParamReader>) {
        for (final WoParamReader object in value) {
          _check(spec.members, object);
        }
      }
      final List<String>? values = spec.values;
      if (values != null && !values.contains(value)) {
        throw WoCommandException('${reader.commandId}: parameter "${spec.name}" must be one of ${values.join(', ')}');
      }
      final num? minimum = spec.minimum;
      final num? maximum = spec.maximum;
      if (value is num && (!value.isFinite || minimum != null && value < minimum || maximum != null && value > maximum)) {
        throw WoCommandException('${reader.commandId}: parameter "${spec.name}" must be '
            '${minimum == null ? 'at most $maximum' : maximum == null ? 'at least $minimum' : 'from $minimum to $maximum'}');
      }
    }
  }
}

/// The parameters of a command without parameters.
final class WoNoParams {
  const WoNoParams._();

  /// The only instance.
  static const WoNoParams instance = WoNoParams._();

  /// The codec of [WoNoParams]: an empty JSON map.
  static const WoParamCodec<WoNoParams> codec = _WoNoParamsCodec();
}

class _WoNoParamsCodec extends WoParamCodec<WoNoParams> {
  const _WoNoParamsCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[];

  @override
  WoNoParams decode(WoParamReader reader) => WoNoParams.instance;

  @override
  Map<String, Object?> encode(WoNoParams params) => const <String, Object?>{};
}

/// Reads typed values from the JSON map of a command call.
///
/// Every getter throws a [WoCommandException] if the value is missing or has
/// the wrong type; the `optional...` variants return null if it is missing.
class WoParamReader {
  /// Creates a reader of [json] for the command [commandId] (used in error
  /// messages).
  WoParamReader(this.commandId, this.json, {this.grant});

  /// What the program that calls the command may do; null if it is no program.
  final WoGrant? grant;

  /// The command whose parameters are read.
  final String commandId;

  /// The JSON map of the call.
  final Map<String, Object?> json;

  /// The boolean parameter [name].
  bool boolean(String name) => _required(name, optionalBoolean(name));

  /// The boolean parameter [name], or null if it is missing.
  bool? optionalBoolean(String name) {
    final Object? value = json[name];
    if (value == null || value is bool) {
      return value as bool?;
    }
    throw _wrongType(name, 'a boolean');
  }

  /// The integer parameter [name]; a number with an integral value is
  /// accepted too (JSON does not distinguish them).
  int integer(String name) => _required(name, optionalInteger(name));

  /// The integer parameter [name], or null if it is missing.
  int? optionalInteger(String name) {
    final Object? value = json[name];
    if (value == null) {
      return null;
    }
    if (value is num && value == value.roundToDouble() && value.isFinite) {
      return value.toInt();
    }
    throw _wrongType(name, 'an integer');
  }

  /// The number parameter [name].
  double number(String name) => _required(name, optionalNumber(name));

  /// The number parameter [name], or null if it is missing.
  double? optionalNumber(String name) {
    final Object? value = json[name];
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value.toDouble();
    }
    throw _wrongType(name, 'a number');
  }

  /// The string parameter [name].
  String string(String name) => _required(name, optionalString(name));

  /// The string parameter [name], or null if it is missing.
  String? optionalString(String name) {
    final Object? value = json[name];
    if (value == null || value is String) {
      return value as String?;
    }
    throw _wrongType(name, 'a string');
  }

  /// The rows of cells [name], or null if they are missing.
  List<List<String>>? optionalRows(String name) {
    final Object? value = json[name];
    if (value == null) return null;
    if (value is! List<Object?>) throw _wrongType(name, 'a list of rows');
    return <List<String>>[
      for (final Object? row in value)
        if (row is List<Object?> && row.every((Object? cell) => cell is String))
          row.cast<String>()
        else
          throw _wrongType(name, 'a list of rows, each a list of strings'),
    ];
  }

  /// The objects in the list [name], each with a reader of its own, or null if
  /// the list is missing.
  List<WoParamReader>? optionalObjects(String name) {
    final Object? value = json[name];
    if (value == null) return null;
    if (value is! List<Object?>) throw _wrongType(name, 'a list of objects');
    return <WoParamReader>[
      for (final (int i, Object? object) in value.indexed)
        if (object is Map<String, Object?>)
          WoParamReader('$commandId, $name[$i]', object, grant: grant)
        else
          throw _wrongType(name, 'a list of objects'),
    ];
  }

  T _required<T extends Object>(String name, T? value) {
    if (value == null) {
      throw WoCommandException('$commandId: parameter "$name" is missing');
    }
    return value;
  }

  WoCommandException _wrongType(String name, String expected) =>
      WoCommandException('$commandId: parameter "$name" must be $expected');
}

/// Codec for commands with a single string parameter [name]; the
/// parameters of the command are the string itself.
///
/// ```dart
/// WoCommand<String>(id: 'format.font_name', codec: const WoStringParamCodec('name'), ...);
/// registry.execute(fontName, 'Carlito');
/// registry.executeById('format.font_name', <String, Object?>{'name': 'Carlito'});
/// ```
class WoStringParamCodec extends WoParamCodec<String> {
  /// Creates the codec of the parameter [name].
  const WoStringParamCodec(this.name, {this.description = ''});

  /// The name of the parameter.
  final String name;

  /// What the parameter means (English).
  final String description;

  @override
  List<WoParamSpec> get specs => <WoParamSpec>[WoParamSpec(name, WoParamType.string, description: description)];

  @override
  String decode(WoParamReader reader) => reader.string(name);

  @override
  Map<String, Object?> encode(String params) => <String, Object?>{name: params};
}

/// Codec for commands with a single integer parameter [name], see
/// [WoStringParamCodec].
class WoIntParamCodec extends WoParamCodec<int> {
  /// Creates the codec of the parameter [name].
  const WoIntParamCodec(this.name, {this.description = ''});

  /// The name of the parameter.
  final String name;

  /// What the parameter means (English).
  final String description;

  @override
  List<WoParamSpec> get specs => <WoParamSpec>[WoParamSpec(name, WoParamType.integer, description: description)];

  @override
  int decode(WoParamReader reader) => reader.integer(name);

  @override
  Map<String, Object?> encode(int params) => <String, Object?>{name: params};
}

/// Codec for commands with a single number parameter [name], see
/// [WoStringParamCodec].
class WoNumberParamCodec extends WoParamCodec<double> {
  /// Creates the codec of the parameter [name].
  const WoNumberParamCodec(this.name, {this.description = ''});

  /// The name of the parameter.
  final String name;

  /// What the parameter means (English).
  final String description;

  @override
  List<WoParamSpec> get specs => <WoParamSpec>[WoParamSpec(name, WoParamType.number, description: description)];

  @override
  double decode(WoParamReader reader) => reader.number(name);

  @override
  Map<String, Object?> encode(double params) => <String, Object?>{name: params};
}

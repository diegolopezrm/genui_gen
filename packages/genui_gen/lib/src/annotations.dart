import 'package:meta/meta.dart' show internal;
import 'package:meta/meta_meta.dart';

/// Tells `genui_gen_builder` that this genui_gen is built on a2ui_flutter, so
/// it generates `ComponentImplementation`s rather than genui `CatalogItem`s.
///
/// Read by the builder, by name, from the library that declares the
/// annotations; an app has no use for it.
@internal
const bool genUiGenTargetsA2uiFlutter = true;

/// Marks a widget class as a GenUI catalog component.
///
/// The `genui_gen_builder` package reads the annotated class's constructor
/// (the unnamed one by default, or [constructor] when set) and derives an
/// a2ui_flutter `ComponentImplementation` from it: the JSON schema comes from
/// the parameter types, and the widget builder reads every property a2ui_core
/// resolved against the surface's data model.
///
/// ```dart
/// @GenUiWidget(description: 'A product card with price and image.')
/// class ProductCard extends StatelessWidget {
///   const ProductCard({
///     super.key,
///     required this.title,
///     required this.price,
///     this.imageUrl,
///     this.onTap,
///   });
///
///   /// Product name.
///   final String title;
///
///   /// Price in USD.
///   final double price;
///
///   /// Optional image URL.
///   final String? imageUrl;
///
///   /// Fired when the card is tapped.
///   final VoidCallback? onTap;
///   // ...
/// }
/// ```
///
/// The generated part exposes `productCardCatalogItem`, ready to be added to a
/// `CatalogImplementation`.
@Target({TargetKind.classType})
class GenUiWidget {
  /// Creates a [GenUiWidget] annotation.
  ///
  /// [description] is required on purpose: it is the text the LLM reads to
  /// decide when to use this component, and a component without a description
  /// is rarely used correctly.
  const GenUiWidget({
    this.name,
    required this.description,
    this.constructor,
    this.isImplicitlyFlexible = false,
  });

  /// The component name used in the A2UI JSON (`"component": "<name>"`).
  ///
  /// Defaults to the annotated class name.
  final String? name;

  /// A description of the component, fed to the LLM as the schema description.
  final String description;

  /// The named constructor to derive the schema from.
  ///
  /// When `null` the unnamed constructor is used.
  final String? constructor;

  /// Whether the component should be implicitly flexible when placed inside a
  /// flex container such as the core `Row` or `Column`.
  ///
  /// Has no effect on a2ui_flutter, where a basic `Row` or `Column` sizes a
  /// child by the `weight` the agent gives it, a property every generated
  /// component takes. Kept so a widget annotated for genui still builds.
  final bool isImplicitlyFlexible;
}

/// Per-parameter overrides for a [GenUiWidget] constructor parameter.
///
/// The annotation is optional. Without it, the schema property takes the
/// parameter name and its description comes from the parameter's doc comment
/// (or, failing that, the corresponding field's doc comment). It may be placed
/// on the constructor parameter or, for `this.x` parameters, on the field.
///
/// ```dart
/// const Panel({
///   @GenUiProp(description: 'Title shown in the header.') required this.title,
///   @GenUiProp(ignore: true) this.elevation = 2,
/// });
/// ```
@Target({TargetKind.parameter, TargetKind.field})
class GenUiProp {
  /// Creates a [GenUiProp] annotation.
  const GenUiProp({
    this.description,
    this.name,
    this.ignore = false,
    this.template = false,
  });

  /// The description of the schema property.
  ///
  /// Takes precedence over the parameter's and the field's doc comments.
  final String? description;

  /// The schema property name.
  ///
  /// Defaults to the Dart parameter name.
  final String? name;

  /// Whether to exclude the parameter from the schema entirely.
  ///
  /// An ignored parameter must be optional or have a default value, because
  /// the generated builder never passes it.
  final bool ignore;

  /// Whether this list of children may be written as a template.
  ///
  /// A2UI describes the children of a component in two ways: a list of ids
  /// the agent wrote out one by one, or a template —
  /// `{"componentId": "row", "path": "/rows"}` — repeated once per entry of
  /// the data model. The second is what makes a list that grows when the
  /// agent sends data rather than a new surface: a table of rows, a feed, a
  /// list of results.
  ///
  /// Only valid on a `List<Widget>` parameter. The property then accepts both
  /// shapes, and a template child reads its own properties from its entry: the
  /// child of `/rows` at index 2 binds `title` against `/rows/2/title`.
  ///
  /// Off by default because it changes the schema the model composes against,
  /// and a prompt tuned against the old one would see something else.
  final bool template;
}

/// Marks a `void Function()` / `VoidCallback` parameter as a user action.
///
/// The annotation is optional: every `VoidCallback` parameter is already
/// treated as an action. Use it to override the event name or the description
/// the LLM sees. It may be placed on the constructor parameter or, for
/// `this.x` parameters, on the field.
///
/// ```dart
/// const ProductCard({
///   @GenUiAction(eventName: 'product_selected') this.onTap,
/// });
/// ```
@Target({TargetKind.parameter, TargetKind.field})
class GenUiAction {
  /// Creates a [GenUiAction] annotation.
  const GenUiAction({this.eventName, this.description});

  /// The name of the event the action sends when the callback fires, as
  /// used in the generated example (`{"event": {"name": "<eventName>"}}`).
  ///
  /// Defaults to the parameter name (e.g. `onTap`). At runtime the event name
  /// always comes from the A2UI action data produced by the model; this value
  /// only seeds the example.
  final String? eventName;

  /// The description of the action property in the schema.
  ///
  /// Takes precedence over the parameter's and the field's doc comments.
  final String? description;
}

/// Marks a plain Dart class as a data shape an annotated widget may receive.
///
/// Use it for the value objects a [GenUiWidget] parameter takes: a table row,
/// a chart point, a list item. The `genui_gen_builder` package reads the
/// annotated class's constructor (the unnamed one by default, or [constructor]
/// when set) with the same rules it applies to a widget, and generates two
/// things from it: a JSON schema describing the object, and a decoder that
/// rebuilds an instance from the map the model produced.
///
/// ```dart
/// @GenUiData(description: 'One row of a comparison table.')
/// class TableRow {
///   const TableRow({required this.label, required this.value, this.trend});
///
///   /// Text shown in the first column.
///   final String label;
///
///   /// Numeric value shown in the second column.
///   final double value;
///
///   /// Direction of the change, if known.
///   final Trend? trend;
/// }
///
/// @GenUiWidget(description: 'A comparison table.')
/// class ComparisonTable extends StatelessWidget {
///   const ComparisonTable({super.key, required this.rows});
///
///   /// The rows to display.
///   final List<TableRow> rows;
///   // ...
/// }
/// ```
///
/// A data class holds data, not components: its fields may be the scalar types
/// [GenUiWidget] supports (`String`, `int`, `double`, `num`, `bool`, enums,
/// `List<String>`), other `@GenUiData` classes, or lists of them. `Widget` and
/// callback fields are a build error, because the model emits a data object as
/// a literal value and cannot reference a component from inside one.
///
/// [GenUiProp] applies to the constructor parameters of a data class exactly
/// as it does to a widget's, so `description`, `name` and `ignore` all work.
///
/// Schemas are inlined wherever the class is used rather than referenced, so a
/// data class that reaches itself, directly or through another data class, is
/// a build error.
@Target({TargetKind.classType})
class GenUiData {
  /// Creates a [GenUiData] annotation.
  ///
  /// Unlike [GenUiWidget.description], the description is optional: a data
  /// class is only ever emitted inside a property whose own description
  /// already tells the model what it is for. Supplying one still helps.
  const GenUiData({this.description, this.constructor});

  /// A description of the object, used as the schema description.
  final String? description;

  /// The named constructor to derive the schema and the decoder from.
  ///
  /// When `null` the unnamed constructor is used.
  final String? constructor;
}

/// Marks a `void Function(T)` parameter as writing the user's value back to
/// the data model.
///
/// A `@GenUiWidget` property is read-only on its own: the model puts a value
/// there and the widget displays it. A control the user operates — a switch, a
/// slider, a text field — also has to report the new value back, and the basic
/// catalog does that by writing it into the surface's data model. A
/// parameter annotated with [GenUiWrites] does the same: the generated builder
/// passes a callback that writes to the property named by [property].
///
/// ```dart
/// @GenUiWidget(description: 'A labelled on/off switch.')
/// class LabeledSwitch extends StatelessWidget {
///   const LabeledSwitch({
///     super.key,
///     required this.label,
///     required this.value,
///     @GenUiWrites('value') this.onChanged,
///   });
///
///   /// Text shown next to the switch.
///   final String label;
///
///   /// Whether the switch is on.
///   final bool value;
///
///   /// Called with the new state when the user flips it.
///   final ValueChanged<bool>? onChanged;
///   // ...
/// }
/// ```
///
/// The callback itself is not a schema property — the model never supplies it.
/// What the model supplies is the binding on [property], and the value is
/// written back to that same path, so `{"value": {"path": "/form/notify"}}`
/// (`@path` in v1.0) makes `/form/notify` hold whatever the user chose. When
/// the model sends a literal instead of a binding there is nowhere it named to
/// write to, and the control is read-only, as a basic `CheckBox` with a literal
/// value is: a nullable callback receives `null`, so the widget can show itself
/// disabled, and a non-nullable one receives a callback that does nothing.
///
/// [property] must name another property of the same widget, and the
/// callback's argument type must match it: `ValueChanged<bool>` writes to a
/// `bool` property, `ValueChanged<Trend>` to a `Trend` one. Anything else is a
/// build error that names both sides.
///
/// The argument type may not be nullable. A2UI has no agreed meaning for
/// writing `null` to a path — it is read as "clear this" by some
/// implementations and "store null" by others — so `ValueChanged<String?>` is
/// rejected rather than given one of the two meanings silently.
@Target({TargetKind.parameter, TargetKind.field})
class GenUiWrites {
  /// Creates a [GenUiWrites] annotation.
  const GenUiWrites(this.property);

  /// The name of the property this callback writes to.
  ///
  /// This is the *schema* name, so it is the one given by
  /// `@GenUiProp(name: ...)` when the property was renamed, not the Dart
  /// parameter name.
  final String property;
}

/// Marks a top-level Dart function as a function of the A2UI catalog.
///
/// A catalog has two halves. Components are what the agent composes a surface
/// out of; functions are what it computes a value with, through the
/// `{"call": ...}` form (`@call` in v1.0) that any bound property already
/// accepts. The basic catalog ships fourteen of them (`required`, `regex`,
/// `length`, `numeric`, `email`, `formatString` and the rest), and an app that
/// wants one of its own has to write a `FunctionImplementation` by hand: the
/// name, the description, an `argumentSchema` spelled out in JSON schema, the
/// return type, and an `execute` that digs each argument back out of a map and
/// casts it.
///
/// That is the same drift this package removes from components, one half of
/// the catalog over. The schema is written by hand beside the code that reads
/// the arguments, so renaming a parameter, adding a required one or changing a
/// type leaves the schema describing a function that no longer exists, and the
/// app still compiles.
///
/// Annotate the function instead:
///
/// ```dart
/// @GenUiFunction(description: 'Formats an amount as a price.')
/// String formatPrice(double amount, {String currency = 'USD'}) =>
///     NumberFormat.simpleCurrency(name: currency).format(amount);
/// ```
///
/// The argument schema property names are the parameter names, the required
/// list is the set of parameters without defaults, the descriptions come from
/// the doc comments, and the return type comes from the Dart return type. The
/// generated `execute` coerces each argument the way a `@GenUiData` field is
/// read, so a model that sends a string where a number was declared degrades
/// instead of throwing.
///
/// Register the generated functions the same way as the items: the aggregating
/// builder puts them in `genui_catalog.g.dart` and hands them to the
/// assembled `CatalogImplementation`, so they reach both the prompt and the
/// exported `catalog.json`.
@Target({TargetKind.function})
class GenUiFunction {
  /// Creates a [GenUiFunction] annotation.
  const GenUiFunction({required this.description, this.name});

  /// What the function does, and when the model should call it.
  ///
  /// Required, and fed to the model verbatim. A function the model cannot tell
  /// apart from another one is a function it will call wrongly.
  final String description;

  /// The name the function is called by in `{"call": ...}`, or
  /// `{"@call": ...}` in v1.0.
  ///
  /// Defaults to the Dart function name.
  final String? name;
}

/// Marks a parameter as the result of the component's validation checks.
///
/// A2UI lets the agent attach rules to an input component: a `CheckRule` is a
/// condition to evaluate and the message to show when it fails, and both are
/// required. The rules belong to the agent, not to the widget author, because
/// what counts as valid depends on what the agent is asking for. A widget only
/// has to be willing to say so.
///
/// Annotating a parameter with `@GenUiChecked` does two things: it adds a
/// `checks` property to the generated schema, so the model may send rules, and
/// it hands the parameter the answer instead of taking it from the model.
///
/// ```dart
/// @GenUiWidget(description: 'A labelled text input.')
/// class LabeledField extends StatelessWidget {
///   const LabeledField({
///     super.key,
///     required this.label,
///     required this.value,
///     @GenUiChecked() this.error,
///   });
///
///   final String label;
///   final String value;
///
///   /// The message of the first rule that is failing, or null.
///   final String? error;
/// }
/// ```
///
/// The parameter's type decides what it receives:
///
/// - a `String?` gets the message of the first failing rule, and `null` while
///   everything passes. This is the one to reach for: the message is the only
///   part of a rule a person ever reads, and it is what the agent wrote for
///   them.
/// - a `bool` gets whether every rule passes.
/// - a `GenUiCheckResult` gets both.
///
/// a2ui_core evaluates the rules: one fails while its condition is anything
/// but `true`, including one whose binding holds nothing yet, so a required
/// field shows its message until it is filled.
@Target({TargetKind.parameter, TargetKind.field})
class GenUiChecked {
  /// Creates a [GenUiChecked] annotation.
  const GenUiChecked();
}

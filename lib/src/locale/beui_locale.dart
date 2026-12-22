/// Translatable component strings, the port of the source's `lib/i18n.tsx`.
library;

import 'package:flutter/widgets.dart';

/// A component's messages: plain strings with `{name}` placeholders.
///
/// There are no plural forms, so write messages that read correctly for any
/// count.
typedef BeuiMessages = Map<String, String>;

/// Formats a number inside a message.
typedef BeuiNumberFormatter = String Function(num value);

/// Translates every beUI component below it.
///
/// [messages] maps a component's namespace (the source's component name, like
/// `CopyButton`) to any subset of its strings. Missing keys fall back to English. A widget's
/// own `labels` win over the provider.
///
/// ```dart
/// BeuiLocaleProvider(
///   messages: const {
///     'CopyButton': {'copy': 'Kopieren', 'copied': 'Kopiert'},
///   },
///   child: app,
/// );
/// ```
class BeuiLocaleProvider extends InheritedWidget {
  /// Creates a scope of translated strings.
  const BeuiLocaleProvider({
    required super.child,
    this.messages = const {},
    this.formatNumber,
    super.key,
  });

  /// Component namespace to translated strings.
  final Map<String, BeuiMessages> messages;

  /// Formats numbers placed into messages. Defaults to plain digits; pass
  /// `NumberFormat.decimalPattern(locale).format` from `intl` to localize.
  final BeuiNumberFormatter? formatNumber;

  /// The nearest provider, or null. Subscribes [context] to changes.
  static BeuiLocaleProvider? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BeuiLocaleProvider>();

  @override
  bool updateShouldNotify(BeuiLocaleProvider oldWidget) =>
      messages != oldWidget.messages || formatNumber != oldWidget.formatNumber;
}

final RegExp _placeholder = RegExp(r'\{(\w+)\}');

/// A component's resolved strings. Look one up by calling it:
///
/// ```dart
/// final t = BeuiTranslator.of(context, 'Crash', _defaults, widget.labels);
/// Text(t('cashOut', {'multiplier': '2.00x'}));
/// ```
@immutable
class BeuiTranslator {
  /// Creates a translator from already resolved parts.
  const BeuiTranslator(
    this.defaults, {
    this.labels,
    this.provided,
    this.formatNumber,
  });

  /// Resolves [namespace] under [context]: [labels], then the nearest
  /// [BeuiLocaleProvider], then the English [defaults].
  factory BeuiTranslator.of(
    BuildContext context,
    String namespace,
    BeuiMessages defaults, [
    BeuiMessages? labels,
  ]) {
    final scope = BeuiLocaleProvider.maybeOf(context);
    return BeuiTranslator(
      defaults,
      labels: labels,
      provided: scope?.messages[namespace],
      formatNumber: scope?.formatNumber,
    );
  }

  /// The component's English strings; every valid key is in here.
  final BeuiMessages defaults;

  /// Per-widget overrides, which win over everything else.
  final BeuiMessages? labels;

  /// The nearest provider's strings for this component.
  final BeuiMessages? provided;

  /// The nearest provider's number formatter.
  final BeuiNumberFormatter? formatNumber;

  /// The string for [key], with `{name}` placeholders filled from [values].
  /// Numbers go through the provider's formatter; unknown placeholders stay.
  String call(String key, [Map<String, Object>? values]) {
    assert(defaults.containsKey(key), 'Unknown beUI message key "$key"');
    final template = labels?[key] ?? provided?[key] ?? defaults[key] ?? key;
    if (values == null) return template;
    return template.replaceAllMapped(_placeholder, (match) {
      final value = values[match[1]];
      if (value == null) return match[0]!;
      return value is num ? (formatNumber?.call(value) ?? '$value') : '$value';
    });
  }
}

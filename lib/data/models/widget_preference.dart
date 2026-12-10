import 'json_utils.dart';

enum WidgetSource { all, friend, group }

WidgetSource parseWidgetSource(Object? value) =>
    enumFromString(WidgetSource.values, value, WidgetSource.all);

class WidgetPreference {
  const WidgetPreference({
    this.source = WidgetSource.all,
    this.sourceId,
    this.sourceLabel,
  });

  final WidgetSource source;
  final String? sourceId;
  final String? sourceLabel;

  bool get isAll => source == WidgetSource.all;

  WidgetPreference copyWith({
    WidgetSource? source,
    String? sourceId,
    String? sourceLabel,
    bool clearSource = false,
  }) {
    return WidgetPreference(
      source: source ?? this.source,
      sourceId: clearSource ? null : (sourceId ?? this.sourceId),
      sourceLabel: clearSource ? null : (sourceLabel ?? this.sourceLabel),
    );
  }

  factory WidgetPreference.fromMap(Map<String, dynamic> map) {
    return WidgetPreference(
      source: parseWidgetSource(map['source_kind']),
      sourceId: map['source_id'] as String?,
    );
  }

  Map<String, dynamic> toMap(String userId) => {
    'user_id': userId,
    'source_kind': source.name,
    'source_id': sourceId,
  };
}

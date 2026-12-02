import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

import 'recipe_filter.dart';

/// Une recherche enregistrée : un nom, le texte cherché, les filtres et le tri.
/// Synchronisée entre les appareils ; son identifiant vient de son nom (le
/// même nom enregistré sur deux appareils donne la même recherche).
@immutable
class SavedSearch {
  const SavedSearch({
    required this.id,
    required this.name,
    this.query = '',
    this.filter = const RecipeFilter(),
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  /// Une nouvelle recherche, datée de [now].
  factory SavedSearch.create({
    required String name,
    String query = '',
    RecipeFilter filter = const RecipeFilter(),
    required DateTime now,
  }) => SavedSearch(
    id: idFor(name),
    name: name.trim(),
    query: query,
    filter: filter,
    createdAt: now,
    updatedAt: now,
  );

  final String id;
  final String name;
  final String query;
  final RecipeFilter filter;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  static String idFor(String name) => const Uuid().v5(
    Namespace.url.value,
    'recettes:search:${name.trim().toLowerCase()}',
  );

  SavedSearch copyWith({
    String? name,
    String? query,
    RecipeFilter? filter,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? Function()? deletedAt,
  }) => SavedSearch(
    id: id,
    name: name ?? this.name,
    query: query ?? this.query,
    filter: filter ?? this.filter,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
  );

  /// Le contenu de la recherche (sans identifiant ni dates).
  Map<String, Object?> toJson() => {
    'name': name,
    'query': query,
    ...filter.toJson(),
  };

  /// Lu avec indulgence : un champ inconnu ou absent prend sa valeur neutre ;
  /// [id] et les dates viennent d'ailleurs (base, sauvegarde), sinon du nom
  /// et de [now].
  static SavedSearch? fromJson(
    Object? json, {
    String? id,
    required DateTime now,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    if (json is! Map) return null;
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) return null;
    return SavedSearch(
      id: id ?? idFor(name),
      name: name.trim(),
      query: json['query'] is String ? json['query'] as String : '',
      filter: RecipeFilter.fromJson(json),
      createdAt: createdAt ?? now,
      updatedAt: updatedAt ?? now,
      deletedAt: deletedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavedSearch &&
      other.id == id &&
      other.name == name &&
      other.query == query &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.deletedAt == deletedAt &&
      _sameJson(other);

  bool _sameJson(SavedSearch other) =>
      other.toJson().toString() == toJson().toString();

  @override
  int get hashCode =>
      Object.hash(id, name, query, createdAt, updatedAt, deletedAt);
}

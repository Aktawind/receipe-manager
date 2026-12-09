import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/book.dart';
import '../domain/recipe.dart';
import '../domain/recipe_filter.dart';
import '../domain/saved_search.dart';
import 'database.dart';

/// Accès aux recettes. Une recette est toujours lue et écrite d'un bloc, avec
/// ses ingrédients et ses étapes, dans une transaction.
class RecipeRepository {
  RecipeRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  static String newId() => _uuid.v4();

  /// Recettes hors corbeille, sans ingrédients ni étapes (pour les listes).
  Stream<List<Recipe>> watchRecipes() {
    final query = _db.select(_db.recipes)..where((r) => r.deletedAt.isNull());
    return query.watch().map((rows) => rows.map(_fromRow).toList());
  }

  /// Le classement de chaque recette hors corbeille : pour chaque recette, ses
  /// éléments et leur rang (ordre personnalisé d'une collection).
  Stream<Map<String, Map<String, int>>> watchLabelLinks() {
    final query = _db.customSelect(
      'SELECT rl.recipe_id AS recipe, rl.label_id AS label, '
      'rl.sort_index AS sort FROM recipe_labels rl '
      'JOIN recipes r ON r.id = rl.recipe_id WHERE r.deleted_at IS NULL',
      readsFrom: {_db.recipeLabels, _db.recipes},
    );
    return query.watch().map((rows) {
      final links = <String, Map<String, int>>{};
      for (final row in rows) {
        (links[row.read<String>('recipe')] ??= {})[row.read<String>('label')] =
            row.read<int>('sort');
      }
      return links;
    });
  }

  /// Recettes dans la corbeille, les plus récemment supprimées d'abord.
  Stream<List<Recipe>> watchTrash() {
    final query = _db.select(_db.recipes)
      ..where((r) => r.deletedAt.isNotNull())
      ..orderBy([(r) => OrderingTerm.desc(r.deletedAt)]);
    return query.watch().map((rows) => rows.map(_fromRow).toList());
  }

  Stream<Recipe?> watchRecipe(String id) {
    final query = _db.select(_db.recipes)..where((r) => r.id.equals(id));
    return query.watchSingleOrNull().asyncMap(
      (row) => row == null ? null : _withChildren(row),
    );
  }

  Future<Recipe?> getRecipe(String id) async {
    final row = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(id))).getSingleOrNull();
    return row == null ? null : _withChildren(row);
  }

  /// Toutes les recettes, corbeille comprise, avec leurs détails (export).
  Future<List<Recipe>> getAllWithDetails() async {
    final rows = await _db.select(_db.recipes).get();
    return [for (final row in rows) await _withChildren(row)];
  }

  /// Crée une recette vide et renvoie son identifiant.
  /// Une nouvelle recette, « à tester » tant qu'on ne l'a pas faite (saisie,
  /// import, recette repérée dans un livre).
  Future<Recipe> create() async {
    final now = _clock();
    final recipe = Recipe(
      id: newId(),
      status: RecipeStatus.toTest,
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction(() => _write(recipe));
    return recipe;
  }

  /// Enregistre la recette telle quelle, en mettant à jour sa date de
  /// modification.
  Future<Recipe> save(Recipe recipe) async {
    final saved = recipe.copyWith(updatedAt: _clock());
    await _db.transaction(() => _write(saved));
    return saved;
  }

  /// Écrit la recette sans toucher à ses dates (import, restauration).
  Future<void> put(Recipe recipe) => _db.transaction(() => _write(recipe));

  Future<Recipe?> duplicate(String id, {required String titleSuffix}) async {
    final original = await getRecipe(id);
    if (original == null) return null;
    final now = _clock();
    final copy = Recipe(
      id: newId(),
      title: '${original.title}$titleSuffix'.trim(),
      description: original.description,
      source: original.source,
      notes: original.notes,
      servings: original.servings,
      servingsUnit: original.servingsUnit,
      prepMinutes: original.prepMinutes,
      cookMinutes: original.cookMinutes,
      restMinutes: original.restMinutes,
      mainPhoto: original.mainPhoto,
      extraPhotos: original.extraPhotos,
      isFavorite: original.isFavorite,
      rating: original.rating,
      status: original.status,
      labelIds: original.labelIds,
      equipmentIds: original.equipmentIds,
      videoLinks: original.videoLinks,
      bookId: original.bookId,
      bookPage: original.bookPage,
      createdAt: now,
      updatedAt: now,
      ingredients: [
        for (final line in original.ingredients)
          IngredientLine(
            id: newId(),
            isSection: line.isSection,
            name: line.name,
            quantity: line.quantity,
            unit: line.unit,
            note: line.note,
            optional: line.optional,
            substitutes: line.substitutes,
            linkedRecipeId: line.linkedRecipeId,
          ),
      ],
      steps: [
        for (final step in original.steps)
          RecipeStep(id: newId(), title: step.title, text: step.text),
      ],
    );
    await _db.transaction(() => _write(copy));
    return copy;
  }

  Future<void> setFavorite(String id, bool value) {
    return (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
      RecipesCompanion(isFavorite: Value(value), updatedAt: Value(_clock())),
    );
  }

  Future<void> setRating(String id, double? rating) {
    return (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
      RecipesCompanion(
        rating: Value(_halves(rating)),
        updatedAt: Value(_clock()),
      ),
    );
  }

  /// La note en base : en demi-étoiles (4,5 → 9).
  static int? _halves(double? rating) =>
      rating == null ? null : (rating * 2).round().clamp(1, 10);

  Future<void> setStatus(String id, RecipeStatus? status) {
    return (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
      RecipesCompanion(status: Value(status?.code), updatedAt: Value(_clock())),
    );
  }

  /// Met la recette à la corbeille.
  Future<void> moveToTrash(String id) => _setDeletedAt(id, _clock());

  Future<void> restore(String id) => _setDeletedAt(id, null);

  Future<void> _setDeletedAt(String id, DateTime? value) {
    return (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
      RecipesCompanion(deletedAt: Value(value), updatedAt: Value(_clock())),
    );
  }

  /// Supprime définitivement (ingrédients et étapes suivent par cascade).
  /// Renvoie les photos qui ne sont plus utilisées par aucune recette.
  Future<Set<String>> deletePermanently(Iterable<String> ids) async {
    final idList = ids.toList();
    if (idList.isEmpty) return {};
    return _db.transaction(() async {
      final photos = <String>{
        ...(await (_db.selectOnly(_db.recipes)
                  ..addColumns([_db.recipes.mainPhoto])
                  ..where(_db.recipes.id.isIn(idList)))
                .map((row) => row.read(_db.recipes.mainPhoto))
                .get())
            .nonNulls,
        ...(await (_db.select(
          _db.recipePhotos,
        )..where((p) => p.recipeId.isIn(idList))).get()).map((p) => p.file),
      };
      await (_db.delete(_db.recipes)..where((r) => r.id.isIn(idList))).go();
      return _unusedPhotos(photos);
    });
  }

  /// Vide la corbeille des recettes supprimées avant [before].
  Future<Set<String>> purgeTrash({required DateTime before}) async {
    final ids =
        await (_db.selectOnly(_db.recipes)
              ..addColumns([_db.recipes.id])
              ..where(_db.recipes.deletedAt.isSmallerThanValue(before)))
            .map((row) => row.read(_db.recipes.id)!)
            .get();
    return deletePermanently(ids);
  }

  /// Supprime toutes les recettes (import en mode « remplacer »).
  Future<void> deleteAll() => _db.delete(_db.recipes).go();

  Future<T> transaction<T>(Future<T> Function() action) =>
      _db.transaction(action);

  /// Les photos encore utilisées (recettes, couvertures des livres).
  Future<Set<String>> usedPhotos() async {
    final main =
        await (_db.selectOnly(_db.recipes)..addColumns([_db.recipes.mainPhoto]))
            .map((row) => row.read(_db.recipes.mainPhoto))
            .get();
    final extra = await _db.select(_db.recipePhotos).get();
    // Les couvertures des livres sont aussi dans le dossier des photos.
    final covers =
        await (_db.selectOnly(_db.books)..addColumns([_db.books.cover]))
            .map((row) => row.read(_db.books.cover))
            .get();
    return {...main.nonNulls, ...extra.map((p) => p.file), ...covers.nonNulls};
  }

  Future<Set<String>> _unusedPhotos(Set<String> candidates) async {
    if (candidates.isEmpty) return {};
    return candidates.difference(await usedPhotos());
  }

  Future<void> _write(Recipe recipe) async {
    await _db
        .into(_db.recipes)
        .insertOnConflictUpdate(
          RecipesCompanion.insert(
            id: recipe.id,
            title: Value(recipe.title),
            description: Value(recipe.description),
            source: Value(recipe.source),
            notes: Value(recipe.notes),
            servings: Value(recipe.servings),
            servingsUnit: Value(recipe.servingsUnit),
            prepMinutes: Value(recipe.prepMinutes),
            cookMinutes: Value(recipe.cookMinutes),
            restMinutes: Value(recipe.restMinutes),
            timesCooked: Value(recipe.timesCooked),
            mainPhoto: Value(recipe.mainPhoto),
            isFavorite: Value(recipe.isFavorite),
            rating: Value(_halves(recipe.rating)),
            status: Value(recipe.status?.code),
            videoLinks: Value(recipe.videoLinks.join('\n')),
            bookId: Value(recipe.bookId),
            bookPage: Value(recipe.bookPage),
            createdAt: recipe.createdAt,
            updatedAt: recipe.updatedAt,
            deletedAt: Value(recipe.deletedAt),
          ),
        );
    await (_db.delete(
      _db.ingredients,
    )..where((i) => i.recipeId.equals(recipe.id))).go();
    await (_db.delete(
      _db.recipeSteps,
    )..where((s) => s.recipeId.equals(recipe.id))).go();
    await (_db.delete(
      _db.recipePhotos,
    )..where((p) => p.recipeId.equals(recipe.id))).go();
    await (_db.delete(
      _db.recipeEquipment,
    )..where((e) => e.recipeId.equals(recipe.id))).go();
    await _writeLabels(recipe);
    await _db.batch((batch) {
      batch.insertAll(_db.recipePhotos, [
        for (final (index, file) in recipe.extraPhotos.indexed)
          RecipePhotosCompanion.insert(
            recipeId: recipe.id,
            position: index,
            file: file,
          ),
      ]);
      batch.insertAll(_db.recipeEquipment, [
        for (final (index, id) in recipe.equipmentIds.indexed)
          RecipeEquipmentCompanion.insert(
            recipeId: recipe.id,
            position: index,
            equipmentId: id,
          ),
      ]);
      batch.insertAll(_db.ingredients, [
        for (final (index, line) in recipe.ingredients.indexed)
          IngredientsCompanion.insert(
            id: line.id,
            recipeId: recipe.id,
            position: index,
            isSection: Value(line.isSection),
            name: Value(line.name),
            quantity: Value(line.quantity),
            unit: Value(line.unit),
            note: Value(line.note),
            optional: Value(line.optional),
            substitutes: Value(line.substitutes),
            linkedRecipeId: Value(line.linkedRecipeId),
          ),
      ]);
      batch.insertAll(_db.recipeSteps, [
        for (final (index, step) in recipe.steps.indexed)
          RecipeStepsCompanion.insert(
            id: step.id,
            recipeId: recipe.id,
            position: index,
            title: Value(step.title),
            body: Value(step.text),
          ),
      ]);
    });
  }

  /// Réécrit le classement de la recette en gardant le rang des éléments déjà
  /// rattachés (ordre personnalisé d'une collection) ; un nouvel élément se
  /// place en dernier.
  Future<void> _writeLabels(Recipe recipe) async {
    final current = {
      for (final row in await (_db.select(
        _db.recipeLabels,
      )..where((l) => l.recipeId.equals(recipe.id))).get())
        row.labelId: row.sortIndex,
    };
    await (_db.delete(
      _db.recipeLabels,
    )..where((l) => l.recipeId.equals(recipe.id))).go();
    for (final labelId in recipe.labelIds.toSet()) {
      var sortIndex = current[labelId];
      if (sortIndex == null) {
        final last = await _db
            .customSelect(
              'SELECT MAX(sort_index) AS last FROM recipe_labels WHERE label_id = ?',
              variables: [Variable.withString(labelId)],
            )
            .getSingle();
        sortIndex = (last.read<int?>('last') ?? -1) + 1;
      }
      await _db
          .into(_db.recipeLabels)
          .insert(
            RecipeLabelsCompanion.insert(
              recipeId: recipe.id,
              labelId: labelId,
              sortIndex: Value(sortIndex),
            ),
          );
    }
  }

  /// Note l'ouverture de la fiche (recettes récentes), sans toucher à la date
  /// de modification.
  Future<void> markViewed(String id) {
    return (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
      RecipesCompanion(lastViewedAt: Value(_clock())),
    );
  }

  Future<Recipe> _withChildren(RecipeRow row) async {
    final ingredients =
        await (_db.select(_db.ingredients)
              ..where((i) => i.recipeId.equals(row.id))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get();
    final steps =
        await (_db.select(_db.recipeSteps)
              ..where((s) => s.recipeId.equals(row.id))
              ..orderBy([(s) => OrderingTerm.asc(s.position)]))
            .get();
    final photos =
        await (_db.select(_db.recipePhotos)
              ..where((p) => p.recipeId.equals(row.id))
              ..orderBy([(p) => OrderingTerm.asc(p.position)]))
            .get();
    final labels = await (_db.select(
      _db.recipeLabels,
    )..where((l) => l.recipeId.equals(row.id))).get();
    final equipment =
        await (_db.select(_db.recipeEquipment)
              ..where((e) => e.recipeId.equals(row.id))
              ..orderBy([(e) => OrderingTerm.asc(e.position)]))
            .get();
    return _fromRow(row).copyWith(
      extraPhotos: [for (final p in photos) p.file],
      equipmentIds: [for (final e in equipment) e.equipmentId],
      labelIds: [for (final l in labels) l.labelId],
      ingredients: [
        for (final i in ingredients)
          IngredientLine(
            id: i.id,
            isSection: i.isSection,
            name: i.name,
            quantity: i.quantity,
            unit: i.unit,
            note: i.note,
            optional: i.optional,
            substitutes: i.substitutes,
            linkedRecipeId: i.linkedRecipeId,
          ),
      ],
      steps: [
        for (final s in steps)
          RecipeStep(id: s.id, title: s.title, text: s.body),
      ],
    );
  }

  static List<String> _lines(String text) =>
      text.isEmpty ? const [] : text.split('\n');

  static Recipe _fromRow(RecipeRow row) => Recipe(
    id: row.id,
    title: row.title,
    description: row.description,
    source: row.source,
    notes: row.notes,
    servings: row.servings,
    servingsUnit: row.servingsUnit,
    prepMinutes: row.prepMinutes,
    cookMinutes: row.cookMinutes,
    restMinutes: row.restMinutes,
    timesCooked: row.timesCooked,
    mainPhoto: row.mainPhoto,
    isFavorite: row.isFavorite,
    rating: row.rating == null ? null : row.rating! / 2,
    status: RecipeStatus.fromCode(row.status),
    lastViewedAt: row.lastViewedAt,
    videoLinks: _lines(row.videoLinks),
    bookId: row.bookId,
    bookPage: row.bookPage,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
  );

  // --- Recherches enregistrées (synchronisées) ---

  /// Les recherches enregistrées, dans l'ordre où elles ont été créées.
  Stream<List<SavedSearch>> watchSavedSearches() {
    final query = _db.select(_db.savedSearches)
      ..where((s) => s.deletedAt.isNull())
      ..orderBy([(s) => OrderingTerm.asc(s.createdAt)]);
    return query.watch().map((rows) => [for (final r in rows) ?_search(r)]);
  }

  /// Toutes, supprimées comprises (sauvegarde, synchro).
  Future<List<SavedSearch>> getAllSavedSearches() async => [
    for (final r in await _db.select(_db.savedSearches).get()) ?_search(r),
  ];

  /// Enregistre une recherche ; une recherche du même nom (à la casse près)
  /// est remplacée.
  Future<SavedSearch> saveSearch({
    required String name,
    String query = '',
    RecipeFilter filter = const RecipeFilter(),
  }) async {
    final now = _clock();
    final id = SavedSearch.idFor(name);
    final existing = await (_db.select(
      _db.savedSearches,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    final search = SavedSearch.create(
      name: name,
      query: query,
      filter: filter,
      now: now,
    ).copyWith(createdAt: existing?.createdAt);
    await putSavedSearch(search);
    return search;
  }

  Future<void> deleteSavedSearch(SavedSearch search) {
    final now = _clock();
    return putSavedSearch(
      search.copyWith(updatedAt: now, deletedAt: () => now),
    );
  }

  /// Remet une recherche supprimée (« Annuler »).
  Future<void> restoreSavedSearch(SavedSearch search) => putSavedSearch(
    search.copyWith(updatedAt: _clock(), deletedAt: () => null),
  );

  Future<void> putSavedSearch(SavedSearch search) => _db
      .into(_db.savedSearches)
      .insertOnConflictUpdate(
        SavedSearchesCompanion.insert(
          id: search.id,
          name: search.name,
          data: Value(jsonEncode(search.toJson())),
          createdAt: search.createdAt,
          updatedAt: search.updatedAt,
          deletedAt: Value(search.deletedAt),
        ),
      );

  static SavedSearch? _search(SavedSearchRow r) {
    Object? json;
    try {
      json = jsonDecode(r.data);
    } on FormatException {
      json = null;
    }
    return SavedSearch.fromJson(
      json is Map ? {...json, 'name': r.name} : {'name': r.name},
      id: r.id,
      now: r.updatedAt,
      createdAt: r.createdAt,
      updatedAt: r.updatedAt,
      deletedAt: r.deletedAt,
    );
  }

  // --- Livres de cuisine ---

  /// Les livres (hors corbeille), par titre.
  Stream<List<Book>> watchBooks() {
    final query = _db.select(_db.books)..where((b) => b.deletedAt.isNull());
    return query.watch().map(
      (rows) => [for (final r in rows) _book(r)]
        ..sort((a, b) => Book.keyOf(a.title).compareTo(Book.keyOf(b.title))),
    );
  }

  /// Tous les livres, supprimés compris (sauvegarde, synchro).
  Future<List<Book>> getAllBooks() async => [
    for (final r in await _db.select(_db.books).get()) _book(r),
  ];

  Future<Book?> getBook(String id) async {
    final row = await (_db.select(
      _db.books,
    )..where((b) => b.id.equals(id))).getSingleOrNull();
    return row == null ? null : _book(row);
  }

  Future<Book> createBook({
    required String title,
    String authors = '',
    String publisher = '',
    int? year,
    String isbn = '',
    String? cover,
  }) async {
    final now = _clock();
    final book = Book(
      id: newId(),
      title: title.trim(),
      authors: authors.trim(),
      publisher: publisher.trim(),
      year: year,
      isbn: isbn.trim(),
      cover: cover,
      createdAt: now,
      updatedAt: now,
    );
    await putBook(book);
    return book;
  }

  Future<void> saveBook(Book book) =>
      putBook(book.copyWith(updatedAt: _clock()));

  /// Met le livre à la corbeille ; ses recettes gardent leur lien (le livre
  /// peut revenir par « Annuler » ou la synchro).
  Future<void> deleteBook(Book book) {
    final now = _clock();
    return putBook(book.copyWith(updatedAt: now, deletedAt: () => now));
  }

  Future<void> restoreBook(Book book) =>
      putBook(book.copyWith(updatedAt: _clock(), deletedAt: () => null));

  Future<void> putBook(Book book) => _db
      .into(_db.books)
      .insertOnConflictUpdate(
        BooksCompanion.insert(
          id: book.id,
          title: book.title,
          authors: Value(book.authors),
          publisher: Value(book.publisher),
          year: Value(book.year),
          isbn: Value(book.isbn),
          cover: Value(book.cover),
          notes: Value(book.notes),
          createdAt: book.createdAt,
          updatedAt: book.updatedAt,
          deletedAt: Value(book.deletedAt),
        ),
      );

  /// Rattache des recettes à un livre (liens faits depuis « Source ») :
  /// [pages] donne la page de chaque recette.
  Future<void> linkToBook(String bookId, Map<String, String> pages) =>
      _db.transaction(() async {
        final now = _clock();
        for (final e in pages.entries) {
          await (_db.update(
            _db.recipes,
          )..where((r) => r.id.equals(e.key))).write(
            RecipesCompanion(
              bookId: Value(bookId),
              bookPage: Value(e.value),
              updatedAt: Value(now),
            ),
          );
        }
      });

  static Book _book(BookRow r) => Book(
    id: r.id,
    title: r.title,
    authors: r.authors,
    publisher: r.publisher,
    year: r.year,
    isbn: r.isbn,
    cover: r.cover,
    notes: r.notes,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    deletedAt: r.deletedAt,
  );
}

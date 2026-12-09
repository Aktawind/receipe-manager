import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/durations.dart';
import '../../core/format/text_search.dart';
import '../../core/widgets/name_dialog.dart';
import '../../data/app_services.dart';
import '../../domain/label.dart';
import '../../domain/recipe.dart';
import '../../domain/recipe_filter.dart';
import '../../domain/saved_search.dart';
import '../../l10n/app_localizations.dart';
import '../classification/labels_providers.dart';
import 'list/filter_sheet.dart' show missingName;
import 'recipe_providers.dart';

/// Les recherches enregistrées, synchronisées entre les appareils.
final savedSearchesProvider = StreamProvider<List<SavedSearch>>(
  (ref) => ref.watch(recipeRepositoryProvider).watchSavedSearches(),
);

/// Enregistre la recherche en cours (texte, filtres, tri) sous un nom.
Future<void> saveCurrentSearch(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final name = await askName(
    context,
    title: l10n.savedSearchSaveTitle,
    label: l10n.savedSearchName,
  );
  if (name == null || name.trim().isEmpty) return;
  await ref
      .read(recipeRepositoryProvider)
      .saveSearch(
        name: name.trim(),
        query: ref.read(recipeSearchProvider).trim(),
        filter: ref.read(recipeFilterProvider),
      );
}

/// « Mes recherches » : la liste, en grand. Renvoie `true` si une recherche a
/// été appliquée.
Future<bool> showSavedSearches(BuildContext context) async =>
    await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => const _SavedSearchesSheet(),
    ) ??
    false;

/// En haut du filtre : une ligne qui ouvre « Mes recherches » (avec leur
/// nombre), et de quoi enregistrer la recherche en cours.
class SavedSearchesSection extends ConsumerWidget {
  const SavedSearchesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(savedSearchesProvider).value ?? const [];
    final canSave =
        ref.watch(recipeFilterProvider).isActive ||
        ref.watch(recipeSearchProvider).trim().isNotEmpty;
    // Une seule ligne : la liste à droite d'un appui, « Enregistrer » au bout.
    return ListTile(
      key: const ValueKey('saved-searches-open'),
      leading: const Icon(Icons.bookmarks_outlined),
      title: Text(l10n.savedSearchesCount(saved.length)),
      subtitle: saved.isEmpty ? Text(l10n.savedSearchHelp) : null,
      onTap: saved.isEmpty
          ? null
          : () async {
              final navigator = Navigator.of(context);
              // Une recherche appliquée : le filtre se ferme aussi.
              if (await showSavedSearches(context)) navigator.pop();
            },
      trailing: IconButton(
        key: const ValueKey('saved-search-save'),
        tooltip: l10n.savedSearchSaveCurrent,
        icon: const Icon(Icons.bookmark_add_outlined),
        onPressed: canSave ? () => saveCurrentSearch(context, ref) : null,
      ),
    );
  }
}

/// Ce que fait une recherche, en une ligne : « Favoris · À tester · Durée
/// totale, au plus 30 min · Avec : poulet ».
String savedSearchSummary(
  AppLocalizations l10n,
  SavedSearch search,
  Map<String, Label> labels,
) {
  final f = search.filter;
  String statusName(RecipeStatus s) => switch (s) {
    RecipeStatus.toTest => l10n.statusToTest,
    RecipeStatus.toRetest => l10n.statusToRetest,
    RecipeStatus.toImprove => l10n.statusToImprove,
    RecipeStatus.validated => l10n.statusValidated,
  };
  return [
    if (search.query.trim().isNotEmpty) '« ${search.query.trim()} »',
    if (f.quick == QuickFilter.favorites) l10n.quickFavorites,
    for (final s in RecipeStatus.values)
      if (f.statuses.contains(s)) statusName(s),
    for (final info in MissingInfo.values)
      if (f.missing.contains(info)) missingName(l10n, info),
    for (final id in f.labelIds) ?labels[id]?.name,
    if (f.times.total case final m?)
      '${l10n.filterDurationTotal} ${formatMinutes(l10n, m)}',
    if (f.times.prep case final m?)
      '${l10n.filterDurationPrep} ${formatMinutes(l10n, m)}',
    if (f.times.cook case final m?)
      '${l10n.filterDurationCook} ${formatMinutes(l10n, m)}',
    if (f.equipmentIds.isNotEmpty)
      l10n.filterEquipmentSelected(f.equipmentIds.length),
    if (f.ingredients.all.isNotEmpty)
      l10n.ingredientsSumAll(f.ingredients.all.join(', ')),
    if (f.ingredients.any.isNotEmpty)
      l10n.ingredientsSumAny(f.ingredients.any.join(', ')),
    if (f.ingredients.none.isNotEmpty)
      l10n.ingredientsSumNone(f.ingredients.none.join(', ')),
  ].join(' · ');
}

class _SavedSearchesSheet extends ConsumerStatefulWidget {
  const _SavedSearchesSheet();

  @override
  ConsumerState<_SavedSearchesSheet> createState() =>
      _SavedSearchesSheetState();
}

class _SavedSearchesSheetState extends ConsumerState<_SavedSearchesSheet> {
  /// La dernière recherche supprimée, à remettre (« Annuler »).
  SavedSearch? _deleted;

  Future<void> _delete(SavedSearch search) async {
    setState(() => _deleted = search);
    await ref.read(recipeRepositoryProvider).deleteSavedSearch(search);
  }

  Future<void> _undo() async {
    final search = _deleted;
    if (search == null) return;
    setState(() => _deleted = null);
    await ref.read(recipeRepositoryProvider).restoreSavedSearch(search);
  }

  void _apply(SavedSearch search) {
    ref.read(recipeFilterProvider.notifier).apply(search.filter);
    ref.read(recipeSearchProvider.notifier).set(search.query);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final labels = {
      for (final l in ref.watch(labelsProvider).value ?? const <Label>[])
        l.id: l,
    };
    // Par ordre alphabétique : on retrouve une recherche par son nom.
    final saved = [...?ref.watch(savedSearchesProvider).value]
      ..sort(
        (a, b) =>
            normalizeForSearch(a.name).compareTo(normalizeForSearch(b.name)),
      );
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(l10n.savedSearches, style: theme.textTheme.titleLarge),
          ),
          if (_deleted case final deleted?)
            Padding(
              key: const ValueKey('saved-search-deleted'),
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.savedSearchDeleted(deleted.name),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('saved-search-undo'),
                    onPressed: _undo,
                    child: Text(l10n.undo),
                  ),
                ],
              ),
            ),
          Expanded(
            child: saved.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(l10n.savedSearchHelp),
                  )
                : ListView.separated(
                    // Marge du bas : barre de navigation Android.
                    padding: EdgeInsets.only(
                      bottom: 16 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: saved.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final search = saved[i];
                      final summary = savedSearchSummary(l10n, search, labels);
                      return ListTile(
                        key: ValueKey('saved-search-${search.id}'),
                        leading: const Icon(Icons.bookmark_outline),
                        title: Text(search.name),
                        subtitle: summary.isEmpty
                            ? null
                            : Text(
                                summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                        onTap: () => _apply(search),
                        trailing: IconButton(
                          key: ValueKey('saved-search-delete-${search.id}'),
                          tooltip: l10n.savedSearchDelete,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(search),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

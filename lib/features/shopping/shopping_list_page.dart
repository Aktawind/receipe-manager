import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/text_search.dart';
import '../../core/platform/export_actions.dart';
import '../../core/platform/speech_input.dart';
import '../../data/app_services.dart';
import '../../domain/shopping.dart';
import '../../domain/shopping_export.dart';
import '../../l10n/app_localizations.dart';
import 'add_to_shopping_sheet.dart';
import 'copy_dialog.dart';
import 'recipe_picker.dart';
import 'shopping_item_sheet.dart';
import 'shopping_page.dart';
import 'shopping_pdf.dart';
import 'shopping_providers.dart';

/// Une liste de courses : les produits à acheter, dans l'ordre choisi, puis
/// ceux du panier (cochés), et la saisie d'un produit en bas.
class ShoppingListPage extends ConsumerWidget {
  const ShoppingListPage({super.key, required this.listId});

  final String listId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(shoppingListProvider(listId));
    final list = async.value;
    if (list == null) {
      return Scaffold(appBar: AppBar());
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          // Des produits cochés : les supprimer d'un geste.
          if (list.inCart.isNotEmpty)
            IconButton(
              key: const ValueKey('shopping-remove-checked-top'),
              tooltip: l10n.removeChecked,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _removeChecked(context, ref, list),
            ),
          IconButton(
            key: const ValueKey('shopping-add-recipes'),
            tooltip: l10n.addRecipesToShopping,
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => _addRecipes(context, ref, list),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('shopping-list-menu'),
            onSelected: (action) async {
              if (action == 'copy') {
                await copyShoppingItems(context, ref, list);
                return;
              }
              if (action == 'remove-checked') {
                _removeChecked(context, ref, list);
                return;
              }
              if (action == 'share' || action == 'print') {
                await _export(context, ref, list, print: action == 'print');
                return;
              }
              if (action == 'delete') Navigator.of(context).pop();
              await runShoppingListAction(context, ref, list, action);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'share',
                child: ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: Text(l10n.shareShoppingList),
                ),
              ),
              PopupMenuItem(
                value: 'print',
                child: ListTile(
                  leading: const Icon(Icons.print_outlined),
                  title: Text(l10n.printShoppingList),
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                key: const ValueKey('shopping-menu-remove-checked'),
                value: 'remove-checked',
                enabled: list.inCart.isNotEmpty,
                child: Text(l10n.removeCheckedCount(list.inCart.length)),
              ),
              PopupMenuItem(
                key: const ValueKey('shopping-copy'),
                value: 'copy',
                child: Text(l10n.copyProducts),
              ),
              PopupMenuItem(
                value: 'rename',
                child: Text(l10n.renameShoppingList),
              ),
              PopupMenuItem(
                value: 'reuse',
                child: Text(l10n.reuseShoppingList),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text(l10n.deleteShoppingList),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _Items(list: list)),
          _AddBar(list: list),
        ],
      ),
    );
  }
}

/// Partage la liste en texte, ou l'imprime (PDF sur une page A4), rangée
/// par rayon ; seuls les produits encore à acheter y figurent.
Future<void> _export(
  BuildContext context,
  WidgetRef ref,
  ShoppingList list, {
  required bool print,
}) async {
  final l10n = AppLocalizations.of(context);
  final sections = ShoppingExport.sections(
    list,
    aisles: ref.read(aislesProvider).value ?? const <Aisle>[],
    memory: ref.read(productAislesProvider).value ?? const {},
    noAisle: l10n.noAisle,
  );
  final export = ref.read(exportActionsProvider);
  if (print) {
    await export.printPdf(
      await ShoppingPdf.build(list.name, sections),
      name: list.name,
    );
  } else {
    await export.shareText(
      ShoppingExport.text(list.name, sections),
      subject: list.name,
    );
  }
}

/// Choisir des recettes, puis leurs ingrédients à ajouter à [list].
Future<void> _addRecipes(
  BuildContext context,
  WidgetRef ref,
  ShoppingList list,
) async {
  final ids = await pickRecipes(context);
  if (ids == null || ids.isEmpty || !context.mounted) return;
  final repository = ref.read(recipeRepositoryProvider);
  final recipes = [for (final id in ids) ?await repository.getRecipe(id)];
  if (!context.mounted || recipes.isEmpty) return;
  await showAddToShoppingSheet(context, recipes: recipes, listId: list.id);
}

/// Enregistre les produits de [list].
Future<void> _saveItems(
  WidgetRef ref,
  ShoppingList list,
  List<ShoppingItem> items,
) => ref.read(shoppingRepositoryProvider).save(list.copyWith(items: items));

/// Supprime de la liste les produits cochés (le panier), avec « Annuler ».
void _removeChecked(BuildContext context, WidgetRef ref, ShoppingList list) {
  final l10n = AppLocalizations.of(context);
  final before = list.items;
  final removed = list.inCart.length;
  if (removed == 0) return;
  _saveItems(ref, list, list.toBuy);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        content: Text(l10n.checkedRemoved(removed)),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => _saveItems(ref, list, before),
        ),
      ),
    );
}

class _Items extends ConsumerWidget {
  const _Items({required this.list});

  final ShoppingList list;

  void _toggle(WidgetRef ref, ShoppingItem item) {
    _saveItems(ref, list, [
      for (final i in list.items)
        if (i.id == item.id) i.copyWith(checked: !i.checked) else i,
    ]);
  }

  void _remove(BuildContext context, WidgetRef ref, ShoppingItem item) {
    final l10n = AppLocalizations.of(context);
    final before = list.items;
    _saveItems(ref, list, [
      for (final i in before)
        if (i.id != item.id) i,
    ]);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(l10n.productRemoved(item.name)),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => _saveItems(ref, list, before),
          ),
        ),
      );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    ShoppingItem item,
    String? aisleId,
  ) async {
    final aisles = ref.read(aislesProvider).value ?? const <Aisle>[];
    final result = await showShoppingItemSheet(
      context,
      item,
      aisles: aisles,
      aisleId: aisleId,
    );
    if (result == null || !context.mounted) return;
    if (result.removed) {
      _remove(context, ref, item);
      return;
    }
    final edited = result.item!;
    // Rangé à la main : le produit retournera dans ce rayon.
    if (edited.aisleId != null && edited.aisleId != aisleId) {
      await ref
          .read(shoppingRepositoryProvider)
          .rememberAisle(edited.name, edited.aisleId!);
    }
    await _saveItems(ref, list, [
      for (final i in list.items)
        if (i.id == item.id) edited else i,
    ]);
  }

  /// Déplace un produit au sein de son rayon ([group] : les produits à
  /// acheter de ce rayon, dans l'ordre affiché).
  void _reorder(WidgetRef ref, List<ShoppingItem> group, int from, int to) {
    final reordered = [...group];
    reordered.insert(to, reordered.removeAt(from));
    // Les produits du rayon reprennent leurs places, dans le nouvel ordre.
    final ids = {for (final i in group) i.id};
    final queue = [...reordered];
    _saveItems(ref, list, [
      for (final i in list.items)
        if (ids.contains(i.id)) queue.removeAt(0) else i,
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (list.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.add_shopping_cart,
                size: 64,
                color: theme.colorScheme.secondary,
              ),
              const SizedBox(height: 16),
              Text(l10n.shoppingListEmpty, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(l10n.shoppingListEmptyHint, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    final aisles = ref.watch(aislesProvider).value ?? const <Aisle>[];
    final memory = ref.watch(productAislesProvider).value ?? const {};
    final sections = ShoppingExport.sections(
      list,
      aisles: aisles,
      memory: memory,
      noAisle: l10n.noAisle,
    );
    final aisleOfItem = {
      for (final section in sections)
        for (final item in section.items) item.id: section.aisleId,
    };
    String? aisleOf(ShoppingItem item) => aisleOfItem[item.id];
    final inCart = list.inCart;

    Widget row(ShoppingItem item, {int? index}) => Dismissible(
      key: ValueKey('dismiss-${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => _remove(context, ref, item),
      child: _ItemTile(
        item: item,
        index: index,
        onToggle: () => _toggle(ref, item),
        onEdit: () => _edit(context, ref, item, aisleOf(item)),
      ),
    );

    Widget header(String text, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );

    return CustomScrollView(
      slivers: [
        for (final (aisleId: id, :name, :items) in sections) ...[
          SliverToBoxAdapter(
            key: ValueKey('aisle-${id ?? 'other'}'),
            child: header(name),
          ),
          SliverReorderableList(
            itemCount: items.length,
            onReorderItem: (from, to) => _reorder(ref, items, from, to),
            itemBuilder: (context, index) => Material(
              key: ValueKey(items[index].id),
              child: row(items[index], index: index),
            ),
          ),
        ],
        if (inCart.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: header(
                l10n.inCartSection(inCart.length),
                trailing: TextButton.icon(
                  key: const ValueKey('shopping-remove-checked'),
                  onPressed: () => _removeChecked(context, ref, list),
                  icon: const Icon(Icons.remove_done, size: 18),
                  label: Text(l10n.removeChecked),
                ),
              ),
            ),
          ),
          SliverList.list(children: [for (final item in inCart) row(item)]),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }
}

/// Une ligne de la liste, compacte : case, quantité et nom ; en petit
/// dessous, le commentaire et les recettes. Toucher la ligne coche le
/// produit ; ✎ ouvre sa fiche (détail par recette, modifier).
class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.onToggle,
    required this.onEdit,
    this.index,
  });

  final ShoppingItem item;

  /// Sa place dans son rayon (poignée de déplacement) ; `null` dans le
  /// panier.
  final int? index;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final checked = item.checked;
    final details = [if (item.note.isNotEmpty) item.note];
    final recipes = {
      for (final s in item.sources)
        if (s.recipeTitle.isNotEmpty) s.recipeTitle,
    };
    final small = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
      height: 1.2,
    );
    return InkWell(
      key: ValueKey('shopping-item-${item.id}'),
      onTap: onToggle,
      onLongPress: onEdit,
      child: Padding(
        padding: const EdgeInsets.only(left: 4, right: 4),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (_) => onToggle(),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          if (item.amount.isNotEmpty)
                            TextSpan(
                              text: '${item.amount} ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          TextSpan(text: item.name),
                        ],
                      ),
                      style: checked
                          ? TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: scheme.onSurfaceVariant,
                            )
                          : theme.textTheme.bodyLarge,
                    ),
                    if (details.isNotEmpty)
                      Text(details.join(' · '), style: small),
                    if (recipes.isNotEmpty)
                      Text(
                        recipes.join(', '),
                        style: small?.copyWith(fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              key: ValueKey('shopping-item-edit-${item.id}'),
              tooltip: l10n.editProduct,
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
              icon: Icon(
                Icons.edit_outlined,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (index != null)
              ReorderableDragStartListener(
                index: index!,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.drag_handle,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                    semanticLabel: l10n.moveProduct,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// La saisie en bas de la liste : une ligne (« 2 kg de pommes de terre »),
/// avec les produits déjà achetés en suggestion, et le micro.
class _AddBar extends ConsumerStatefulWidget {
  const _AddBar({required this.list});

  final ShoppingList list;

  @override
  ConsumerState<_AddBar> createState() => _AddBarState();
}

class _AddBarState extends ConsumerState<_AddBar> {
  TextEditingController? _controller;
  FocusNode? _focus;

  /// Le micro est ouvert (dictée continue).
  var _listening = false;

  /// Ce que la dictée entend en ce moment, puis le dernier produit ajouté.
  var _heard = '';
  var _lastAdded = '';

  /// Ajoute les produits de [lines] à la liste telle qu'elle est en base
  /// (deux phrases dictées coup sur coup ne s'écrasent pas). Renvoie le
  /// nombre de produits ajoutés.
  Future<int> _add(List<String> lines) async {
    final repository = ref.read(shoppingRepositoryProvider);
    final list = await repository.getList(widget.list.id) ?? widget.list;
    var items = list.items;
    var added = 0;
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      items = ShoppingProducts.merge(items, ShoppingProducts.parse(line));
      added++;
    }
    if (added == 0) return 0;
    await _saveItems(ref, list, items);
    return added;
  }

  Future<void> _addTyped(String text) async {
    final added = await _add([text]);
    if (added > 0) _controller?.clear();
  }

  Future<void> _toggleDictation() async {
    final speech = ref.read(speechInputProvider);
    if (_listening) {
      await speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _listening = true;
      _heard = '';
      _lastAdded = '';
    });
    await speech.start(
      onPartial: (text) {
        if (mounted) setState(() => _heard = text);
      },
      onResult: (text) async {
        // Une phrase = un produit ; « et » et les virgules séparent encore.
        final added = await _add(ShoppingProducts.splitDictation(text));
        if (mounted && added > 0) {
          setState(() {
            _heard = '';
            _lastAdded = text;
          });
        }
      },
      onStop: (reason) {
        if (!mounted) return;
        setState(() => _listening = false);
        final message = switch (reason) {
          SpeechStop.user => null,
          SpeechStop.unavailable => l10n.speechUnavailable,
          SpeechStop.permission => l10n.speechPermission,
          SpeechStop.error => l10n.speechError,
        };
        if (message != null) {
          messenger.showSnackBar(
            SnackBar(persist: false, content: Text(message)),
          );
        }
      },
    );
  }

  @override
  void dispose() {
    if (_listening) ref.read(speechInputProvider).stop();
    super.dispose();
  }

  Widget _listeningBanner(AppLocalizations l10n, ColorScheme scheme) {
    final text = _heard.isNotEmpty
        ? '« $_heard »'
        : _lastAdded.isNotEmpty
        ? l10n.dictationAdded(_lastAdded)
        : l10n.dictationHint;
    return Container(
      key: const ValueKey('shopping-listening'),
      color: scheme.primaryContainer,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Icon(Icons.mic, color: scheme.onPrimaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.dictationListening,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.onPrimaryContainer),
                ),
              ],
            ),
          ),
          FilledButton.tonalIcon(
            key: const ValueKey('shopping-dictation-stop'),
            onPressed: _toggleDictation,
            icon: const Icon(Icons.stop),
            label: Text(l10n.dictationStop),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final known = ref.watch(knownProductsProvider).value ?? const <String>[];
    final scheme = Theme.of(context).colorScheme;
    final bar = Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Autocomplete<String>(
                  optionsViewOpenDirection: OptionsViewOpenDirection.up,
                  optionsBuilder: (value) {
                    final typed = normalizeForSearch(value.text.trim());
                    // Pas de suggestion dès qu'une quantité est tapée.
                    if (typed.length < 2 || RegExp(r'\d').hasMatch(typed)) {
                      return const [];
                    }
                    return known
                        .where(
                          (name) =>
                              normalizeForSearch(name).startsWith(typed) &&
                              normalizeForSearch(name) != typed,
                        )
                        .take(5);
                  },
                  onSelected: _addTyped,
                  fieldViewBuilder: (context, controller, focus, submit) {
                    _controller = controller;
                    _focus = focus;
                    return TextField(
                      key: const ValueKey('shopping-add-field'),
                      controller: controller,
                      focusNode: focus,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: l10n.addProductHint,
                        labelText: l10n.addProduct,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (text) async {
                        await _addTyped(text);
                        _focus?.requestFocus();
                      },
                    );
                  },
                ),
              ),
              IconButton(
                key: const ValueKey('shopping-dictate'),
                tooltip: _listening ? l10n.dictationStop : l10n.dictateProducts,
                isSelected: _listening,
                icon: const Icon(Icons.mic_none),
                selectedIcon: const Icon(Icons.mic),
                onPressed: _toggleDictation,
              ),
              IconButton(
                key: const ValueKey('shopping-add'),
                tooltip: l10n.addProduct,
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => _addTyped(_controller?.text ?? ''),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [if (_listening) _listeningBanner(l10n, scheme), bar],
    );
  }
}

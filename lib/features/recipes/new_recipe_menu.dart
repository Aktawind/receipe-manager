import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/app_services.dart';
import '../../l10n/app_localizations.dart';

/// « Nouvelle recette » : l'importer (page web, texte, photo) ou la remplir
/// soi-même, dans un seul menu.
Future<void> showNewRecipeMenu(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    // Par-dessus la barre des onglets : la dernière ligne reste visible.
    useRootNavigator: true,
    // Toute la hauteur qu'il faut : les quatre choix sans défiler.
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      Widget item(String key, IconData icon, String title, String subtitle) =>
          ListTile(
            key: ValueKey('new-recipe-$key'),
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            onTap: () => Navigator.pop(context, key),
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  l10n.newRecipe,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              item(
                'web',
                Icons.public,
                l10n.newRecipeWeb,
                l10n.newRecipeWebHint,
              ),
              item(
                'texte',
                Icons.notes,
                l10n.newRecipeText,
                l10n.newRecipeTextHint,
              ),
              item(
                'photo',
                Icons.photo_camera_outlined,
                l10n.newRecipePhoto,
                l10n.newRecipePhotoHint,
              ),
              const Divider(height: 1),
              item(
                'vide',
                Icons.edit_note,
                l10n.newRecipeEmpty,
                l10n.newRecipeEmptyHint,
              ),
            ],
          ),
        ),
      );
    },
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'vide') {
    final recipe = await ref.read(recipeRepositoryProvider).create();
    if (!context.mounted) return;
    await context.push('/recettes/${recipe.id}/modifier?nouvelle=1');
  } else {
    await context.push('/recettes/importer?mode=$choice');
  }
}

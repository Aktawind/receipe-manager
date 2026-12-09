import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recettes/data/recipe_repository.dart';
import 'package:recettes/domain/label.dart';
import 'package:recettes/domain/recipe.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('la fiche montre statut, type de plat, catégorie, collections, '
      'recette liée, et le cœur change le favori', (tester) async {
    usePhoneSize(tester);
    final app = (await tester.runAsync(TestApp.create))!;
    final repo = app.services.recipes;

    final platsTartes = (await tester.runAsync(() async {
      final plats = await app.services.labels.findOrCreate(
        LabelKind.category,
        'Plats',
      );
      return app.services.labels.findOrCreate(
        LabelKind.category,
        'Tartes',
        parentId: plats.id,
      );
    }))!;
    final hiver = (await tester.runAsync(
      () => app.services.labels.findOrCreate(LabelKind.season, 'Hiver'),
    ))!;
    final recipeId = (await tester.runAsync(() async {
      final dough = await repo.save(
        (await repo.create()).copyWith(title: 'Pâte brisée'),
      );
      final tart = await repo.save(
        (await repo.create()).copyWith(
          title: 'Tarte aux poireaux',
          status: () => RecipeStatus.toTest,
          labelIds: [platsTartes.id, hiver.id],
          ingredients: [
            IngredientLine(id: RecipeRepository.newId(), name: 'poireaux'),
            IngredientLine(
              id: RecipeRepository.newId(),
              name: 'Pâte brisée',
              quantity: 1,
              linkedRecipeId: dough.id,
            ),
          ],
        ),
      );
      return tart.id;
    }))!;
    await app.pump(tester);

    await tester.tap(find.text('Tarte aux poireaux'));
    await settle(tester);
    expect(find.text('À tester'), findsOneWidget);
    expect(find.text('Plats › Tartes'), findsOneWidget);
    expect(find.text('Hiver'), findsOneWidget);

    // Le cœur de la barre du haut bascule le favori.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pump();
    await tester.tap(find.byTooltip('Ajouter aux favoris'));
    await settle(tester);
    final favorite = (await tester.runAsync(
      () async => (await repo.getRecipe(recipeId))!.isFavorite,
    ))!;
    expect(favorite, isTrue);
    expect(find.byTooltip('Retirer des favoris'), findsOneWidget);

    // La pâte est une ligne des ingrédients : un appui ouvre sa fiche.
    await scrollTo(tester, find.textContaining('Pâte brisée'));
    await tester.tap(find.textContaining('Pâte brisée'));
    await settle(tester);
    expect(find.text('Pâte brisée'), findsOneWidget);
    expect(find.text('Tarte aux poireaux'), findsNothing);
  });

  testWidgets('quantité en unités (12 blinis), statut modifiable d’un geste', (
    tester,
  ) async {
    usePhoneSize(tester);
    final app = (await tester.runAsync(TestApp.create))!;
    final repo = app.services.recipes;
    final id = (await tester.runAsync(() async {
      final created = await repo.create();
      final saved = await repo.save(
        created.copyWith(
          title: 'Blinis',
          servings: () => 12,
          servingsUnit: 'blinis',
        ),
      );
      return saved.id;
    }))!;
    await app.pump(tester);
    // La liste annonce « 12 blinis », pas « 12 portions ».
    expect(find.textContaining('12 blinis'), findsOneWidget);

    await tester.tap(find.text('Blinis'));
    await settle(tester);
    expect(find.text('Quantité'), findsOneWidget);
    expect(find.text('12 blinis'), findsOneWidget);

    // Une nouvelle recette est « à tester » ; on la valide d'un geste.
    await tester.tap(find.text('À tester'));
    await settle(tester);
    await tester.tap(find.text('Validée'), warnIfMissed: false);
    await settle(tester);
    final status = (await tester.runAsync(
      () async => (await repo.getRecipe(id))!.status,
    ))!;
    expect(status, RecipeStatus.validated);
    expect(find.text('Validée'), findsOneWidget);
  });

  testWidgets('cocher une sous-catégorie coche sa catégorie mère', (
    tester,
  ) async {
    usePhoneSize(tester);
    final app = (await tester.runAsync(TestApp.create))!;
    final ids = (await tester.runAsync(() async {
      final labels = app.services.labels;
      final plats = await labels.findOrCreate(LabelKind.category, 'Plats');
      final tartes = await labels.findOrCreate(
        LabelKind.category,
        'Tartes salées',
        parentId: plats.id,
      );
      final recipe = await app.services.recipes.create();
      await app.services.recipes.save(recipe.copyWith(title: 'Quiche'));
      return (recipe.id, plats.id, tartes.id);
    }))!;
    await app.pump(tester);
    await tester.tap(find.text('Quiche'));
    await settle(tester);
    await tester.tap(find.byTooltip('Modifier'));
    await settle(tester);
    final choose = find.byKey(const ValueKey('classification-category'));
    await scrollTo(tester, choose);
    await tester.tap(choose);
    await settle(tester);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tartes salées'));
    await tester.pump();
    final parent = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'Plats'),
    );
    expect(parent.value, isTrue);
    await tester.tap(find.byKey(const ValueKey('label-picker-done')));
    await settle(tester);
    await goBack(tester);
    final saved = (await tester.runAsync(
      () => app.services.recipes.getRecipe(ids.$1),
    ))!;
    expect(saved.labelIds, containsAll([ids.$2, ids.$3]));
    // Nouvelle recette : « à tester » d'office.
    expect(saved.status, RecipeStatus.toTest);
  });
}

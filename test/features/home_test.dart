import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recettes/domain/planning.dart';
import 'package:recettes/domain/recipe.dart';

import '../helpers/test_app.dart';

void main() {
  final today = PlannedMeal.dayOf(DateTime.now());
  final dinner = DefaultMealSlots.idFor('Dîner');
  final lunch = DefaultMealSlots.idFor('Déjeuner');

  Future<TestApp> open(
    WidgetTester tester, {
    Future<void> Function(TestApp app)? seed,
  }) async {
    usePhoneSize(tester);
    final app = (await tester.runAsync(
      () => TestApp.create(initialLocation: '/accueil'),
    ))!;
    if (seed != null) await tester.runAsync(() => seed(app));
    await app.pump(tester);
    await settle(tester);
    return app;
  }

  testWidgets('l’accueil montre d’abord les repas du jour', (tester) async {
    late String quicheId;
    await open(
      tester,
      seed: (app) async {
        final repo = app.services.recipes;
        final quiche = await repo.create();
        await repo.save(quiche.copyWith(title: 'Quiche'));
        quicheId = quiche.id;
        await repo.setFavorite(quiche.id, true);
        final planning = app.services.planning;
        await planning.add(
          day: today,
          slotId: dinner,
          recipeId: quiche.id,
          recipeTitle: 'Quiche',
          servings: 4,
        );
        await planning.add(day: today, slotId: lunch, note: 'Cantine');
        // Un accompagnement du dîner : sous la recette.
        await planning.add(day: today, slotId: dinner, note: 'Salade verte');
      },
    );
    expect(find.text('Accueil'), findsWidgets);
    final todayTop = tester.getTopLeft(
      find.byKey(const ValueKey('home-today')),
    );
    final favoritesTop = tester.getTopLeft(
      find.byKey(const ValueKey('home-favorites')),
    );
    expect(todayTop.dy < favoritesTop.dy, isTrue);
    // En petites cartes côte à côte : le déjeuner avant le dîner (ordre des
    // créneaux), l'accompagnement sous la recette.
    final cantine = tester.getTopLeft(find.text('Cantine')).dx;
    final quiche = tester.getTopLeft(find.text('Quiche').first).dx;
    expect(cantine < quiche, isTrue);
    expect(find.text('DÉJEUNER'), findsOneWidget);
    expect(find.text('+ Salade verte'), findsOneWidget);
    // Plus de lien vers le planning dans cette rubrique.
    expect(find.byKey(const ValueKey('home-open-planning')), findsNothing);

    // Toucher la recette du jour ouvre sa fiche.
    await tester.ensureVisible(find.text('Quiche').first);
    await settle(tester);
    await tester.tap(find.text('Quiche').first);
    await settle(tester);
    expect(
      find.byKey(const ValueKey('recipe-add-to-shopping')),
      findsOneWidget,
    );
    expect(quicheId, isNotEmpty);
  });

  testWidgets('rien de prévu : le planificateur est proposé', (tester) async {
    await open(tester);
    expect(find.text('Rien de prévu aujourd\'hui.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-plan')));
    await settle(tester);
    expect(find.text('Planificateur'), findsOneWidget);
  });

  testWidgets('personnaliser : cacher une rubrique', (tester) async {
    final app = await open(tester);
    expect(find.byKey(const ValueKey('home-favorites')), findsOneWidget);
    // Plus de raccourcis (retour du 2026-12-09).
    expect(find.byKey(const ValueKey('home-shortcut-new')), findsNothing);
    // Réglages (roue dentée) → Écran d'accueil.
    await openSettings(tester);
    await scrollTo(tester, find.byKey(const ValueKey('settings-home')));
    await tester.tap(find.byKey(const ValueKey('settings-home')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('home-section-favorites')));
    await settle(tester);
    await goBack(tester);
    await goBack(tester);
    expect(find.byKey(const ValueKey('home-favorites')), findsNothing);
    expect(app.prefs.getStringList('home_sections'), contains('favorites:0'));
  });

  testWidgets('les statistiques, depuis l’accueil', (tester) async {
    await open(
      tester,
      seed: (app) async {
        final repo = app.services.recipes;
        for (final title in ['Quiche', 'Crêpes']) {
          final r = await repo.create();
          await repo.save(
            r.copyWith(
              title: title,
              status: () => title == 'Crêpes'
                  ? RecipeStatus.toTest
                  : RecipeStatus.validated,
            ),
          );
          if (title == 'Quiche') {
            await app.services.planning.add(
              day: today,
              slotId: dinner,
              recipeId: r.id,
              recipeTitle: title,
            );
          }
        }
      },
    );
    await tester.tap(find.byKey(const ValueKey('home-stats')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await settle(tester);
    expect(find.text('Statistiques'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-total')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-to-test')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-most-planned')),
        matching: find.text('Quiche'),
      ),
      findsOneWidget,
    );
    // Les recettes de saison : aucune n'a de saison ici.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stats-in-season')),
        matching: find.text('0'),
      ),
      findsOneWidget,
    );
    expect(find.text('Les mieux notées'), findsNothing);
  });
}

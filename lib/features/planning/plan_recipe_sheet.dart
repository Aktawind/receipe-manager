import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/app_services.dart';
import '../../domain/planning.dart';
import '../../domain/recipe.dart';
import '../../l10n/app_localizations.dart';
import '../recipes/recipe_scale.dart';
import 'planning_providers.dart';

/// « Planifier » depuis la fiche d'une recette : le jour, le créneau et le
/// nombre de personnes ([servings] : celui affiché sur la fiche).
Future<void> showPlanRecipeSheet(
  BuildContext context, {
  required Recipe recipe,
  int? servings,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) =>
      _PlanRecipeSheet(recipe: recipe, servings: servings ?? recipe.servings),
);

class _PlanRecipeSheet extends ConsumerStatefulWidget {
  const _PlanRecipeSheet({required this.recipe, required this.servings});

  final Recipe recipe;
  final int? servings;

  @override
  ConsumerState<_PlanRecipeSheet> createState() => _PlanRecipeSheetState();
}

class _PlanRecipeSheetState extends ConsumerState<_PlanRecipeSheet> {
  var _day = PlannedMeal.dayOf(DateTime.now());
  String? _slotId;
  late int? _servings = widget.servings;
  var _saving = false;

  DateTime get _today => PlannedMeal.dayOf(DateTime.now());

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(_today.year - 1),
      lastDate: DateTime(_today.year + 2),
    );
    if (picked != null) setState(() => _day = PlannedMeal.dayOf(picked));
  }

  Future<void> _save(MealSlot slot) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final localizations = MaterialLocalizations.of(context);
    setState(() => _saving = true);
    await ref
        .read(planningRepositoryProvider)
        .add(
          day: _day,
          slotId: slot.id,
          recipeId: widget.recipe.id,
          recipeTitle: widget.recipe.title,
          servings: _servings,
        );
    final day = _day;
    ref.read(plannedWeekProvider.notifier).show(day);
    if (mounted) Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(
            l10n.plannedRecipe(slot.name, localizations.formatFullDate(day)),
          ),
          action: SnackBarAction(
            label: l10n.navPlanning,
            onPressed: () => router.go('/planning'),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final slots = [
      for (final s in ref.watch(mealSlotsProvider).value ?? const <MealSlot>[])
        if (!s.hidden) s,
    ];
    final slot =
        slots.where((s) => s.id == _slotId).firstOrNull ??
        // Par défaut : le dîner s'il existe, sinon le premier créneau.
        slots
            .where((s) => s.id == DefaultMealSlots.idFor('Dîner'))
            .firstOrNull ??
        slots.firstOrNull;
    final tomorrow = DateTime(_today.year, _today.month, _today.day + 1);
    final otherDay = _day != _today && _day != tomorrow;
    final recipe = widget.recipe;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.planRecipe, style: theme.textTheme.titleLarge),
            Text(
              recipe.title.trim().isEmpty ? l10n.untitledRecipe : recipe.title,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Text(l10n.planRecipeDay, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  key: const ValueKey('plan-today'),
                  label: Text(l10n.today),
                  selected: _day == _today,
                  onSelected: (_) => setState(() => _day = _today),
                ),
                ChoiceChip(
                  key: const ValueKey('plan-tomorrow'),
                  label: Text(l10n.tomorrow),
                  selected: _day == tomorrow,
                  onSelected: (_) => setState(() => _day = tomorrow),
                ),
                ChoiceChip(
                  key: const ValueKey('plan-other-day'),
                  avatar: const Icon(Icons.calendar_month_outlined, size: 18),
                  label: Text(
                    otherDay
                        ? MaterialLocalizations.of(context)
                              .formatMediumDate(_day)
                        : l10n.planRecipeOtherDay,
                  ),
                  selected: otherDay,
                  onSelected: (_) => _pickDay(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(l10n.planRecipeSlot, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final s in slots)
                  ChoiceChip(
                    key: ValueKey('plan-slot-${s.id}'),
                    label: Text(s.name),
                    selected: s.id == slot?.id,
                    onSelected: (_) => setState(() => _slotId = s.id),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    recipe.servingsUnit.isNotEmpty
                        ? l10n.quantityLabel
                        : l10n.servingsLabel,
                  ),
                ),
                IconButton(
                  tooltip: l10n.fewerServings,
                  onPressed: (_servings ?? 0) > 1
                      ? () => setState(() => _servings = _servings! - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  _servings == null
                      ? '–'
                      : servingsText(l10n, recipe, _servings!),
                  style: theme.textTheme.titleMedium,
                ),
                IconButton(
                  tooltip: l10n.moreServings,
                  onPressed: () =>
                      setState(() => _servings = (_servings ?? 0) + 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const ValueKey('plan-save'),
              onPressed: _saving || slot == null ? null : () => _save(slot),
              icon: const Icon(Icons.event_available),
              label: Text(l10n.addMeal),
            ),
          ],
        ),
      ),
    );
  }
}

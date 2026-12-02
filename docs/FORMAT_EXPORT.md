# Format des sauvegardes

Une sauvegarde est un fichier **ZIP** qui contient toutes les recettes, corbeille comprise, avec
leurs photos. C'est le même format qui servira à la synchronisation Google Drive (0.4).

```
recettes-2026-10-27-1430.zip
├── recettes.json        les données
└── photos/
    └── <nom>.jpg        une photo par fichier, nom référencé dans recettes.json
```

## Règles de compatibilité

- Le champ `version` indique la version du format (actuellement **15**).
- Toute version de l'application sait lire **toutes les versions précédentes** du format.
- Une sauvegarde d'une version **plus récente** que l'application est refusée, sans rien
  modifier (message : « Mets l'application à jour »).
- Un fichier invalide est refusé en entier : rien n'est importé partiellement.
- Toute évolution du format incrémente `version` et met à jour ce document.

## Historique des versions

| Version | Application | Changements |
|---|---|---|
| 1 | 0.1.0 | Première version : champs `notes` et `tips` (« Astuces ») |
| 2 | 0.1.0 (corrigée) | `tips` supprimé ; son contenu est fusionné dans `notes`. Titre optionnel `title` sur les étapes |
| 3 | 0.2.0 | Ajout de `favorite`, `rating`, `status`, `course`, `category`, `collections`, `extraPhotos`, `linkedRecipes` |
| 4 | 0.2.0 | Ajout de `servingsUnit` (« 12 blinis ») |
| 5 | 0.2.0 (test) | Ajout de `equipment` (noms), `videoLinks` et `ingredients[].substitutes` |
| 6 | 0.2.0 | Liste commune du matériel (`equipment` du document, `equipment` des recettes = identifiants) ; recettes liées dans les ingrédients (`ingredients[].linkedRecipe`), `linkedRecipes` disparaît |
| 7 | 0.3.0 | Classement commun : `labels` (document) et `labels` (recettes = identifiants) remplacent `course`, `category` et `collections`. Quatre familles ; les étiquettes (`tag`) et occasions (`occasion`) des versions de test sont lues comme des collections, le type de repas (`meal`) est ignoré |
| 8 | 0.4.0 | Nouveau statut `toRetest` (« à retester »). Le nombre de réalisations (`timesCooked`) n'est plus affiché mais reste écrit et lu |
| 9 | 0.10.0 | Listes de courses (`shoppingLists`), rayons (`aisles`) et rayon retenu pour chaque produit (`productAisles`), au niveau du document ; absents quand ils sont vides. Rien ne change pour les recettes |
| 10 | 0.11.0 | Planning des repas : créneaux (`mealSlots`) et repas (`plannedMeals`), au niveau du document ; absents quand ils sont vides |
| 11 | 0.11.0 | Planificateur : accompagnements (`sideDishes`) et planifications enregistrées (`plannerSetups`) |
| 12 | 0.11.0 | Types de plat d'un créneau (`mealSlots[].categories`) ; temps d'une planification `null` = sans limite |
| 13 | 0.11.0 | Recherches enregistrées (`savedSearches`), synchronisées ; avant, gardées sur l'appareil et absentes des sauvegardes |
| 14 | 1.1.0 | Livres de cuisine (`books`, avec leur couverture dans `photos/`) ; livre et page d'une recette (`book`, `bookPage`), écrits seulement quand ils sont renseignés |
| 15 | 1.1.2 | Note par demi-étoile : `rating` est un nombre de 0.5 à 5 par pas de 0.5 (`4.5`) ; une note ronde reste écrite en entier (`4`) |

Lecture d'une version 14 (et avant) : la note est un entier de 1 à 5 (des étoiles entières).

Lecture d'une version 13 (et avant) : pas de livres ; aucune recette n'est reliée à un livre (la
source reste telle quelle).

Lecture d'une version 12 (et avant) : pas de recherches enregistrées (celles de l'appareil restent).

Lecture d'une version 11 (et avant) : les créneaux proposent tous les types de plat ; le temps
des planifications est toujours un nombre.

Lecture d'une version 10 (et avant) : pas d'accompagnements ni de planifications enregistrées ;
les accompagnements fournis sont créés par l'application.

Lecture d'une version 9 (et avant) : pas de planning.

Lecture d'une version 8 (et avant) : pas de listes de courses ni de rayons ; une restauration qui
« remplace tout » garde alors les listes de l'appareil.

Lecture d'une version 6 (et 3 à 5) : `course`, `category` et `collections` en texte libre deviennent
le classement commun. Le type de plat devient la catégorie (« Plat » → « Plats »), la catégorie la
sous-catégorie ; les noms qui se ressemblent sont fusionnés (« Gâteau »/« Gâteaux », « Riz »/« Riz et
céréales ») ; les collections Printemps, Été, Automne, Hiver deviennent des saisons (les quatre
ensemble = « Toute saison ») ; toute autre collection reste une collection.

Lecture d'une version 5 (et 3, 4) : le matériel écrit en noms dans les recettes devient la liste
commune (un même nom, à la casse et aux accents près, donne un seul matériel, avec un identifiant
calculé à partir du nom) ; `linkedRecipes` devient des lignes d'ingrédients (une ligne qui porte
déjà le nom de la recette liée devient le lien, sinon une ligne est ajoutée à la fin).

Lecture d'une version 4 : `equipment`, `videoLinks` et `substitutes` sont vides.

Lecture d'une version 3 : `servingsUnit` est vide (des personnes).

Lecture d'une version 2 : les champs ajoutés par la version 3 prennent leur valeur neutre
(pas favori, pas de note, pas de statut, classement vide, aucune photo supplémentaire).

Lecture d'une version 1 : `notes` et `tips` sont fusionnés (séparés par une ligne vide) ; les
étapes n'ont pas de titre.

## `recettes.json` — version 11

```json
{
  "format": "recettes-backup",
  "version": 13,
  "exportedAt": "2026-10-27T14:30:00.000Z",
  "appVersion": "0.1.0",
  "equipment": [
    { "id": "…", "name": "Moule à tarte", "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ],
  "labels": [
    { "id": "…", "kind": "category", "name": "Viandes", "parentId": "<id de « Plats »>",
      "icon": "restaurant", "color": "caramel", "position": 0,
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ],
  "recipes": [
    {
      "id": "3f2c…",
      "title": "Quiche lorraine",
      "description": "",
      "source": "Livre de mamie, p. 12",
      "notes": "Précuire la pâte 10 min.",
      "servings": 6,
      "servingsUnit": "",
      "prepMinutes": 20,
      "cookMinutes": 35,
      "restMinutes": null,
      "timesCooked": 3,
      "mainPhoto": "8a1b….jpg",
      "extraPhotos": ["c04d….jpg"],
      "favorite": true,
      "rating": 4,
      "status": "validated",
      "equipment": ["<id de « Moule à tarte »>"],
      "labels": ["<id de « Viandes »>", "<id de « Hiver »>"],
      "videoLinks": ["https://youtu.be/…"],
      "createdAt": "2026-10-20T08:00:00.000Z",
      "updatedAt": "2026-10-27T12:00:00.000Z",
      "deletedAt": null,
      "ingredients": [
        { "id": "…", "section": true, "name": "Pour la pâte", "quantity": null,
          "unit": "", "note": "", "optional": false },
        { "id": "…", "section": false, "name": "farine", "quantity": 250,
          "unit": "g", "note": "", "optional": false },
        { "id": "…", "section": false, "name": "sel", "quantity": null,
          "unit": "", "note": "selon le goût", "optional": false }
      ],
      "steps": [
        { "id": "…", "title": "La pâte", "text": "Préparer la pâte." },
        { "id": "…", "title": "", "text": "Étaler et piquer le fond." }
      ]
    }
  ]
}
```

| Champ | Type | Remarque |
|---|---|---|
| `id` | texte | UUID, stable pour toujours (sert à fusionner et synchroniser) |
| `servings`, `*Minutes` | entier ou `null` | |
| `servingsUnit` | texte | ce que compte `servings` (« blinis », « ramequins »), vide = des personnes |
| `timesCooked` | entier | 0 par défaut |
| `mainPhoto` | texte ou `null` | nom d'un fichier de `photos/`, sans dossier |
| `createdAt`, `updatedAt`, `deletedAt` | date ISO 8601 UTC | `deletedAt` non nul = dans la corbeille |
| `extraPhotos` | liste de textes | photos après la principale, noms de fichiers de `photos/` |
| `favorite` | booléen | |
| `labels` (document) | liste d'objets | le classement commun : `kind` (`category`, `season`, `collection`, `cuisine`), `name`, `parentId` (sous-catégories), `icon`, `color` (clés du thème), `position`, dates ; `deletedAt` non nul = supprimé |
| `labels` (recette) | liste d'`id` | le classement de la recette |
| `rating` | entier 1 à 5 ou `null` | `null` = pas noté |
| `status` | `toTest`, `validated`, `toImprove` ou `null` | |
| `equipment` (document) | liste d'objets | la liste commune du matériel : `id`, `name`, dates ; `deletedAt` non nul = supprimé |
| `equipment` (recette) | liste d'`id` | matériel nécessaire, dans l'ordre d'affichage |
| `videoLinks` | liste de textes | liens vidéo |
| `ingredients[].linkedRecipe` | `id` ou `null` | l'ingrédient est une recette (pâte, sauce) ; `name` est alors son titre. Une recette supprimée depuis n'est simplement plus ouverte |
| `ingredients[].substitutes` | texte | remplaçants possibles (« huile de coco, margarine ») |
| `ingredients[].section` | booléen | vrai = titre de groupe (« Pour la pâte ») |
| `ingredients[].quantity` | nombre ou `null` | `null` = sans quantité précise |
| `steps[].text` | texte | `**gras**` et `*italique*` sont des marqueurs de mise en forme |
| `steps[].title` | texte | titre de la partie (« Biscuit »), vide le plus souvent ; porté par la première étape de la partie |
| `ingredients[].unit` | texte | forme canonique : `g`, `kg`, `ml`, `cl`, `L`, `c. à s.`, `c. à c.`, `pincée`… |

L'ordre des listes `ingredients` et `steps` est l'ordre d'affichage.

### Planificateur (version 11)

```json
{
  "sideDishes": [
    { "id": "…", "kind": "vegetable", "name": "Courgettes", "seasons": ["summer"], "position": 12,
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ],
  "plannerSetups": [
    { "id": "…", "name": "Semaine de travail",
      "slots": [ { "weekday": 1, "slot": "<id de « Dîner »>", "minutes": 30, "collection": null } ],
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ]
}
```

| Champ | Type | Remarque |
|---|---|---|
| `sideDishes[].kind` | `starch`, `protein` ou `vegetable` | féculent, protéine, légume |
| `sideDishes[].seasons` | liste de `spring`, `summer`, `autumn`, `winter` | vide = toute l'année |
| `plannerSetups[].slots[].weekday` | entier 1 à 7 | 1 = lundi |
| `plannerSetups[].slots[].minutes` | entier ou `null` | temps disponible pour ce repas ; `null` = sans limite (v12) ; absent = 30 |
| `plannerSetups[].slots[].collection` | `id` ou `null` | collection du classement à respecter |

### Livres de cuisine (version 14)

```json
{
  "books": [
    { "id": "…", "title": "Le grand livre de la pâtisserie", "authors": "Christophe Felder",
      "publisher": "Hachette Pratique", "year": 2014, "isbn": "9782012386716",
      "cover": "<uuid>.jpg", "notes": "",
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ],
  "recipes": [
    { "…": "…", "book": "<id du livre>", "bookPage": "42" }
  ]
}
```

| Champ | Type | Remarque |
|---|---|---|
| `books[].year` | entier ou `null` | |
| `books[].isbn` | texte | ISBN-13 (chiffres seuls) ou vide |
| `books[].cover` | texte ou `null` | nom d'un fichier de `photos/` ; ignoré s'il manque dans l'archive |
| `recipes[].book` | texte | absent : la recette n'est reliée à aucun livre |
| `recipes[].bookPage` | texte | « 42 », « 120-121 » ; absent : pas de page |

À l'import, un livre plus récent l'emporte (même règle que les recettes, `updatedAt`).

### Recherches enregistrées (version 13)

```json
{
  "savedSearches": [
    { "id": "<calculé à partir du nom>",
      "search": { "name": "Express", "query": "", "favorites": false, "labels": [],
                  "statuses": [], "total": 30, "prep": null, "cook": null, "equipment": [],
                  "all": [], "any": [], "none": [], "sort": "duration" },
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ]
}
```

| Champ | Type | Remarque |
|---|---|---|
| `savedSearches[].id` | texte | le même nom (à la casse près) donne le même identifiant sur tous les appareils |
| `savedSearches[].search` | objet | texte cherché, filtres (`labels`, `statuses`, temps en minutes, `equipment`, ingrédients `all` / `any` / `none`, `missing` : `category` / `season` / `status`, depuis la 1.1.3, absent quand vide) et tri ; un champ inconnu ou absent prend sa valeur neutre |

### Planning (version 10)

```json
{
  "mealSlots": [
    { "id": "…", "name": "Dîner", "position": 3, "hidden": false,
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ],
  "plannedMeals": [
    { "id": "…", "day": "2026-11-09", "slot": "<id de « Dîner »>",
      "recipe": "<id>", "recipeTitle": "Quiche lorraine", "servings": 4,
      "note": "", "leftoverOf": null, "position": 0,
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ]
}
```

| Champ | Type | Remarque |
|---|---|---|
| `mealSlots` | liste d'objets | les créneaux, dans l'ordre de `position` ; `hidden` = masqué dans le planning ; ceux fournis au départ ont un identifiant calculé à partir de leur nom |
| `mealSlots[].categories` | liste d'`id` (facultatif, v12) | les catégories (types de plat) que le planificateur propose pour ce créneau ; absent ou vide = toutes |
| `plannedMeals[].day` | texte `AAAA-MM-JJ` | le jour, sans heure |
| `plannedMeals[].recipe` | `id` ou `null` | `null` = une note libre (`note`, « Restaurant ») ; `recipeTitle` garde le titre au moment de l'ajout |
| `plannedMeals[].leftoverOf` | `id` ou `null` | les restes d'un autre repas (déjà cuisiné) |

### Courses (version 9)

```json
{
  "aisles": [
    { "id": "…", "name": "Épicerie salée", "position": 7,
      "createdAt": "…", "updatedAt": "…", "deletedAt": null }
  ],
  "productAisles": [
    { "key": "sauce soja", "aisle": "<id de « Épicerie salée »>", "updatedAt": "…" }
  ],
  "shoppingLists": [
    {
      "id": "…", "name": "Semaine", "createdAt": "…", "updatedAt": "…", "deletedAt": null,
      "items": [
        { "id": "…", "name": "Beurre", "quantity": 250, "unit": "g",
          "toBuy": "1 plaquette", "format": "doux", "note": "", "aisle": "<id>",
          "checked": false,
          "sources": [ { "recipe": "<id>", "title": "Quiche lorraine", "quantity": 125, "unit": "g" } ] }
      ]
    }
  ]
}
```

| Champ | Type | Remarque |
|---|---|---|
| `aisles` | liste d'objets | les rayons, dans l'ordre de `position` ; ceux fournis au départ ont un identifiant calculé à partir de leur nom |
| `productAisles[].key` | texte | nom du produit normalisé (minuscules, sans accents ni article, au singulier) |
| `shoppingLists[].items` | liste d'objets | les produits dans l'ordre affiché ; `quantity` = quantité nécessaire, `toBuy` = ce qu'on achète vraiment (texte libre), `checked` = dans le panier, `aisle` = `id` d'un rayon ou `null` |
| `items[].sources` | liste d'objets | les recettes qui ont demandé le produit (titre gardé tel qu'au moment de l'ajout) |

## Import

- **Fusionner** : les recettes absentes sont ajoutées ; une recette déjà présente n'est remplacée
  que si sa date `updatedAt` dans le fichier est plus récente. Rien n'est supprimé.
- **Remplacer tout** : toutes les recettes sont supprimées puis remplacées par celles du fichier.
- Dans les deux cas, une **sauvegarde automatique** est écrite juste avant dans le dossier
  interne de l'app (les 5 dernières sont gardées), et l'écriture se fait en une seule
  transaction.
- **Ajouter les absentes** (import Recipe Keeper) : seules les recettes dont l'`id` est inconnu
  sont ajoutées, celles qui existent déjà ne sont jamais modifiées.

## Import depuis Recipe Keeper

Réglages → Importer depuis Recipe Keeper, avec le ZIP produit par Recipe Keeper
(Paramètres → Exporter les recettes). Ce ZIP contient `recipes.html` et un dossier `images/`.

| Recipe Keeper | Recettes |
|---|---|
| `recipeId` | `id` (conservé : réimporter le même fichier n'ajoute rien) |
| nom, source, notes | `title`, `source`, `notes` |
| ingrédients (un paragraphe par ligne) | analysés par `IngredientText` ; un paragraphe en gras ou en majuscules est un titre de groupe |
| préparation | analysée par `StepText` |
| taille de portion | `servings` et `servingsUnit` : « 4 personnes » → 4 ; « 12 blinis » → 12 et « blinis ». Sans nombre (« Une dizaine »), le texte est ajouté en tête des notes (« Quantité : … ») |
| temps de préparation, de cuisson | `prepMinutes`, `cookMinutes` (0 = absent) |
| favori | `favorite` |
| note en étoiles | **non reprise** (choix de la personne qui utilise l'app) |
| catégorie `_A tester` | `status` = `toTest` (et pas une catégorie) |
| type de plat, catégorie, collections | catégorie, sous-catégorie, saisons et collections du classement commun (mêmes règles de fusion que la lecture d'une version 6) |
| photos | `mainPhoto` (la première) et `extraPhotos` |
| recettes liées | lignes d'ingrédients liées (`linkedRecipe`) : le renvoi `[recipe:Nom]` d'une ligne devient le lien, un lien absent du texte est ajouté à la fin de la liste ; dans les notes, le renvoi devient le simple nom |
| valeurs nutritionnelles | ajoutées en texte à la fin des notes |

## Synchronisation (0.4)

Le dossier Drive utilise le même format : chaque fichier de `recipes/`, `labels/`, `equipment/`, `aisles/`, `products/` et
`shopping/` (une liste de courses avec ses produits), `slots/` et `meals/` (planning), `sides/` et `setups/` (planificateur) est un document `recettes-backup` de la version courante qui ne contient **qu'un seul élément**,
et `media/` contient les photos sous leur nom. Les versions écartées d'un conflit sont dans
`history/`. Les sauvegardes automatiques sont dans `backups/` : un seul fichier
`sauvegarde-AAAA-MM-JJ-HHMM.json` par sauvegarde, au format `recettes-backup` **sans les photos**
(elles sont dans `media/`, qui n'est jamais vidé). Les anciennes versions du format restent lisibles de la même façon.

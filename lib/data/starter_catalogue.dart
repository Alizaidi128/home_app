import 'package:drift/drift.dart';

import 'db/database.dart';

/// Ali's own grocery catalogue, taken from his "Grocery Monthly Tracker"
/// Excel: the Lists tab (groups and items) and the December 2026 tab (unit,
/// estimated rate and usual quantity). Applied once when the database is
/// created or upgraded to schema 2, so every device starts with the same rate
/// list. It only ever fills gaps: it never overwrites a rate, unit or group
/// that has already been set in the app.
class StarterItem {
  const StarterItem(this.name, {this.unit = '', this.rate, this.qty});
  final String name;
  final String unit;
  final int? rate;
  final double? qty;
}

/// Groups in the order they appear in the Excel, with their items.
const starterCatalogue = <(String, List<StarterItem>)>[
  (
    'Meat',
    [
      StarterItem('Chicken', unit: 'kg', rate: 950, qty: 4),
      StarterItem('Beef', unit: 'kg', rate: 2900, qty: 1),
      StarterItem('Mutton'),
      StarterItem('Fish'),
    ],
  ),
  (
    'Vegetables',
    [
      StarterItem('Onion', unit: 'kg', rate: 100, qty: 5),
      StarterItem('Potato', unit: 'kg', rate: 60, qty: 10),
      StarterItem('Tomato', unit: 'kg', rate: 90, qty: 10),
      StarterItem('Garlic'),
      StarterItem('Ginger'),
      StarterItem('Green chilli'),
      StarterItem('Spinach'),
      StarterItem('Cauliflower'),
      StarterItem('Okra'),
      StarterItem('Carrot'),
      StarterItem('Cucumber'),
      StarterItem('Lemon'),
      StarterItem('Mix', unit: 'kg', rate: 150, qty: 10),
    ],
  ),
  (
    'Fruits',
    [
      StarterItem('Apple', unit: 'kg', rate: 300, qty: 10),
      StarterItem('Banana'),
      StarterItem('Orange'),
      StarterItem('Mango'),
      StarterItem('Grapes'),
      StarterItem('Pomegranate'),
    ],
  ),
  (
    'Dairy & Eggs',
    [
      StarterItem('Milk', unit: 'L', rate: 400, qty: 30),
      StarterItem('Yoghurt', unit: 'kg', rate: 500, qty: 3),
      StarterItem('Eggs', unit: 'dozen', rate: 400, qty: 3),
      StarterItem('Butter'),
      StarterItem('Cheese', unit: 'pcs', rate: 700, qty: 2),
      StarterItem('Cream'),
    ],
  ),
  (
    'Bakery',
    [
      StarterItem('Bread', unit: 'pcs', rate: 270, qty: 4),
      StarterItem('Rusk'),
      StarterItem('Biscuits', unit: 'pcs', rate: 250, qty: 5),
      StarterItem('Chips', unit: 'pcs', rate: 70, qty: 10),
    ],
  ),
  (
    'Staples',
    [
      StarterItem('Sugar', unit: 'kg', rate: 700, qty: 2),
      StarterItem('Flour', unit: 'kg', rate: 200, qty: 5),
      StarterItem('Rice', unit: 'kg', rate: 500, qty: 5),
      StarterItem('Daal', unit: 'kg', rate: 300, qty: 5),
      StarterItem('Oil', unit: 'L', rate: 600, qty: 5),
      StarterItem('Salt'),
    ],
  ),
  (
    'Tea & Spices',
    [
      StarterItem('Tea patti', unit: 'pcs', rate: 1800, qty: 1),
      StarterItem('Masalay', unit: 'pcs', rate: 150, qty: 10),
      StarterItem('Red chilli powder'),
      StarterItem('Turmeric'),
      StarterItem('Cumin'),
    ],
  ),
  (
    'Beverages',
    [
      StarterItem('Mineral water', unit: 'pcs', rate: 100, qty: 9),
      StarterItem('Juice'),
      StarterItem('Soft drinks'),
      StarterItem('Quice'),
    ],
  ),
  (
    'Baby',
    [
      StarterItem('Diapers', unit: 'pcs', rate: 2800, qty: 3),
      StarterItem('Baby wipes'),
      StarterItem('Baby milk'),
    ],
  ),
  (
    'Household',
    [
      StarterItem('Cleaning stuff'),
      StarterItem('Washing stuff'),
      StarterItem('Kitchen items'),
      StarterItem('Tissue', unit: 'pcs', rate: 200, qty: 2),
      StarterItem('Garbage bags'),
      StarterItem('Scotch Brite', unit: 'pcs', rate: 100, qty: 3),
      StarterItem('Lemon Max', unit: 'pcs', rate: 200, qty: 3),
      StarterItem('Phenyl', unit: 'pcs', rate: 350, qty: 2),
      StarterItem('Detergent', unit: 'pcs', rate: 1200, qty: 1),
      StarterItem('Softner', unit: 'pcs', rate: 500, qty: 1),
      StarterItem('Handwash', unit: 'pcs', rate: 150, qty: 2),
    ],
  ),
  (
    'Personal Care',
    [
      StarterItem('Shampoo', unit: 'pcs', rate: 600, qty: 1),
      StarterItem('Soap', unit: 'pcs', rate: 600, qty: 3),
      StarterItem('Toothpaste', unit: 'pcs', rate: 370, qty: 1),
      StarterItem('Personal care'),
      StarterItem('Toothbrush', unit: 'pcs', rate: 50, qty: 3),
      StarterItem('Shower Gel', unit: 'pcs', rate: 700, qty: 1),
      StarterItem('Roll on', unit: 'pcs', rate: 1000, qty: 2),
    ],
  ),
  (
    'Other',
    [
      StarterItem('Ketchup', unit: 'pcs', rate: 450, qty: 1),
      StarterItem('Mayo', unit: 'pcs', rate: 400, qty: 1),
      StarterItem('Cocoa Powder'),
    ],
  ),
];

/// Rates in the Excel are the December 2026 estimates.
final starterRateDate = DateTime(2026, 12, 1);

/// Starter groups that an older database already has under another name
/// (the schema-1 defaults), renamed instead of duplicated.
const _renamedGroups = {
  'Dairy and eggs': 'Dairy & Eggs',
  'Pantry': 'Staples',
  'Baby and care': 'Baby',
};

/// Adds the starter groups and items, filling gaps only. Safe to run again.
Future<void> applyStarterCatalogue(AppDatabase db) => db.transaction(() async {
  final cats = db.groceryCategories;
  final items = db.groceryItems;

  Future<GroceryCategory?> groupNamed(String name) => (db.select(
    cats,
  )..where((c) => c.name.lower().equals(name.toLowerCase()))).getSingleOrNull();

  for (final entry in _renamedGroups.entries) {
    final old = await groupNamed(entry.key);
    if (old != null && await groupNamed(entry.value) == null) {
      await (db.update(cats)..where((c) => c.id.equals(old.id))).write(
        GroceryCategoriesCompanion(name: Value(entry.value)),
      );
    }
  }

  // Starter groups first, in the Excel's order, then anything the user added.
  for (final (index, group) in starterCatalogue.indexed) {
    final (groupName, starterItems) = group;
    var cat = await groupNamed(groupName);
    if (cat == null) {
      final id = await db
          .into(cats)
          .insert(
            GroceryCategoriesCompanion.insert(
              name: groupName,
              sortOrder: Value(index),
            ),
          );
      cat = await (db.select(cats)..where((c) => c.id.equals(id))).getSingle();
    } else {
      await (db.update(cats)..where((c) => c.id.equals(cat!.id))).write(
        GroceryCategoriesCompanion(sortOrder: Value(index)),
      );
    }

    for (final s in starterItems) {
      final existing =
          await (db.select(items)
                ..where((i) => i.name.lower().equals(s.name.toLowerCase())))
              .getSingleOrNull();
      if (existing == null) {
        await db
            .into(items)
            .insert(
              GroceryItemsCompanion.insert(
                name: s.name,
                categoryId: cat.id,
                defaultUnit: Value(s.unit),
                rate: Value(s.rate),
                rateUpdatedOn: Value(s.rate == null ? null : starterRateDate),
                usualQty: Value(s.qty),
              ),
            );
        continue;
      }
      await (db.update(items)..where((i) => i.id.equals(existing.id))).write(
        GroceryItemsCompanion(
          defaultUnit: existing.defaultUnit.isEmpty
              ? Value(s.unit)
              : const Value.absent(),
          rate: existing.rate == null && s.rate != null
              ? Value(s.rate)
              : const Value.absent(),
          rateUpdatedOn: existing.rate == null && s.rate != null
              ? Value(starterRateDate)
              : const Value.absent(),
          usualQty: existing.usualQty == null && s.qty != null
              ? Value(s.qty)
              : const Value.absent(),
        ),
      );
    }
  }
});

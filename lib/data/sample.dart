import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// SAMPLE DATA ONLY. Replaced by the Drift database in the next phase.

class Cat {
  const Cat(this.name, this.icon, this.colorIndex);
  final String name;
  final IconData icon;
  final int colorIndex;
}

const categories = <Cat>[
  Cat('Rent', LucideIcons.house, 0),
  Cat('Groceries', LucideIcons.shoppingCart, 1),
  Cat('Utilities', LucideIcons.zap, 2),
  Cat('Transport', LucideIcons.car, 3),
  Cat('Dining', LucideIcons.utensils, 1),
  Cat('Other', LucideIcons.ellipsis, 3),
];

const userName = 'Ali';
const monthlyBudget = 180000;

const spentByCategory = <String, int>{
  'Rent': 65000,
  'Groceries': 21400,
  'Utilities': 14200,
  'Transport': 6800,
  'Dining': 3600,
  'Other': 1400,
};

int get totalSpent => spentByCategory.values.fold(0, (a, b) => a + b);

Cat catByName(String name) =>
    categories.firstWhere((c) => c.name == name, orElse: () => categories.last);

class Bill {
  const Bill(
    this.name,
    this.amount,
    this.dueInDays,
    this.icon, {
    this.paid = false,
  });
  final String name;
  final int amount;
  final int dueInDays;
  final IconData icon;
  final bool paid;
}

const bills = <Bill>[
  Bill('Electricity', 8400, 2, LucideIcons.zap),
  Bill('Internet', 3500, 4, LucideIcons.wifi),
  Bill('Gas', 1900, 9, LucideIcons.flame),
  Bill('House help', 6000, 12, LucideIcons.users),
  Bill('Rent', 65000, -6, LucideIcons.house, paid: true),
  Bill('Water', 1200, -3, LucideIcons.droplet, paid: true),
];

class Expense {
  const Expense(this.title, this.category, this.amount, this.when);
  final String title;
  final String category;
  final int amount;
  final String when;
}

const expenses = <Expense>[
  Expense('Imtiaz Super Market', 'Groceries', 6850, 'Today'),
  Expense('Careem ride', 'Transport', 780, 'Today'),
  Expense('Electricity bill', 'Utilities', 8400, 'Yesterday'),
  Expense('Lunch with family', 'Dining', 2200, 'Yesterday'),
  Expense('Fuel', 'Transport', 4500, '16 Dec'),
  Expense('Vegetables and fruit', 'Groceries', 2950, '15 Dec'),
  Expense('Monthly rent', 'Rent', 65000, '1 Dec'),
];

class GroceryItem {
  const GroceryItem(this.name, this.group, this.qty, this.price);
  final String name;
  final String group;
  final String qty;
  final int price;
}

const groceryItems = <GroceryItem>[
  GroceryItem('Onion', 'Vegetables', '2 kg', 360),
  GroceryItem('Potato', 'Vegetables', '3 kg', 450),
  GroceryItem('Tomato', 'Vegetables', '1 kg', 220),
  GroceryItem('Apple', 'Fruits', '1 kg', 480),
  GroceryItem('Banana', 'Fruits', '1 dozen', 300),
  GroceryItem('Chicken', 'Meat', '2 kg', 1100),
  GroceryItem('Beef', 'Meat', '1 kg', 1500),
  GroceryItem('Milk', 'Dairy and eggs', '4 L', 1000),
  GroceryItem('Eggs', 'Dairy and eggs', '2 dozen', 900),
  GroceryItem('Yoghurt', 'Dairy and eggs', '1 kg', 320),
  GroceryItem('Rice', 'Pantry', '5 kg', 1900),
  GroceryItem('Daal', 'Pantry', '2 kg', 700),
  GroceryItem('Cooking oil', 'Pantry', '3 L', 2400),
  GroceryItem('Tea patti', 'Pantry', '1 pack', 850),
  GroceryItem('Diapers', 'Baby and care', '1 pack', 2100),
  GroceryItem('Shampoo', 'Baby and care', '1', 650),
];

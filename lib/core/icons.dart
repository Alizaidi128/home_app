import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Icons are stored in the database as short keys and resolved here, so the
/// data layer never depends on Flutter. Lucide only.
const _icons = <String, IconData>{
  'house': LucideIcons.house,
  'shoppingCart': LucideIcons.shoppingCart,
  'zap': LucideIcons.zap,
  'car': LucideIcons.car,
  'utensils': LucideIcons.utensils,
  'ellipsis': LucideIcons.ellipsis,
  'wifi': LucideIcons.wifi,
  'flame': LucideIcons.flame,
  'droplet': LucideIcons.droplet,
  'users': LucideIcons.users,
  'receipt': LucideIcons.receipt,
  'smartphone': LucideIcons.smartphone,
  'tv': LucideIcons.tv,
  'shieldCheck': LucideIcons.shieldCheck,
  'wrench': LucideIcons.wrench,
  'graduationCap': LucideIcons.graduationCap,
};

IconData iconFor(String key) => _icons[key] ?? LucideIcons.ellipsis;

/// Keys offered when picking an icon for a bill.
const billIconKeys = <String>[
  'receipt',
  'zap',
  'wifi',
  'flame',
  'droplet',
  'house',
  'users',
  'smartphone',
  'tv',
  'shieldCheck',
  'wrench',
  'graduationCap',
];

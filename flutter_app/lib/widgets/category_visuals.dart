import 'package:flutter/material.dart';

/// Attractive original category graphics / illustrations for the sidebar
class CategoryVisualBadge extends StatelessWidget {
  const CategoryVisualBadge({
    super.key,
    required this.categoryName,
    this.size = 36,
  });

  final String categoryName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cat = categoryName.toLowerCase().trim();

    IconData icon = Icons.shopping_basket_rounded;
    Color bg = const Color(0xFFE8F5E9);
    Color fg = const Color(0xFF2E7D32);

    if (cat == 'all' || cat == 'all products') {
      icon = Icons.grid_view_rounded;
      bg = const Color(0xFFEDE7F6);
      fg = const Color(0xFF512DA8);
    } else if (cat.contains('fruit') ||
        cat.contains('vegetable') ||
        cat.contains('produce')) {
      icon = Icons.eco_rounded;
      bg = const Color(0xFFE8F5E9);
      fg = const Color(0xFF2E7D32);
    } else if (cat.contains('dairy') ||
        cat.contains('milk') ||
        cat.contains('bakery')) {
      icon = Icons.local_drink_rounded;
      bg = const Color(0xFFE3F2FD);
      fg = const Color(0xFF1565C0);
    } else if (cat.contains('atta') ||
        cat.contains('rice') ||
        cat.contains('dal') ||
        cat.contains('grain')) {
      icon = Icons.grain_rounded;
      bg = const Color(0xFFFFF3E0);
      fg = const Color(0xFFE65100);
    } else if (cat.contains('snack') ||
        cat.contains('biscuit') ||
        cat.contains('munch')) {
      icon = Icons.cookie_rounded;
      bg = const Color(0xFFFCE4EC);
      fg = const Color(0xFFC2185B);
    } else if (cat.contains('beverage') ||
        cat.contains('drink') ||
        cat.contains('juice')) {
      icon = Icons.local_cafe_rounded;
      bg = const Color(0xFFE0F7FA);
      fg = const Color(0xFF00838F);
    } else if (cat.contains('personal') ||
        cat.contains('care') ||
        cat.contains('soap')) {
      icon = Icons.face_rounded;
      bg = const Color(0xFFF3E5F5);
      fg = const Color(0xFF7B1FA2);
    } else if (cat.contains('household') || cat.contains('clean')) {
      icon = Icons.cleaning_services_rounded;
      bg = const Color(0xFFEFEBE9);
      fg = const Color(0xFF4E342E);
    } else if (cat.contains('spice') || cat.contains('masala')) {
      icon = Icons.flare_rounded;
      bg = const Color(0xFFFFFDE7);
      fg = const Color(0xFFF57F17);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: size * 0.55,
        color: fg,
      ),
    );
  }
}

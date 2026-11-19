import 'package:flutter/material.dart';
import 'package:tourism_mobile/core/design/app_radii.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';

class CatalogBadge extends StatelessWidget {
  const CatalogBadge({required this.label, super.key});

  const CatalogBadge.popular({super.key}) : label = 'Популярное';

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF2E4E66),
        borderRadius: BorderRadius.circular(AppRadii.capsule),
        border: Border.all(color: const Color(0x668BB7D5)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.routeMetadata.copyWith(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

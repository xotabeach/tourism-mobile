import 'package:flutter/material.dart';
import 'package:tourism_mobile/core/design/app_radii.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';

class CatalogBadge extends StatelessWidget {
  const CatalogBadge({required this.label, super.key}) : _onPhoto = false;

  const CatalogBadge.onPhoto({required this.label, super.key})
    : _onPhoto = true;

  const CatalogBadge.popular({super.key})
    : label = 'Популярное',
      _onPhoto = false;

  final String label;
  final bool _onPhoto;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF2E4E66),
        gradient: _onPhoto
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff365668), Color(0xff284c69)],
              )
            : null,
        borderRadius: BorderRadius.circular(AppRadii.capsule),
        border: Border.all(color: const Color(0x668BB7D5)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: _onPhoto ? 12 : 10,
          vertical: _onPhoto ? 6 : 5,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.routeMetadata.copyWith(
            color: Colors.white,
            fontSize: _onPhoto ? 12 : 13,
            letterSpacing: _onPhoto ? 0.4 : 0,
            fontWeight: _onPhoto ? FontWeight.w300 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

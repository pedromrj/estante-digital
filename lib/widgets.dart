import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'models.dart';

/// Capa "de cor" com o título, usada quando não há imagem.
class ColorCover extends StatelessWidget {
  const ColorCover({super.key, required this.item, this.small = false});
  final Item item;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Color(item.color),
        borderRadius: BorderRadius.circular(small ? 4 : 8),
      ),
      padding: EdgeInsets.all(small ? 0 : 10),
      alignment: Alignment.bottomLeft,
      child: small
          ? null
          : Text(
              item.title,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
    );
  }
}

/// Imagem da internet com cache em disco; mostra [fallback] enquanto
/// carrega ou se der erro.
class NetCover extends StatelessWidget {
  const NetCover({
    super.key,
    required this.url,
    required this.fallback,
    this.radius = 8,
  });
  final String? url;
  final Widget fallback;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CachedNetworkImage(
        imageUrl: u,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (_, __) => fallback,
        errorWidget: (_, __, ___) => fallback,
      ),
    );
  }
}

/// Capa da série/livro: imagem se houver, senão a capa de cor.
class ItemCover extends StatelessWidget {
  const ItemCover({super.key, required this.item, this.small = false});
  final Item item;
  final bool small;

  @override
  Widget build(BuildContext context) => NetCover(
        url: item.displayCover,
        radius: small ? 4 : 8,
        fallback: ColorCover(item: item, small: small),
      );
}

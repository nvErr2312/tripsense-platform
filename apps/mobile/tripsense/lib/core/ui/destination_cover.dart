import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';
import 'app_icons.dart';

/// Bundled photo for a destination the app has one for.
String? destinationAsset(String destination) {
  final name = destination.toLowerCase();
  bool has(List<String> keys) => keys.any(name.contains);
  if (has(['đà nẵng', 'da nang', 'danang'])) {
    return 'assets/images/auth-danang.jpg';
  }
  if (has(['hội an', 'hoi an', 'hoian'])) {
    return 'assets/images/auth-hoian.jpg';
  }
  if (has(['hà nội', 'ha noi', 'hanoi'])) {
    return 'assets/images/auth-hanoi.jpg';
  }
  return null;
}

/// Cover picture for a trip or plan: its own image, else a photo of the
/// destination, else the sunset gradient. A shade keeps white text readable.
class DestinationCover extends StatelessWidget {
  const DestinationCover({
    super.key,
    required this.destination,
    required this.height,
    required this.child,
    this.imageUrl,
  });

  final String destination;
  final String? imageUrl;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.hero),
      child: Align(
        alignment: Alignment(0.85, -0.2),
        child: Icon(AppIcons.mapTrifoldFill, size: 84, color: Colors.white24),
      ),
    );
    final asset = destinationAsset(destination);
    final Widget local = asset == null
        ? fallback
        : Image.asset(
            asset,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (imageUrl == null)
            local
          else
            Image.network(
              imageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => local,
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x14000000), Color(0xB3000000)],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Small translucent label that sits on a photo.
class GlassChip extends StatelessWidget {
  const GlassChip(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.38),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

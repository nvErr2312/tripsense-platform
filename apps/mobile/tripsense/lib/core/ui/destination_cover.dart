import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';
import 'scene_art.dart';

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
/// destination, else a dark neutral. A shade keeps white text readable.
class DestinationCover extends StatelessWidget {
  const DestinationCover({
    super.key,
    required this.destination,
    required this.height,
    required this.child,
    this.imageUrl,
    this.seed,
    this.photo = true,
  });

  final String destination;
  final String? imageUrl;
  final double height;
  final Widget child;

  /// Varies the drawn scene; the destination is used when not given.
  final String? seed;

  /// False draws the scene even when a destination photo exists, so a list of
  /// trips to one city does not repeat the same picture.
  final bool photo;

  @override
  Widget build(BuildContext context) {
    final fallback = SceneArt(seed: seed ?? destination);
    final asset = photo ? destinationAsset(destination) : null;
    final shaded = imageUrl != null || asset != null;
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
          // Shade photos for the text on them; drawings stay bright.
          if (shaded)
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

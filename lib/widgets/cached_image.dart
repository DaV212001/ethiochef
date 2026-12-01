import 'package:fast_cached_network_image/fast_cached_network_image.dart';
import 'package:flutter/material.dart';

import 'shimmer_box.dart';

class CachedImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;

  const CachedImage({
    super.key,
    required this.url,
    required this.fit,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    return FastCachedImage(
      //works with webp
      url: url,
      fit: fit,
      width: width,
      height: height,
      fadeInDuration: const Duration(milliseconds: 250),
      errorBuilder: (context, exception, stacktrace) {
        return Center(
          child: Image.asset(
            'assets/images/logo.png',
            cacheWidth: 200,
          ),
        );
      },
      loadingBuilder: (context, progress) {
        return const ShimmerBox(borderRadius: BorderRadius.zero);
      },
    );
  }
}

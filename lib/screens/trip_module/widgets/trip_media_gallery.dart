part of 'trip_components.dart';

class TripMediaGallery extends StatelessWidget {
  const TripMediaGallery({
    super.key,
    required this.urls,
    this.title = 'Uploaded Media of Shipment',
  });

  final List<String> urls;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppLocalizedText(
          title,
          style: TextStyle(
            fontFamily: Fonts.satoshiBold,
            color: colorregulartext,
            fontSize: Fonts.sizeBold,
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 12),

        Container(
          key: const ValueKey('trip-media-gallery'),
          height: 102,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = ((constraints.maxWidth - 36) / 4).clamp(
                40.0,
                double.infinity,
              );
              return ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                physics: const BouncingScrollPhysics(),
                itemCount: urls.length,
                separatorBuilder: (_, _) {
                  return const SizedBox(width: 12);
                },
                itemBuilder: (context, index) {
                  final imageUrl = ImageUrlUtils.resolve(urls[index]);

                  return GestureDetector(
                    onTap: () {
                      _showImagePreview(context, imageUrl);
                    },
                    child: Container(
                      width: tileWidth,
                      height: 82,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colorSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: ClipRRect(
                        key: ValueKey('shipment-thumbnail-$index'),
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox.expand(
                          child: Image.network(
                            imageUrl,
                            width: tileWidth,
                            height: 82,

                            // Fill the rounded thumbnail; the preview shows the full image.
                            fit: BoxFit.cover,

                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) {
                                return child;
                              }

                              return Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    value:
                                        loadingProgress.expectedTotalBytes !=
                                            null
                                        ? loadingProgress
                                                  .cumulativeBytesLoaded /
                                              loadingProgress
                                                  .expectedTotalBytes!
                                        : null,
                                  ),
                                ),
                              );
                            },

                            errorBuilder: (context, error, stackTrace) {
                              return Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 24,
                                  color: colorRegularSubText,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _showImagePreview(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 40,
          ),
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white,
                        size: 50,
                      );
                    },
                  ),
                ),
              ),

              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

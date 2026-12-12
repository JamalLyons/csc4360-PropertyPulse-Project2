import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/user_profile.dart';
import '../services/listing_service.dart';
import 'listing_form_screen.dart';

/// Read-only listing. Owners can edit, publish, and archive.
class ListingDetailScreen extends StatelessWidget {
  const ListingDetailScreen({
    super.key,
    required this.listingId,
    required this.currentUserUid,
    required this.role,
    required this.listingService,
    this.pickImage,
  });

  final String listingId;
  final String currentUserUid;
  final UserRole role;
  final ListingService listingService;
  final PickListingImage? pickImage;

  bool _owns(Listing listing) =>
      role == UserRole.seller && listing.sellerId == currentUserUid;

  Future<void> _setStatus(
    BuildContext context,
    ListingStatus status,
  ) async {
    try {
      await listingService.setStatus(
        currentUserUid: currentUserUid,
        role: role,
        listingId: listingId,
        status: status,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Listing marked ${status.label.toLowerCase()}.')),
      );
    } on ListingPermissionException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } on ListingValidationException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<Listing?>(
      stream: listingService.watchListing(listingId),
      builder: (context, snapshot) {
        final listing = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(listing?.title ?? 'Listing'),
            actions: [
              if (listing != null && _owns(listing))
                IconButton(
                  key: const Key('edit-listing'),
                  tooltip: 'Edit listing',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => ListingFormScreen(
                          currentUserUid: currentUserUid,
                          role: role,
                          listingService: listingService,
                          existing: listing,
                          pickImage: pickImage,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          body: snapshot.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : listing == null
              ? const Center(child: Text('This listing is unavailable.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    SizedBox(
                      height: 240,
                      child: listing.imageUrls.isEmpty
                          ? const ColoredBox(
                              color: Color(0xFFE8EEF4),
                              child: Icon(Icons.photo_outlined, size: 48),
                            )
                          : PageView(
                              children: [
                                for (final url in listing.imageUrls)
                                  Image.network(
                                    url,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stack) =>
                                        const Icon(Icons.broken_image_outlined),
                                  ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      formatListingPrice(listing.price),
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${listing.city} · ${listing.propertyType.label} · ${listing.status.label}',
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (listing.amenities.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final amenity in listing.amenities)
                            Chip(
                              label: Text(kListingAmenities[amenity] ?? amenity),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(listing.description, style: theme.textTheme.bodyMedium),
                    if (_owns(listing)) ...[
                      const SizedBox(height: 24),
                      if (listing.status != ListingStatus.published)
                        FilledButton(
                          key: const Key('publish-from-detail'),
                          onPressed: () =>
                              _setStatus(context, ListingStatus.published),
                          child: const Text('Publish'),
                        ),
                      if (listing.status != ListingStatus.archived) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('archive-listing'),
                          onPressed: () =>
                              _setStatus(context, ListingStatus.archived),
                          child: const Text('Archive'),
                        ),
                      ],
                    ],
                  ],
                ),
        );
      },
    );
  }

}

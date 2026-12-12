import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/saved_listing.dart';
import '../models/user_profile.dart';
import '../services/listing_service.dart';
import '../services/saved_service.dart';
import '../services/viewing_service.dart';
import 'listing_detail_screen.dart';

/// Live shortlist from `users/{uid}/saved`.
class SavedScreen extends StatefulWidget {
  const SavedScreen({
    super.key,
    required this.currentUserUid,
    required this.role,
    required this.savedService,
    required this.listingService,
    this.viewingService,
  });

  final String currentUserUid;
  final UserRole? role;
  final SavedService savedService;
  final ListingService listingService;
  final ViewingService? viewingService;

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  late final Stream<List<SavedListing>> _saved = widget.savedService.watchSaved(
    widget.currentUserUid,
  );

  Future<void> _remove(String listingId) async {
    try {
      await widget.savedService.unsave(widget.currentUserUid, listingId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not remove it. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved & Compare')),
      body: StreamBuilder<List<SavedListing>>(
        stream: _saved,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load saved listings.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final saved = snapshot.data!;
          if (saved.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No saved listings yet. Tap the bookmark on a listing to save it.',
                  key: Key('saved-empty'),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            children: [
              for (final item in saved)
                _SavedRow(
                  key: ValueKey(item.listingId),
                  listingId: item.listingId,
                  listingService: widget.listingService,
                  onOpen: () => _open(item.listingId),
                  onRemove: () => _remove(item.listingId),
                ),
            ],
          );
        },
      ),
    );
  }

  void _open(String listingId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ListingDetailScreen(
          listingId: listingId,
          currentUserUid: widget.currentUserUid,
          role: widget.role ?? UserRole.buyer,
          listingService: widget.listingService,
          viewingService: widget.viewingService,
          savedService: widget.savedService,
        ),
      ),
    );
  }
}

/// A listing counts as available only while it is published.
bool isListingAvailable(Listing? listing) =>
    listing != null && listing.status == ListingStatus.published;

class _SavedRow extends StatefulWidget {
  const _SavedRow({
    super.key,
    required this.listingId,
    required this.listingService,
    required this.onOpen,
    required this.onRemove,
  });

  final String listingId;
  final ListingService listingService;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  State<_SavedRow> createState() => _SavedRowState();
}

class _SavedRowState extends State<_SavedRow> {
  late final Stream<Listing?> _listing = widget.listingService.watchListing(
    widget.listingId,
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Listing?>(
      stream: _listing,
      builder: (context, snapshot) {
        if (!snapshot.hasData &&
            !snapshot.hasError &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const ListTile(title: Text('Loading…'));
        }
        // Rules hide archived listings from non-owners, so a read error
        // means the same thing as a deleted or archived listing.
        final listing = snapshot.hasError ? null : snapshot.data;
        if (!isListingAvailable(listing)) {
          return ListTile(
            key: Key('saved-unavailable-${widget.listingId}'),
            leading: const Icon(Icons.block),
            title: Text(listing?.title ?? 'Saved listing'),
            subtitle: const Text('No longer available'),
            trailing: IconButton(
              key: Key('remove-saved-${widget.listingId}'),
              tooltip: 'Remove',
              onPressed: widget.onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          );
        }
        return ListTile(
          key: Key('saved-${widget.listingId}'),
          title: Text(listing!.title),
          subtitle: Text(
            '${formatListingPrice(listing.price)} · ${listing.city} · ${listing.propertyType.label}',
          ),
          onTap: widget.onOpen,
          trailing: IconButton(
            key: Key('remove-saved-${widget.listingId}'),
            tooltip: 'Remove',
            onPressed: widget.onRemove,
            icon: const Icon(Icons.bookmark_remove_outlined),
          ),
        );
      },
    );
  }
}

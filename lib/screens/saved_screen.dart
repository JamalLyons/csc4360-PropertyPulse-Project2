import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/saved_listing.dart';
import '../models/user_profile.dart';
import '../services/analytics_service.dart';
import '../services/listing_service.dart';
import '../services/messaging_service.dart';
import '../services/saved_service.dart';
import '../services/viewing_service.dart';
import 'compare_screen.dart';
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
    this.messagingService,
  });

  final String currentUserUid;
  final UserRole? role;
  final SavedService savedService;
  final ListingService listingService;
  final ViewingService? viewingService;
  final MessagingService? messagingService;

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  late final Stream<List<SavedListing>> _saved = widget.savedService.watchSaved(
    widget.currentUserUid,
  );
  final Set<String> _selected = {};
  bool _loadingCompare = false;

  void _setSelected(String listingId, bool selected) {
    if (selected && _selected.length >= kMaxCompareListings) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You can compare up to $kMaxCompareListings listings at a time.',
          ),
        ),
      );
      return;
    }
    setState(() {
      selected ? _selected.add(listingId) : _selected.remove(listingId);
    });
  }

  Future<void> _compare() async {
    setState(() => _loadingCompare = true);
    final listings = <Listing>[];
    for (final id in _selected.toList()) {
      try {
        final listing = await widget.listingService.getListing(id);
        if (isListingAvailable(listing)) listings.add(listing!);
      } catch (_) {
        // Hidden by rules: treat as unavailable.
      }
    }
    if (!mounted) return;
    setState(() => _loadingCompare = false);
    if (listings.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pick at least 2 available listings to compare.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => CompareScreen(listings: listings),
      ),
    );
  }

  Future<void> _remove(String listingId) async {
    setState(() => _selected.remove(listingId));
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
          final ids = {for (final item in saved) item.listingId};
          _selected.removeWhere((id) => !ids.contains(id));
          final count = _selected.length;
          return Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    for (final item in saved)
                      _SavedRow(
                        key: ValueKey(item.listingId),
                        listingId: item.listingId,
                        listingService: widget.listingService,
                        selected: _selected.contains(item.listingId),
                        onSelected: (value) =>
                            _setSelected(item.listingId, value),
                        onOpen: () => _open(item.listingId),
                        onRemove: () => _remove(item.listingId),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('compare-saved'),
                      onPressed: count >= 2 && !_loadingCompare
                          ? _compare
                          : null,
                      icon: const Icon(Icons.compare_arrows),
                      label: Text(
                        count < 2
                            ? 'Tick 2 to $kMaxCompareListings to compare'
                            : 'Compare ($count)',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _open(String listingId) {
    AnalyticsService.instance.listingViewed(listingId, source: 'saved');
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ListingDetailScreen(
          listingId: listingId,
          currentUserUid: widget.currentUserUid,
          role: widget.role ?? UserRole.buyer,
          listingService: widget.listingService,
          viewingService: widget.viewingService,
          messagingService: widget.messagingService,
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
    required this.selected,
    required this.onSelected,
    required this.onOpen,
    required this.onRemove,
  });

  final String listingId;
  final ListingService listingService;
  final bool selected;
  final ValueChanged<bool> onSelected;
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
          leading: Checkbox(
            key: Key('select-saved-${widget.listingId}'),
            value: widget.selected,
            onChanged: (value) => widget.onSelected(value ?? false),
          ),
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

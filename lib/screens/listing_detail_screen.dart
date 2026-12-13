import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/listing_search.dart';
import '../models/user_profile.dart';
import '../models/viewing.dart';
import '../models/conversation.dart';
import '../services/listing_service.dart';
import '../services/messaging_service.dart';
import '../services/remote_config_service.dart';
import '../services/saved_service.dart';
import '../services/viewing_service.dart';
import 'comparable_properties_screen.dart';
import 'conversation_screen.dart';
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
    this.viewingService,
    this.savedService,
    this.messagingService,
    this.now,
  });

  final String listingId;
  final String currentUserUid;
  final UserRole role;
  final ListingService listingService;
  final PickListingImage? pickImage;
  final ViewingService? viewingService;
  final SavedService? savedService;
  final MessagingService? messagingService;
  final DateTime Function()? now;

  bool _owns(Listing listing) =>
      role == UserRole.seller && listing.sellerId == currentUserUid;

  String? _attributeLine(Listing listing) {
    final parts = <String>[
      if (listing.bedrooms != null) '${listing.bedrooms} bd',
      if (listing.bathrooms != null) '${listing.bathrooms} ba',
      if (listing.livingAreaSqft != null) '${listing.livingAreaSqft} sqft',
    ];
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  Future<void> _setStatus(BuildContext context, ListingStatus status) async {
    try {
      await listingService.setStatus(
        currentUserUid: currentUserUid,
        role: role,
        listingId: listingId,
        status: status,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Listing marked ${status.label.toLowerCase()}.'),
        ),
      );
    } on ListingPermissionException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } on ListingValidationException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _messageSeller(BuildContext context, Listing listing) async {
    final service = messagingService!;
    try {
      final conversationId = await service.openForListing(
        currentUserUid: currentUserUid,
        listing: listing,
      );
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => ConversationScreen(
            conversationId: conversationId,
            currentUserUid: currentUserUid,
            messagingService: service,
          ),
        ),
      );
    } on MessagingPermissionException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the conversation.')),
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
              if (savedService != null &&
                  listing != null &&
                  listing.status == ListingStatus.published &&
                  listing.sellerId != currentUserUid)
                _SaveButton(
                  currentUserUid: currentUserUid,
                  listingId: listing.id,
                  savedService: savedService!,
                ),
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
                    if (_attributeLine(listing) != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _attributeLine(listing)!,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ],
                    if (listing.amenities.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final amenity in listing.amenities)
                            Chip(
                              label: Text(
                                kListingAmenities[amenity] ?? amenity,
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      listing.description,
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (listing.status == ListingStatus.published)
                      // Remote Config `show_comparable_ranking`, applied live.
                      ValueListenableBuilder<AppFlags>(
                        valueListenable: RemoteConfigService.instance.flags,
                        builder: (context, flags, _) {
                          if (!flags.showComparableRanking) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: OutlinedButton.icon(
                              key: const Key('rank-comparables'),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (context) =>
                                        ComparablePropertiesScreen(
                                      subject: listing,
                                      candidateStream:
                                          listingService.watchPublished(
                                        const ListingSearchFilters(),
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.leaderboard_outlined),
                              label: const Text('Rank comparable properties'),
                            ),
                          );
                        },
                      ),
                    if (messagingService != null &&
                        listing.status == ListingStatus.published &&
                        listing.sellerId != currentUserUid) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        key: const Key('message-seller'),
                        onPressed: () => _messageSeller(context, listing),
                        icon: const Icon(Icons.forum_outlined),
                        label: const Text('Message seller'),
                      ),
                    ],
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
                    if (viewingService != null &&
                        listing.status == ListingStatus.published &&
                        listing.sellerId != currentUserUid) ...[
                      const SizedBox(height: 24),
                      _RequestViewingSection(
                        listing: listing,
                        currentUserUid: currentUserUid,
                        viewingService: viewingService!,
                        now: now ?? DateTime.now,
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

/// Bookmark toggle backed by `users/{uid}/saved/{listingId}`.
class _SaveButton extends StatefulWidget {
  const _SaveButton({
    required this.currentUserUid,
    required this.listingId,
    required this.savedService,
  });

  final String currentUserUid;
  final String listingId;
  final SavedService savedService;

  @override
  State<_SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<_SaveButton> {
  late final Stream<bool> _isSaved = widget.savedService.watchIsSaved(
    widget.currentUserUid,
    widget.listingId,
  );
  bool _busy = false;

  Future<void> _toggle(bool saved) async {
    setState(() => _busy = true);
    try {
      final nowSaved = await widget.savedService.toggle(
        widget.currentUserUid,
        widget.listingId,
        currentlySaved: saved,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(nowSaved ? 'Saved.' : 'Removed from saved.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update saved. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: _isSaved,
      builder: (context, snapshot) {
        final saved = snapshot.data ?? false;
        return IconButton(
          key: const Key('save-listing'),
          tooltip: saved ? 'Remove from saved' : 'Save listing',
          onPressed: _busy || !snapshot.hasData ? null : () => _toggle(saved),
          icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
        );
      },
    );
  }
}

class _RequestViewingSection extends StatefulWidget {
  const _RequestViewingSection({
    required this.listing,
    required this.currentUserUid,
    required this.viewingService,
    required this.now,
  });

  final Listing listing;
  final String currentUserUid;
  final ViewingService viewingService;
  final DateTime Function() now;

  @override
  State<_RequestViewingSection> createState() => _RequestViewingSectionState();
}

class _RequestViewingSectionState extends State<_RequestViewingSection> {
  late final List<DateTime> _starts;
  DateTime? _start;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _starts = upcomingViewingStarts(widget.now());
    _start = _starts.isEmpty ? null : _starts.first;
  }

  Future<void> _request() async {
    final start = _start;
    if (start == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.viewingService.request(
        currentUserUid: widget.currentUserUid,
        listing: widget.listing,
        start: start,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Viewing requested.')));
    } on ViewingConflictException catch (error) {
      _showError(error.message);
    } on ViewingValidationException catch (error) {
      _showError(error.message);
    } on ViewingPermissionException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Could not book that viewing. Try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Request a viewing', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Pick a future 30-minute start. Each time can only be booked once.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (_starts.isEmpty)
          const Text('No upcoming times in the next few days.')
        else ...[
          DropdownButtonFormField<DateTime>(
            key: const Key('viewing-time'),
            initialValue: _start,
            decoration: const InputDecoration(labelText: 'Start time'),
            items: [
              for (final start in _starts)
                DropdownMenuItem(
                  value: start,
                  child: Text(formatViewingStart(start)),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _start = value;
                    _error = null;
                  }),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('request-viewing'),
            onPressed: _busy ? null : _request,
            child: Text(_busy ? 'Requesting…' : 'Request viewing'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            key: const Key('viewing-error'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

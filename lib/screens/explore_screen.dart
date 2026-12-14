import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/listing_search.dart';
import '../models/user_profile.dart';
import '../services/analytics_service.dart';
import '../services/listing_service.dart';
import '../services/messaging_service.dart';
import '../services/remote_config_service.dart';
import '../services/saved_service.dart';
import '../services/viewing_service.dart';
import 'listing_detail_screen.dart';
import 'listing_form_screen.dart';

/// Published-listing search, plus a seller's own drafts and archives.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.currentUserUid,
    required this.role,
    required this.listingService,
    this.viewingService,
    this.messagingService,
    this.savedService,
    this.pickImage,
  });

  final String currentUserUid;
  final UserRole? role;
  final ListingService listingService;
  final ViewingService? viewingService;
  final MessagingService? messagingService;
  final SavedService? savedService;
  final PickListingImage? pickImage;

  bool get isSeller => role == UserRole.seller;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _cityController = TextEditingController();
  final _minPriceController = TextEditingController();
  final _maxPriceController = TextEditingController();

  ListingSearchFilters _filters = const ListingSearchFilters();
  PropertyType? _draftType;
  final List<String> _draftAmenities = [];
  String? _filterError;
  bool _showMine = false;
  Stream<List<Listing>>? _results;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserUid != widget.currentUserUid) _subscribe();
  }

  @override
  void dispose() {
    _cityController.dispose();
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  void _subscribe() {
    _results = _showMine
        ? widget.listingService.watchOwned(widget.currentUserUid)
        : widget.listingService.watchPublished(_filters);
  }

  void _applyFilters() {
    final minPrice = parseDollarField(_minPriceController.text);
    final maxPrice = parseDollarField(_maxPriceController.text);
    if (_minPriceController.text.trim().isNotEmpty && minPrice == null) {
      setState(() => _filterError = 'Enter the minimum as a whole dollar amount.');
      return;
    }
    if (_maxPriceController.text.trim().isNotEmpty && maxPrice == null) {
      setState(() => _filterError = 'Enter the maximum as a whole dollar amount.');
      return;
    }
    final filters = ListingSearchFilters(
      city: _cityController.text,
      minPrice: minPrice,
      maxPrice: maxPrice,
      propertyType: _draftType,
      amenities: List<String>.from(_draftAmenities),
    );
    final plan = ListingQueryPlan.from(filters);
    setState(() {
      _filterError = plan.validationError;
      if (plan.validationError == null) {
        AnalyticsService.instance.searchPerformed(
          city: filters.city.trim(),
          propertyType: filters.propertyType?.name ?? 'any',
          amenityCount: filters.amenities.length,
          hasPriceFilter: minPrice != null || maxPrice != null,
        );
        _filters = filters;
        _showMine = false;
        _subscribe();
      }
    });
  }

  void _clearFilters() {
    _cityController.clear();
    _minPriceController.clear();
    _maxPriceController.clear();
    setState(() {
      _draftType = null;
      _draftAmenities.clear();
      _filters = const ListingSearchFilters();
      _filterError = null;
      _showMine = false;
      _subscribe();
    });
  }

  Future<void> _openForm({Listing? existing}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ListingFormScreen(
          currentUserUid: widget.currentUserUid,
          role: widget.role ?? UserRole.buyer,
          listingService: widget.listingService,
          existing: existing,
          pickImage: widget.pickImage,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = ListingQueryPlan.from(_filters);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore listings'),
      ),
      floatingActionButton: widget.isSeller
          ? FloatingActionButton.extended(
              key: const Key('new-listing'),
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('New listing'),
            )
          : null,
      body: Column(
        children: [
          const _SeasonalBanner(),
          if (widget.isSeller)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Browse')),
                  ButtonSegment(value: true, label: Text('My listings')),
                ],
                selected: {_showMine},
                onSelectionChanged: (selection) {
                  setState(() {
                    _showMine = selection.first;
                    _subscribe();
                  });
                },
              ),
            ),
          Expanded(
            child: StreamBuilder<List<Listing>>(
              stream: _results,
              builder: (context, snapshot) {
                final error = snapshot.hasError ? snapshot.error : null;
                if (error == null && !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final listings =
                    error == null ? snapshot.data! : const <Listing>[];
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    if (!_showMine) ...[
                      _FilterCard(
                        cityController: _cityController,
                        minPriceController: _minPriceController,
                        maxPriceController: _maxPriceController,
                        propertyType: _draftType,
                        amenities: _draftAmenities,
                        filterError: _filterError,
                        onTypeChanged: (type) => setState(() => _draftType = type),
                        onAmenityToggled: (amenity) {
                          setState(() {
                            if (_draftAmenities.contains(amenity)) {
                              _draftAmenities.remove(amenity);
                            } else {
                              _draftAmenities.add(amenity);
                            }
                          });
                        },
                        onApply: _applyFilters,
                        onClear: _clearFilters,
                      ),
                      if (plan.usesLocalAmenityCheck)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            ListingQueryPlan.extraAmenityNote,
                            key: const Key('extra-amenity-note'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    if (error != null)
                      _SearchErrorPane(
                        message: _searchErrorMessage(error),
                        onRetry: () => setState(_subscribe),
                      )
                    else if (listings.isEmpty)
                      _MessagePane(
                        message: _showMine
                            ? 'You have no listings yet. Create one to publish it to search.'
                            : _filters.isActive
                                ? 'No listings match these filters. Widen the price range, try another city, or remove an amenity. Prices at the minimum and maximum are included.'
                                : 'No published listings yet.',
                      )
                    else
                      for (final listing in listings)
                        _ListingCard(
                          listing: listing,
                          onTap: () {
                            AnalyticsService.instance.listingViewed(
                              listing.id,
                              source: _showMine ? 'my_listings' : 'explore',
                            );
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (context) => ListingDetailScreen(
                                  listingId: listing.id,
                                  currentUserUid: widget.currentUserUid,
                                  role: widget.role ?? UserRole.buyer,
                                  listingService: widget.listingService,
                                  viewingService: widget.viewingService,
                                  messagingService: widget.messagingService,
                                  savedService: widget.savedService,
                                  pickImage: widget.pickImage,
                                ),
                              ),
                            );
                          },
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Remote Config `seasonal_banner_text`; hidden while empty.
class _SeasonalBanner extends StatelessWidget {
  const _SeasonalBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<AppFlags>(
      valueListenable: RemoteConfigService.instance.flags,
      builder: (context, flags, _) {
        if (flags.seasonalBannerText.isEmpty) return const SizedBox.shrink();
        return Container(
          key: const Key('seasonal-banner'),
          width: double.infinity,
          color: theme.colorScheme.tertiaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            flags.seasonalBannerText,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onTertiaryContainer,
            ),
          ),
        );
      },
    );
  }
}

class _FilterCard extends StatelessWidget {
  const _FilterCard({
    required this.cityController,
    required this.minPriceController,
    required this.maxPriceController,
    required this.propertyType,
    required this.amenities,
    required this.filterError,
    required this.onTypeChanged,
    required this.onAmenityToggled,
    required this.onApply,
    required this.onClear,
  });

  final TextEditingController cityController;
  final TextEditingController minPriceController;
  final TextEditingController maxPriceController;
  final PropertyType? propertyType;
  final List<String> amenities;
  final String? filterError;
  final ValueChanged<PropertyType?> onTypeChanged;
  final ValueChanged<String> onAmenityToggled;
  final VoidCallback onApply;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Search', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              ListingQueryPlan.inclusivePriceNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('filter-city'),
              controller: cityController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'City',
                hintText: 'Atlanta',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('filter-min-price'),
                    controller: minPriceController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Min price'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('filter-max-price'),
                    controller: maxPriceController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Max price'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Property type', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('Any type'),
                  selected: propertyType == null,
                  onSelected: (_) => onTypeChanged(null),
                ),
                for (final type in PropertyType.values)
                  FilterChip(
                    label: Text(type.label),
                    selected: propertyType == type,
                    onSelected: (_) => onTypeChanged(type),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Amenities', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in kListingAmenities.entries)
                  FilterChip(
                    label: Text(entry.value),
                    selected: amenities.contains(entry.key),
                    onSelected: (_) => onAmenityToggled(entry.key),
                  ),
              ],
            ),
            if (filterError != null) ...[
              const SizedBox(height: 12),
              Text(
                filterError!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('apply-filters'),
              onPressed: onApply,
              child: const Text('Apply filters'),
            ),
            TextButton(
              onPressed: onClear,
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.listing, required this.onTap});

  final Listing listing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imageUrl = listing.imageUrls.isEmpty ? null : listing.imageUrls.first;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (imageUrl != null)
              Image.network(
                imageUrl,
                height: 160,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const _ImageFallback(height: 160),
              )
            else
              const _ImageFallback(height: 120),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(listing.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '${formatListingPrice(listing.price)} · ${listing.city} · ${listing.propertyType.label}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (listing.status != ListingStatus.published) ...[
                    const SizedBox(height: 8),
                    Text(listing.status.label, style: theme.textTheme.labelLarge),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Icon(Icons.home_outlined),
    );
  }
}

/// User-facing text for a failed listings stream. Logs the raw error so the
/// Firestore status code shows up in `flutter run` and logcat output.
String _searchErrorMessage(Object error) {
  if (error is ListingValidationException) return error.message;
  debugPrint('Listing search failed: $error');
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
      case 'unauthenticated':
        return 'Listings are unavailable for this account right now. '
            'Sign out and back in, then try again. (${error.code})';
      case 'unavailable':
      case 'deadline-exceeded':
        return "Can't reach the server. Check your connection and try again. "
            '(${error.code})';
      default:
        return 'Search failed. Clear the filters or try again. (${error.code})';
    }
  }
  return 'Search failed. Clear the filters or try again.';
}

class _SearchErrorPane extends StatelessWidget {
  const _SearchErrorPane({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Text(
            message,
            key: const Key('listing-error-message'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('retry-search'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

class _MessagePane extends StatelessWidget {
  const _MessagePane({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        message,
        key: const Key('listing-empty-message'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    );
  }
}

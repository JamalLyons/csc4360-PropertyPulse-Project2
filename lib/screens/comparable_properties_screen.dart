import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../ranking/comparable_ranking.dart';
import '../ranking/ranking_quality.dart';

/// Attribute ranking for one published listing, next to the price/distance filter.
class ComparablePropertiesScreen extends StatefulWidget {
  const ComparablePropertiesScreen({
    super.key,
    required this.subject,
    this.candidates = const [],
    this.candidateStream,
  });

  final Listing subject;
  final List<Listing> candidates;
  final Stream<List<Listing>>? candidateStream;

  @override
  State<ComparablePropertiesScreen> createState() =>
      _ComparablePropertiesScreenState();
}

class _ComparablePropertiesScreenState
    extends State<ComparablePropertiesScreen> {
  RankingSettings _settings = const RankingSettings();

  @override
  Widget build(BuildContext context) {
    final stream = widget.candidateStream;
    if (stream == null) {
      return _page(context, widget.candidates, loadFailed: false);
    }
    return StreamBuilder<List<Listing>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _page(context, const [], loadFailed: true);
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            appBar: _ComparableAppBar(),
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return _page(context, snapshot.data ?? const [], loadFailed: false);
      },
    );
  }

  Widget _page(
    BuildContext context,
    List<Listing> candidates, {
    required bool loadFailed,
  }) {
    final theme = Theme.of(context);
    final ranking = rankComparables(widget.subject, candidates, _settings);
    final quality = rankQualityReport(_settings);
    return Scaffold(
      appBar: const _ComparableAppBar(),
      body: loadFailed
          ? const Center(
              child: Text(
                'Could not load listings.',
                key: Key('comparable-load-error'),
              ),
            )
          : ListView(
              key: const Key('comparable-scroll'),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Text(widget.subject.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '${formatListingPrice(widget.subject.price)} · ${widget.subject.city} · ${widget.subject.propertyType.label}',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  'Attribute ranking scores other published listings. The baseline only checks price and distance.',
                  style: theme.textTheme.bodyMedium,
                ),
                if (ranking.usedFallback) ...[
                  const SizedBox(height: 12),
                  _Note(
                    key: const Key('comparable-fallback'),
                    color: theme.colorScheme.errorContainer,
                    textColor: theme.colorScheme.onErrorContainer,
                    text: ranking.fallbackReason!,
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Confidence ${(ranking.confidence * 100).round()}%. That is the share of attribute weight the top results actually had.',
                  key: const Key('comparable-confidence'),
                ),
                const SizedBox(height: 8),
                Text(compareRankingToBaseline(ranking)),
                const SizedBox(height: 20),
                Text('Attribute weights', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Move a weight to change the ranking. Zero leaves that attribute out.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                _weightSlider('price', 'Price', _settings.weights.price),
                _weightSlider(
                  'distance',
                  'Distance',
                  _settings.weights.distance,
                ),
                _weightSlider(
                  'type',
                  'Property type',
                  _settings.weights.propertyType,
                ),
                _weightSlider(
                  'amenities',
                  'Amenities',
                  _settings.weights.amenities,
                ),
                _weightSlider(
                  'bedrooms',
                  'Bedrooms',
                  _settings.weights.bedrooms,
                ),
                _weightSlider(
                  'bathrooms',
                  'Bathrooms',
                  _settings.weights.bathrooms,
                ),
                _weightSlider(
                  'living-area',
                  'Living area',
                  _settings.weights.livingArea,
                ),
                const SizedBox(height: 12),
                Text('Cutoffs', style: theme.textTheme.titleMedium),
                _cutoffSlider(
                  sliderKey: 'outlier-ratio',
                  label:
                      'Price outlier cutoff: ${_settings.outlierPriceRatio.toStringAsFixed(1)}×',
                  value: _settings.outlierPriceRatio,
                  min: 1.5,
                  max: 4,
                  divisions: 25,
                  onChanged: (value) => setState(() {
                    _settings = _settings.copyWith(outlierPriceRatio: value);
                  }),
                ),
                _cutoffSlider(
                  sliderKey: 'max-distance',
                  label:
                      'Ranking distance window: ${_settings.maxDistanceKm.toStringAsFixed(0)} km',
                  value: _settings.maxDistanceKm,
                  min: 5,
                  max: 80,
                  divisions: 15,
                  onChanged: (value) => setState(() {
                    _settings = _settings.copyWith(maxDistanceKm: value);
                  }),
                ),
                _cutoffSlider(
                  sliderKey: 'baseline-price-band',
                  label:
                      'Baseline price band: ${(_settings.baselinePriceBand * 100).round()}%',
                  value: _settings.baselinePriceBand,
                  min: 0.05,
                  max: 0.50,
                  divisions: 9,
                  onChanged: (value) => setState(() {
                    _settings = _settings.copyWith(baselinePriceBand: value);
                  }),
                ),
                _cutoffSlider(
                  sliderKey: 'baseline-distance',
                  label:
                      'Baseline distance: ${_settings.baselineMaxDistanceKm.toStringAsFixed(0)} km',
                  value: _settings.baselineMaxDistanceKm,
                  min: 1,
                  max: 40,
                  divisions: 39,
                  onChanged: (value) => setState(() {
                    _settings = _settings.copyWith(
                      baselineMaxDistanceKm: value,
                    );
                  }),
                ),
                const SizedBox(height: 20),
                Text('Attribute ranking', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (ranking.ranked.isEmpty)
                  const Text(
                    'No listing scored. Outliers and unpublished listings are not ranked.',
                    key: Key('comparable-ranked'),
                  )
                else
                  Column(
                    key: const Key('comparable-ranked'),
                    children: [
                      for (var i = 0; i < ranking.ranked.length; i++)
                        _ResultTile(
                          tileKey: Key(
                            'ranked-${ranking.ranked[i].listing.id}',
                          ),
                          place: i + 1,
                          title: ranking.ranked[i].listing.title,
                          trailing:
                              '${(ranking.ranked[i].score * 100).round()}% match',
                          detail: _rankedDetail(ranking.ranked[i]),
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                Text(
                  'Price and distance filter',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(baselineExplanation(ranking)),
                const SizedBox(height: 8),
                if (ranking.baseline.isEmpty)
                  const Text(
                    'No listing is inside the price band and distance cutoff.',
                    key: Key('comparable-baseline'),
                  )
                else
                  Column(
                    key: const Key('comparable-baseline'),
                    children: [
                      for (var i = 0; i < ranking.baseline.length; i++)
                        _ResultTile(
                          tileKey: Key('baseline-${ranking.baseline[i].id}'),
                          place: i + 1,
                          title: ranking.baseline[i].title,
                          trailing: formatListingPrice(
                            ranking.baseline[i].price,
                          ),
                          detail: _baselineDetail(
                            widget.subject,
                            ranking.baseline[i],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                Text('Outliers', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (ranking.outliers.isEmpty)
                  const Text(
                    'None of the other published listings were price or distance outliers.',
                    key: Key('comparable-outliers'),
                  )
                else
                  Column(
                    key: const Key('comparable-outliers'),
                    children: [
                      for (final item in ranking.outliers)
                        _ResultTile(
                          tileKey: Key('outlier-${item.listing.id}'),
                          place: null,
                          title: item.listing.title,
                          trailing: 'Excluded',
                          detail: item.outlierReasons.join(' '),
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                Text('Rank quality', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'The number below uses a fixed synthetic set, not buyer accounts or private contact details.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                _Note(
                  key: const Key('comparable-quality'),
                  color: theme.colorScheme.surfaceContainerHighest,
                  textColor: theme.colorScheme.onSurface,
                  text:
                      '${quality.metricName} ${quality.ndcgAt5.toStringAsFixed(2)}. ${quality.missNote}',
                ),
                const SizedBox(height: 8),
                Text(
                  quality.failureRanking.usedFallback
                      ? 'Failure case: when every other listing is a price outlier, the ranking is not trusted and the price and distance filter is the fallback.'
                      : 'Failure case did not fall back with these inputs. The price cutoff is wide enough that those listings are scored.',
                  key: const Key('comparable-failure-case'),
                ),
              ],
            ),
    );
  }

  Widget _weightSlider(String keyName, String label, int value) {
    return _cutoffSlider(
      sliderKey: 'weight-$keyName',
      label: '$label: $value',
      value: value.toDouble(),
      min: 0,
      max: 100,
      divisions: 100,
      onChanged: (next) => _setWeight(keyName, next.round()),
    );
  }

  void _setWeight(String keyName, int value) {
    final weights = _settings.weights;
    final next = switch (keyName) {
      'price' => weights.copyWith(price: value),
      'distance' => weights.copyWith(distance: value),
      'type' => weights.copyWith(propertyType: value),
      'amenities' => weights.copyWith(amenities: value),
      'bedrooms' => weights.copyWith(bedrooms: value),
      'bathrooms' => weights.copyWith(bathrooms: value),
      'living-area' => weights.copyWith(livingArea: value),
      _ => weights,
    };
    setState(() => _settings = _settings.copyWith(weights: next));
  }

  Widget _cutoffSlider({
    required String sliderKey,
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(label),
        Slider(
          key: Key(sliderKey),
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _ComparableAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _ComparableAppBar();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(title: const Text('Comparable properties'));
  }
}

class _Note extends StatelessWidget {
  const _Note({
    super.key,
    required this.color,
    required this.textColor,
    required this.text,
  });

  final Color color;
  final Color textColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(text, style: TextStyle(color: textColor)),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.tileKey,
    required this.place,
    required this.title,
    required this.trailing,
    required this.detail,
  });

  final Key tileKey;
  final int? place;
  final String title;
  final String trailing;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      key: tileKey,
      contentPadding: EdgeInsets.zero,
      leading: place == null
          ? const Icon(Icons.block_outlined)
          : CircleAvatar(child: Text('$place')),
      title: Text(title),
      subtitle: Text(detail),
      trailing: Text(trailing, style: theme.textTheme.labelLarge),
    );
  }
}

String _rankedDetail(ScoredListing item) {
  final parts = <String>[...item.reasons];
  if (item.missingAttributes.isNotEmpty) {
    parts.add('Left out: ${item.missingAttributes.join(', ')}');
  }
  if (parts.isEmpty) return 'No comparable attributes were available.';
  return parts.join(' · ');
}

String _baselineDetail(Listing subject, Listing candidate) {
  final kilometers = distanceKm(subject, candidate);
  final distance = kilometers == null
      ? 'Distance unknown'
      : '${kilometers < 10 ? kilometers.toStringAsFixed(1) : kilometers.toStringAsFixed(0)} km';
  return '$distance · ${candidate.propertyType.label}';
}

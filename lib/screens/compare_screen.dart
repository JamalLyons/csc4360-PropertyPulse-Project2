import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/listing_comparison.dart';

/// Side-by-side table of 2 to 3 saved listings.
class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key, required this.listings});

  final List<Listing> listings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = buildComparisonRows(listings);
    final bold = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    Widget cell(String text, {TextStyle? style, Key? key}) => Padding(
      padding: const EdgeInsets.all(8),
      child: Text(text, key: key, style: style),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Compare')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Table(
          border: TableBorder.all(color: theme.colorScheme.outlineVariant),
          columnWidths: const {0: IntrinsicColumnWidth()},
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            TableRow(
              children: [
                cell(''),
                for (final listing in listings)
                  cell(listing.title, style: bold),
              ],
            ),
            for (final row in rows)
              TableRow(
                children: [
                  cell(row.label, style: bold),
                  for (var i = 0; i < row.values.length; i++)
                    cell(
                      row.values[i],
                      key: Key('compare-${row.label}-${listings[i].id}'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

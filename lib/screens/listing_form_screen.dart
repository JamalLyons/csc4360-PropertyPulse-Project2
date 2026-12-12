import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/listing.dart';
import '../models/user_profile.dart';
import '../services/listing_service.dart';

typedef PickListingImage = Future<ListingImageDraft?> Function();

/// Create or edit a listing, including photo upload progress.
class ListingFormScreen extends StatefulWidget {
  const ListingFormScreen({
    super.key,
    required this.currentUserUid,
    required this.role,
    required this.listingService,
    this.existing,
    this.pickImage,
  });

  final String currentUserUid;
  final UserRole role;
  final ListingService listingService;
  final Listing? existing;
  final PickListingImage? pickImage;

  @override
  State<ListingFormScreen> createState() => _ListingFormScreenState();
}

class _ListingFormScreenState extends State<ListingFormScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priceController;
  late final TextEditingController _cityController;
  late final TextEditingController _bedroomsController;
  late final TextEditingController _bathroomsController;
  late final TextEditingController _livingAreaController;
  late final TextEditingController _latitudeController;
  late final TextEditingController _longitudeController;
  late PropertyType _type;
  late List<String> _amenities;
  late List<String> _existingUrls;
  final List<ListingImageDraft> _newImages = [];
  bool _forceFailure = false;
  bool _saving = false;
  double? _progress;
  String? _progressLabel;
  List<String> _errors = const [];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _priceController = TextEditingController(
      text: existing == null ? '' : existing.price.toString(),
    );
    _cityController = TextEditingController(text: existing?.city ?? '');
    _bedroomsController = TextEditingController(
      text: existing?.bedrooms?.toString() ?? '',
    );
    _bathroomsController = TextEditingController(
      text: existing?.bathrooms?.toString() ?? '',
    );
    _livingAreaController = TextEditingController(
      text: existing?.livingAreaSqft?.toString() ?? '',
    );
    _latitudeController = TextEditingController(
      text: existing?.latitude?.toString() ?? '',
    );
    _longitudeController = TextEditingController(
      text: existing?.longitude?.toString() ?? '',
    );
    _type = existing?.propertyType ?? PropertyType.house;
    _amenities = [...?existing?.amenities];
    _existingUrls = [...?existing?.imageUrls];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _cityController.dispose();
    _bedroomsController.dispose();
    _bathroomsController.dispose();
    _livingAreaController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    super.dispose();
  }

  int? _wholeOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  double? _decimalOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  List<String> _inputErrors() {
    final errors = <String>[];
    void whole(TextEditingController controller, String label) {
      final text = controller.text.trim();
      if (text.isEmpty) return;
      if (int.tryParse(text) == null) {
        errors.add('$label must be a whole number.');
      }
    }

    void decimal(TextEditingController controller, String label) {
      final text = controller.text.trim();
      if (text.isEmpty) return;
      if (double.tryParse(text) == null) {
        errors.add('$label must be a number.');
      }
    }

    whole(_bedroomsController, 'Bedrooms');
    whole(_bathroomsController, 'Bathrooms');
    whole(_livingAreaController, 'Living area');
    decimal(_latitudeController, 'Latitude');
    decimal(_longitudeController, 'Longitude');
    return errors;
  }

  Listing _draft(ListingStatus status) {
    final price = int.tryParse(_priceController.text.trim()) ?? 0;
    return Listing(
      id: widget.existing?.id ?? '',
      sellerId: widget.existing?.sellerId ?? widget.currentUserUid,
      title: _titleController.text,
      description: _descriptionController.text,
      price: price,
      city: _cityController.text,
      cityKey: cityKeyOf(_cityController.text),
      propertyType: _type,
      amenities: List<String>.from(_amenities),
      status: status,
      imageUrls: List<String>.from(_existingUrls),
      bedrooms: _wholeOrNull(_bedroomsController),
      bathrooms: _wholeOrNull(_bathroomsController),
      livingAreaSqft: _wholeOrNull(_livingAreaController),
      latitude: _decimalOrNull(_latitudeController),
      longitude: _decimalOrNull(_longitudeController),
      createdAt: widget.existing?.createdAt,
    );
  }

  Future<void> _addImage() async {
    final picker = widget.pickImage ?? _pickFromGallery;
    final image = await picker();
    if (image == null || !mounted) return;
    if (_existingUrls.length + _newImages.length >= ListingLimits.maxImages) {
      setState(() {
        _errors = [
          'A listing can have at most ${ListingLimits.maxImages} images.',
        ];
      });
      return;
    }
    setState(() => _newImages.add(image));
  }

  Future<ListingImageDraft?> _pickFromGallery() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return ListingImageDraft(
      bytes: bytes,
      contentType: 'image/jpeg',
      fileName: file.name,
    );
  }

  Future<void> _save(ListingStatus status) async {
    final draft = _draft(status);
    final errors = [
      ..._inputErrors(),
      ...ListingValidators.validate(
        draft,
        publishing: status == ListingStatus.published,
        pendingImageCount: _newImages.length,
      ),
    ];
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }

    setState(() {
      _saving = true;
      _errors = const [];
      _progress = _newImages.isEmpty ? null : 0;
      _progressLabel = null;
    });
    try {
      await widget.listingService.save(
        currentUserUid: widget.currentUserUid,
        role: widget.role,
        draft: draft,
        newImages: List<ListingImageDraft>.from(_newImages),
        forceUploadFailure: _forceFailure,
        onProgress: (index, total, progress) {
          if (!mounted) return;
          setState(() {
            _progress = progress;
            _progressLabel = 'Uploading photo ${index + 1} of $total';
          });
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } on ListingImageException catch (error) {
      if (!mounted) return;
      setState(() => _errors = [error.message]);
    } on ListingPermissionException catch (error) {
      if (!mounted) return;
      setState(() => _errors = [error.message]);
    } on ListingValidationException catch (error) {
      if (!mounted) return;
      setState(() => _errors = error.messages);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editingPublished = widget.existing?.status == ListingStatus.published;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New listing' : 'Edit listing'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          TextField(
            key: const Key('listing-title'),
            controller: _titleController,
            decoration: const InputDecoration(labelText: 'Title'),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-description'),
            controller: _descriptionController,
            decoration: const InputDecoration(labelText: 'Description'),
            minLines: 3,
            maxLines: 6,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-price'),
            controller: _priceController,
            decoration: const InputDecoration(
              labelText: 'Price (USD)',
              helperText: 'Whole dollars from \$1 to \$100,000,000.',
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-city'),
            controller: _cityController,
            decoration: const InputDecoration(labelText: 'City'),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          Text(
            'Optional. Leave a field blank when you do not know it. Comparable ranking skips blank attributes.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-bedrooms'),
            controller: _bedroomsController,
            decoration: const InputDecoration(
              labelText: 'Bedrooms',
              helperText: 'Whole number from 0 to 20.',
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-bathrooms'),
            controller: _bathroomsController,
            decoration: const InputDecoration(
              labelText: 'Bathrooms',
              helperText: 'Whole number from 0 to 20.',
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-living-area'),
            controller: _livingAreaController,
            decoration: const InputDecoration(
              labelText: 'Living area (sqft)',
              helperText: 'From 1 to 100,000.',
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-latitude'),
            controller: _latitudeController,
            decoration: const InputDecoration(
              labelText: 'Latitude',
              helperText: 'From -90 to 90. Required if longitude is set.',
            ),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('listing-longitude'),
            controller: _longitudeController,
            decoration: const InputDecoration(
              labelText: 'Longitude',
              helperText: 'From -180 to 180. Required if latitude is set.',
            ),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),
          const SizedBox(height: 16),
          Text('Property type', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in PropertyType.values)
                ChoiceChip(
                  label: Text(type.label),
                  selected: _type == type,
                  onSelected: (_) => setState(() => _type = type),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Amenities', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in kListingAmenities.entries)
                FilterChip(
                  label: Text(entry.value),
                  selected: _amenities.contains(entry.key),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _amenities.add(entry.key);
                      } else {
                        _amenities.remove(entry.key);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Photos', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Up to ${ListingLimits.maxImages} images, 5 MB each. Search cards load only the first photo.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _existingUrls.length; i++)
                _PhotoTile(
                  child: Image.network(_existingUrls[i], fit: BoxFit.cover),
                  onRemove: () => setState(() => _existingUrls.removeAt(i)),
                ),
              for (var i = 0; i < _newImages.length; i++)
                _PhotoTile(
                  child: Image.memory(
                    _newImages[i].bytes,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.image_outlined),
                  ),
                  onRemove: () => setState(() => _newImages.removeAt(i)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('add-listing-photo'),
            onPressed: _saving ? null : _addImage,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Add photo'),
          ),
          SwitchListTile(
            key: const Key('force-upload-failure'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Force the next upload to fail'),
            subtitle: const Text(
              'Demo switch. The photo is rejected before it is stored.',
            ),
            value: _forceFailure,
            onChanged: _saving
                ? null
                : (value) => setState(() => _forceFailure = value),
          ),
          if (_progress != null) ...[
            Text(_progressLabel ?? 'Uploading photo'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _progress),
          ],
          if (_errors.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final error in _errors)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 16),
          if (!editingPublished)
            OutlinedButton(
              key: const Key('save-draft'),
              onPressed: _saving ? null : () => _save(ListingStatus.draft),
              child: const Text('Save draft'),
            ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('publish-listing'),
            onPressed: _saving ? null : () => _save(ListingStatus.published),
            child: Text(editingPublished ? 'Save changes' : 'Publish listing'),
          ),
        ],
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: 96, height: 96, child: child),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton(
            tooltip: 'Remove photo',
            onPressed: onRemove,
            icon: const Icon(Icons.close),
          ),
        ),
      ],
    );
  }
}

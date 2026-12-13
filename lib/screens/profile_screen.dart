import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/crash_service.dart';
import '../services/remote_config_service.dart';
import '../services/profile_service.dart';

/// Displays and (when [isOwner] is true) edits a buyer or seller profile.
/// Private contact details are only loaded and editable by the profile owner.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.profileUid,
    required this.currentUserUid,
    required this.profileService,
    required this.authService,
  });

  final String profileUid;
  final String currentUserUid;
  final ProfileService profileService;
  final AuthService authService;

  bool get isOwner => profileUid == currentUserUid;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _bioController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  UserRole _role = UserRole.buyer;
  PreferredContactMethod _contactMethod = PreferredContactMethod.inApp;
  bool _isEditing = false;
  bool _isSaving = false;
  bool _seededFromStream = false;

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _populateForm(UserProfile profile, PrivateContactInfo? contact) {
    if (_isEditing && _seededFromStream) return;
    _nameController.text = profile.displayName;
    _cityController.text = profile.city;
    _bioController.text = profile.bio;
    _role = profile.role;
    if (contact != null) {
      _emailController.text = contact.email;
      _phoneController.text = contact.phone;
      _contactMethod = contact.preferredContactMethod;
    }
    _seededFromStream = true;
  }

  Future<void> _saveChanges(UserProfile currentProfile) async {
    if (!widget.isOwner) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final updatedProfile = currentProfile.copyWith(
        displayName: _nameController.text.trim(),
        role: _role,
        city: _cityController.text.trim(),
        bio: _bioController.text.trim(),
      );
      await widget.profileService.updateProfile(updatedProfile);

      final updatedContact = PrivateContactInfo(
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        preferredContactMethod: _contactMethod,
      );
      await widget.profileService.updatePrivateContact(
        widget.profileUid,
        updatedContact,
      );

      if (!mounted) return;
      setState(() => _isEditing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save profile: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isOwner ? 'My Profile' : 'User Profile'),
        actions: [
          if (widget.isOwner)
            IconButton(
              tooltip: 'Sign out',
              onPressed: () => widget.authService.signOut(),
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: StreamBuilder<UserProfile?>(
        stream: widget.profileService.watchProfile(widget.profileUid),
        builder: (context, profileSnapshot) {
          if (profileSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (profileSnapshot.hasError) {
            return Center(
              child: Text('Error loading profile: ${profileSnapshot.error}'),
            );
          }

          final profile = profileSnapshot.data ??
              UserProfile(
                uid: widget.profileUid,
                displayName: widget.authService.currentUser?.displayName ??
                    'PropertyPulse User',
                role: UserRole.buyer,
              );

          if (!widget.isOwner) {
            return _buildBody(context, profile, null);
          }

          return StreamBuilder<PrivateContactInfo?>(
            stream: widget.profileService.watchPrivateContact(widget.profileUid),
            builder: (context, contactSnapshot) {
              final contact = contactSnapshot.data ??
                  PrivateContactInfo(
                    email: widget.authService.currentUser?.email ?? '',
                  );
              _populateForm(profile, contact);
              return _buildBody(context, profile, contact);
            },
          );
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    UserProfile profile,
    PrivateContactInfo? contact,
  ) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text(
                        profile.displayName.isNotEmpty
                            ? profile.displayName[0].toUpperCase()
                            : 'P',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.displayName.isEmpty
                                ? 'Unnamed User'
                                : profile.displayName,
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Chip(
                                label: Text(profile.role.label),
                                visualDensity: VisualDensity.compact,
                              ),
                              if (profile.city.isNotEmpty)
                                Text(
                                  profile.city,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (widget.isOwner && !_isEditing)
                      IconButton.filledTonal(
                        tooltip: 'Edit profile',
                        onPressed: () {
                          _seededFromStream = false;
                          _populateForm(profile, contact);
                          setState(() => _isEditing = true);
                        },
                        icon: const Icon(Icons.edit_outlined),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_isEditing && widget.isOwner) ...[
              _buildEditForm(context, profile),
            ] else ...[
              _buildReadOnlyDetails(context, profile, contact),
            ],
            if (widget.isOwner)
              ValueListenableBuilder<AppFlags>(
                valueListenable: RemoteConfigService.instance.flags,
                builder: (context, flags, _) {
                  if (!kDebugMode && !flags.showCrashTest) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: OutlinedButton.icon(
                      key: const Key('test-crash'),
                      onPressed: () => CrashService.instance.testCrash(),
                      icon: const Icon(Icons.bug_report_outlined),
                      label: const Text('Send test crash'),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadOnlyDetails(
    BuildContext context,
    UserProfile profile,
    PrivateContactInfo? contact,
  ) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  profile.bio.isEmpty
                      ? 'No bio added yet.'
                      : profile.bio,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (widget.isOwner && contact != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Private Contact Details',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Only visible to you (protected by Firestore security rules).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.email_outlined),
                    title: const Text('Email'),
                    subtitle: Text(
                      contact.email.isEmpty ? 'Not set' : contact.email,
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.phone_outlined),
                    title: const Text('Phone'),
                    subtitle: Text(
                      contact.phone.isEmpty ? 'Not set' : contact.phone,
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: const Text('Preferred contact'),
                    subtitle: Text(contact.preferredContactMethod.label),
                  ),
                ],
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.privacy_tip_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Private contact details are hidden for other users.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEditForm(BuildContext context, UserProfile profile) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Public Profile',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Display name'),
              validator: ProfileValidators.validateDisplayName,
            ),
            const SizedBox(height: 12),
            SegmentedButton<UserRole>(
              segments: const [
                ButtonSegment(
                  value: UserRole.buyer,
                  label: Text('Buyer'),
                  icon: Icon(Icons.search),
                ),
                ButtonSegment(
                  value: UserRole.seller,
                  label: Text('Seller'),
                  icon: Icon(Icons.sell_outlined),
                ),
              ],
              selected: {_role},
              onSelectionChanged: (selection) {
                setState(() => _role = selection.first);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cityController,
              decoration: const InputDecoration(labelText: 'City'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _bioController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Bio'),
              validator: ProfileValidators.validateBio,
            ),
            const SizedBox(height: 20),
            Text(
              'Private Contact Details (Owner Only)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Contact email'),
              validator: ProfileValidators.validateEmail,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone number (optional)',
              ),
              validator: ProfileValidators.validatePhone,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<PreferredContactMethod>(
              initialValue: _contactMethod,
              decoration: const InputDecoration(
                labelText: 'Preferred contact method',
              ),
              items: PreferredContactMethod.values
                  .map(
                    (method) => DropdownMenuItem(
                      value: method,
                      child: Text(method.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _contactMethod = value);
                }
              },
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSaving
                        ? null
                        : () => setState(() => _isEditing = false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _isSaving ? null : () => _saveChanges(profile),
                    child: _isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

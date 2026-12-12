import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/listing_service.dart';
import '../services/profile_service.dart';
import '../services/saved_service.dart';
import '../services/viewing_service.dart';
import 'explore_screen.dart';
import 'listing_form_screen.dart';
import 'profile_screen.dart';
import 'viewings_screen.dart';

/// Primary bottom-navigation shell for authenticated users.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.currentUserUid,
    required this.authService,
    required this.profileService,
    required this.listingService,
    required this.viewingService,
    required this.savedService,
    this.pickListingImage,
    this.initialIndex = 0,
  });

  final String currentUserUid;
  final AuthService authService;
  final ProfileService profileService;
  final ListingService listingService;
  final ViewingService viewingService;
  final SavedService savedService;
  final PickListingImage? pickListingImage;
  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _selectedIndex = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserProfile?>(
      stream: widget.profileService.watchProfile(widget.currentUserUid),
      builder: (context, profileSnapshot) {
        return _buildShell(profileSnapshot.data?.role);
      },
    );
  }

  Widget _buildShell(UserRole? role) {
    final destinations = [
      ExploreScreen(
        currentUserUid: widget.currentUserUid,
        role: role,
        listingService: widget.listingService,
        viewingService: widget.viewingService,
        savedService: widget.savedService,
        pickImage: widget.pickListingImage,
      ),
      _PlaceholderTab(
        title: 'Saved & Compare',
        subtitle:
            'Week 3: Save properties to your shortlist and compare attributes side-by-side.',
        icon: Icons.bookmark_outline,
      ),
      ViewingsScreen(
        currentUserUid: widget.currentUserUid,
        role: role,
        viewingService: widget.viewingService,
      ),
      ProfileScreen(
        profileUid: widget.currentUserUid,
        currentUserUid: widget.currentUserUid,
        profileService: widget.profileService,
        authService: widget.authService,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: destinations,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Inbox',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 48, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(title, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

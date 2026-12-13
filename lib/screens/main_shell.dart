import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/listing_service.dart';
import '../services/messaging_service.dart';
import '../services/profile_service.dart';
import '../services/push_service.dart';
import '../services/saved_service.dart';
import '../services/viewing_service.dart';
import 'explore_screen.dart';
import 'listing_form_screen.dart';
import 'messages_screen.dart';
import 'profile_screen.dart';
import 'saved_screen.dart';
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
    required this.messagingService,
    this.pickListingImage,
    this.initialIndex = 0,
  });

  final String currentUserUid;
  final AuthService authService;
  final ProfileService profileService;
  final ListingService listingService;
  final ViewingService viewingService;
  final SavedService savedService;
  final MessagingService messagingService;
  final PickListingImage? pickListingImage;
  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _selectedIndex = widget.initialIndex;

  StreamSubscription<PushMessage>? _foregroundPushes;

  @override
  void initState() {
    super.initState();
    PushService.instance.start(widget.currentUserUid);
    _foregroundPushes = PushService.instance.onForeground.listen(_showPush);
  }

  @override
  void dispose() {
    _foregroundPushes?.cancel();
    super.dispose();
  }

  /// In-app alert for a push that arrives while the app is open.
  void _showPush(PushMessage message) {
    if (!mounted) return;
    final text = [
      message.title,
      message.body,
    ].where((part) => part.isNotEmpty).join(': ');
    if (text.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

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
        messagingService: widget.messagingService,
        pickImage: widget.pickListingImage,
      ),
      SavedScreen(
        currentUserUid: widget.currentUserUid,
        role: role,
        savedService: widget.savedService,
        listingService: widget.listingService,
        viewingService: widget.viewingService,
        messagingService: widget.messagingService,
      ),
      ViewingsScreen(
        currentUserUid: widget.currentUserUid,
        role: role,
        viewingService: widget.viewingService,
      ),
      MessagesScreen(
        currentUserUid: widget.currentUserUid,
        messagingService: widget.messagingService,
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
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum),
            label: 'Messages',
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

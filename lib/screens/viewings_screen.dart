import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../models/viewing.dart';
import '../services/viewing_service.dart';

/// Signed-in user's viewing requests. Sellers confirm or decline.
/// Buyers see status and can cancel a request they still hold.
class ViewingsScreen extends StatelessWidget {
  const ViewingsScreen({
    super.key,
    required this.currentUserUid,
    required this.role,
    required this.viewingService,
  });

  final String currentUserUid;
  final UserRole? role;
  final ViewingService viewingService;

  Future<void> _run(
    BuildContext context,
    Future<Viewing> action,
    String success,
  ) async {
    try {
      await action;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success)),
      );
    } on ViewingPermissionException catch (error) {
      _showError(context, error.message);
    } on ViewingValidationException catch (error) {
      _showError(context, error.message);
    } on ViewingConflictException catch (error) {
      _showError(context, error.message);
    } catch (_) {
      _showError(context, 'Could not update that viewing. Try again.');
    }
  }

  void _showError(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Viewings')),
      body: StreamBuilder<List<Viewing>>(
        stream: viewingService.watchForUser(currentUserUid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final viewings = snapshot.data ?? const <Viewing>[];
          if (viewings.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'You have no viewings yet.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: viewings.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final viewing = viewings[index];
              return _ViewingCard(
                viewing: viewing,
                currentUserUid: currentUserUid,
                role: role,
                onConfirm: () => _run(
                  context,
                  viewingService.confirm(
                    currentUserUid: currentUserUid,
                    role: role ?? UserRole.buyer,
                    viewingId: viewing.id,
                  ),
                  'Viewing confirmed.',
                ),
                onDecline: () => _run(
                  context,
                  viewingService.decline(
                    currentUserUid: currentUserUid,
                    role: role ?? UserRole.buyer,
                    viewingId: viewing.id,
                  ),
                  'Viewing declined.',
                ),
                onCancel: () => _run(
                  context,
                  viewingService.cancel(
                    currentUserUid: currentUserUid,
                    viewingId: viewing.id,
                  ),
                  'Viewing cancelled.',
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ViewingCard extends StatelessWidget {
  const _ViewingCard({
    required this.viewing,
    required this.currentUserUid,
    required this.role,
    required this.onConfirm,
    required this.onDecline,
    required this.onCancel,
  });

  final Viewing viewing;
  final String currentUserUid;
  final UserRole? role;
  final VoidCallback onConfirm;
  final VoidCallback onDecline;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isBuyer = viewing.buyerId == currentUserUid;
    final isSeller =
        role == UserRole.seller && viewing.sellerId == currentUserUid;
    final canRespond = isSeller && viewing.status == ViewingStatus.requested;
    final canCancel = isBuyer && viewing.status.holdsSlot;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(viewing.listingTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(formatViewingStart(viewing.start)),
            const SizedBox(height: 8),
            Chip(label: Text(viewing.status.label)),
            const SizedBox(height: 4),
            Text(
              isBuyer
                  ? 'You requested this viewing.'
                  : 'A buyer requested this viewing.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (canRespond) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      key: Key('confirm-viewing-${viewing.id}'),
                      onPressed: onConfirm,
                      child: const Text('Confirm'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: Key('decline-viewing-${viewing.id}'),
                      onPressed: onDecline,
                      child: const Text('Decline'),
                    ),
                  ),
                ],
              ),
            ],
            if (canCancel) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                key: Key('cancel-viewing-${viewing.id}'),
                onPressed: onCancel,
                child: Text(
                  viewing.status == ViewingStatus.confirmed
                      ? 'Cancel viewing'
                      : 'Cancel request',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import 'listing.dart';

/// Lifecycle of a viewing request.
///
/// `requested` and `confirmed` hold the slot. `declined` and `cancelled`
/// release it so another buyer can book the same listing and start time.
enum ViewingStatus {
  requested,
  confirmed,
  declined,
  cancelled;

  String get label => switch (this) {
        ViewingStatus.requested => 'Requested',
        ViewingStatus.confirmed => 'Confirmed',
        ViewingStatus.declined => 'Declined',
        ViewingStatus.cancelled => 'Cancelled',
      };

  bool get holdsSlot =>
      this == ViewingStatus.requested || this == ViewingStatus.confirmed;

  static ViewingStatus fromString(String? value) {
    return switch (value) {
      'confirmed' => ViewingStatus.confirmed,
      'declined' => ViewingStatus.declined,
      'cancelled' => ViewingStatus.cancelled,
      _ => ViewingStatus.requested,
    };
  }
}

/// A 30-minute viewing is the only duration this app books.
const int kViewingDurationMinutes = 30;

const int kViewingSlotMillis = kViewingDurationMinutes * 60 * 1000;

/// Deterministic id for `viewingSlots/{listingId}_{startEpochMillis}`.
String viewingSlotId(String listingId, DateTime start) =>
    '${listingId}_${start.toUtc().millisecondsSinceEpoch}';

/// True when [start] lands on a 30-minute boundary in epoch time.
bool viewingStartIsOnGrid(DateTime start) =>
    start.toUtc().millisecondsSinceEpoch % kViewingSlotMillis == 0;

/// Upcoming on-grid starts during local business hours (9:00–17:00).
List<DateTime> upcomingViewingStarts(DateTime now, {int days = 3}) {
  final utc = now.toUtc();
  final remainder = utc.millisecondsSinceEpoch % kViewingSlotMillis;
  var cursor = DateTime.fromMillisecondsSinceEpoch(
    utc.millisecondsSinceEpoch - remainder + kViewingSlotMillis,
    isUtc: true,
  );
  final until = utc.add(Duration(days: days));
  final results = <DateTime>[];
  while (cursor.isBefore(until)) {
    final local = cursor.toLocal();
    final minutes = local.hour * 60 + local.minute;
    if (minutes >= 9 * 60 && minutes <= 17 * 60) {
      results.add(cursor);
    }
    cursor = cursor.add(const Duration(minutes: kViewingDurationMinutes));
  }
  return results;
}

String formatViewingStart(DateTime start) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = start.toLocal();
  final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final suffix = local.hour >= 12 ? 'PM' : 'AM';
  return '${months[local.month - 1]} ${local.day}, $hour12:$minute $suffix';
}

class ViewingPermissionException implements Exception {
  const ViewingPermissionException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ViewingValidationException implements Exception {
  const ViewingValidationException(this.messages);
  final List<String> messages;

  String get message => messages.join('\n');

  @override
  String toString() => message;
}

class ViewingConflictException implements Exception {
  const ViewingConflictException([
    this.message = 'That time is already booked.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// In-app notice stored at `users/{uid}/notifications/{id}`.
class InAppNotification {
  const InAppNotification({
    required this.id,
    required this.recipientId,
    required this.viewingId,
    required this.listingId,
    required this.type,
    required this.message,
    this.createdAt,
  });

  final String id;
  final String recipientId;
  final String viewingId;
  final String listingId;
  final String type;
  final String message;
  final DateTime? createdAt;

  factory InAppNotification.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    return InAppNotification(
      id: id,
      recipientId: (map['recipientId'] as String?) ?? '',
      viewingId: (map['viewingId'] as String?) ?? '',
      listingId: (map['listingId'] as String?) ?? '',
      type: (map['type'] as String?) ?? '',
      message: (map['message'] as String?) ?? '',
      createdAt: _parseTimestamp(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'recipientId': recipientId,
      'viewingId': viewingId,
      'listingId': listingId,
      'type': type,
      'message': message,
    };
  }
}

/// One buyer's request to see a listing at a single start time.
class Viewing {
  const Viewing({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.buyerId,
    required this.sellerId,
    required this.start,
    required this.status,
    this.durationMinutes = kViewingDurationMinutes,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String listingId;
  final String listingTitle;
  final String buyerId;
  final String sellerId;
  final DateTime start;
  final int durationMinutes;
  final ViewingStatus status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get slotId => viewingSlotId(listingId, start);

  factory Viewing.fromMap(Map<String, dynamic> map, {required String id}) {
    final start = _parseTimestamp(map['start']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return Viewing(
      id: id,
      listingId: (map['listingId'] as String?) ?? '',
      listingTitle: (map['listingTitle'] as String?) ?? '',
      buyerId: (map['buyerId'] as String?) ?? '',
      sellerId: (map['sellerId'] as String?) ?? '',
      start: start,
      durationMinutes:
          (map['durationMinutes'] as num?)?.toInt() ?? kViewingDurationMinutes,
      status: ViewingStatus.fromString(map['status'] as String?),
      createdAt: _parseTimestamp(map['createdAt']),
      updatedAt: _parseTimestamp(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'listingId': listingId,
      'listingTitle': listingTitle.trim(),
      'buyerId': buyerId,
      'sellerId': sellerId,
      'start': Timestamp.fromDate(start.toUtc()),
      'durationMinutes': durationMinutes,
      'status': status.name,
    };
  }

  Viewing copyWith({
    String? id,
    String? listingId,
    String? listingTitle,
    String? buyerId,
    String? sellerId,
    DateTime? start,
    int? durationMinutes,
    ViewingStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Viewing(
      id: id ?? this.id,
      listingId: listingId ?? this.listingId,
      listingTitle: listingTitle ?? this.listingTitle,
      buyerId: buyerId ?? this.buyerId,
      sellerId: sellerId ?? this.sellerId,
      start: start ?? this.start,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Lock document written in the same transaction as an active viewing.
class ViewingSlot {
  const ViewingSlot({
    required this.id,
    required this.listingId,
    required this.startEpochMillis,
    required this.viewingId,
    required this.buyerId,
    required this.sellerId,
  });

  final String id;
  final String listingId;
  final int startEpochMillis;
  final String viewingId;
  final String buyerId;
  final String sellerId;

  factory ViewingSlot.forViewing(Viewing viewing) {
    return ViewingSlot(
      id: viewing.slotId,
      listingId: viewing.listingId,
      startEpochMillis: viewing.start.toUtc().millisecondsSinceEpoch,
      viewingId: viewing.id,
      buyerId: viewing.buyerId,
      sellerId: viewing.sellerId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'listingId': listingId,
      'startEpochMillis': startEpochMillis,
      'viewingId': viewingId,
      'buyerId': buyerId,
      'sellerId': sellerId,
    };
  }
}

/// Field checks shared by the request form and [ViewingService].
abstract final class ViewingValidators {
  static List<String> validateStart(DateTime start, {required DateTime now}) {
    final errors = <String>[];
    if (!start.isAfter(now)) {
      errors.add('Choose a start time in the future.');
    }
    if (!viewingStartIsOnGrid(start)) {
      errors.add('Choose a start time on a 30-minute mark.');
    }
    return errors;
  }

  static List<String> validateRequest(Viewing viewing, {required DateTime now}) {
    final errors = validateStart(viewing.start, now: now);
    if (viewing.durationMinutes != kViewingDurationMinutes) {
      errors.add('A viewing lasts 30 minutes.');
    }
    if (viewing.status != ViewingStatus.requested) {
      errors.add('A new viewing starts as requested.');
    }
    if (viewing.buyerId.isEmpty || viewing.sellerId.isEmpty) {
      errors.add('A viewing needs a buyer and a seller.');
    }
    if (viewing.buyerId == viewing.sellerId) {
      errors.add('You cannot request a viewing on your own listing.');
    }
    final title = viewing.listingTitle.trim();
    if (title.length < 3 || title.length > 80) {
      errors.add('Listing title must be 3 to 80 characters.');
    }
    return errors;
  }
}

/// Who may move a viewing between statuses.
abstract final class ViewingStatusMachine {
  static void assertTransition({
    required ViewingStatus current,
    required ViewingStatus next,
    required String actorUid,
    required String buyerId,
    required String sellerId,
  }) {
    switch (next) {
      case ViewingStatus.confirmed:
        _assertSeller(
          actorUid: actorUid,
          sellerId: sellerId,
          message: 'Only the seller of this listing can confirm a viewing.',
        );
        _assertRequested(current, 'confirmed');
      case ViewingStatus.declined:
        _assertSeller(
          actorUid: actorUid,
          sellerId: sellerId,
          message: 'Only the seller of this listing can decline a viewing.',
        );
        _assertRequested(current, 'declined');
      case ViewingStatus.cancelled:
        if (actorUid != buyerId) {
          throw const ViewingPermissionException(
            'Only the buyer who requested this viewing can cancel it.',
          );
        }
        if (current != ViewingStatus.requested &&
            current != ViewingStatus.confirmed) {
          throw const ViewingValidationException([
            'This viewing can no longer be cancelled.',
          ]);
        }
      case ViewingStatus.requested:
        throw const ViewingValidationException([
          'A viewing cannot return to requested.',
        ]);
    }
  }

  static void _assertSeller({
    required String actorUid,
    required String sellerId,
    required String message,
  }) {
    if (actorUid != sellerId) {
      throw ViewingPermissionException(message);
    }
  }

  static void _assertRequested(ViewingStatus current, String action) {
    if (current != ViewingStatus.requested) {
      throw ViewingValidationException([
        'Only a requested viewing can be $action.',
      ]);
    }
  }
}

/// Notices written for both parties on each status change.
List<InAppNotification> viewingNotificationsFor(Viewing viewing) {
  final type = viewing.status.name;
  return [
    for (final recipientId in [viewing.buyerId, viewing.sellerId])
      InAppNotification(
        id: '${viewing.id}_${recipientId}_$type',
        recipientId: recipientId,
        viewingId: viewing.id,
        listingId: viewing.listingId,
        type: type,
        message: _noticeMessage(viewing, recipientId),
      ),
  ];
}

String _noticeMessage(Viewing viewing, String recipientId) {
  final when = formatViewingStart(viewing.start);
  final title = viewing.listingTitle.trim();
  final forBuyer = recipientId == viewing.buyerId;
  return switch (viewing.status) {
    ViewingStatus.requested when forBuyer =>
      'You requested a viewing of $title on $when.',
    ViewingStatus.requested =>
      'A buyer requested a viewing of $title on $when.',
    ViewingStatus.confirmed when forBuyer =>
      'Your viewing of $title on $when was confirmed.',
    ViewingStatus.confirmed =>
      'You confirmed the viewing of $title on $when.',
    ViewingStatus.declined when forBuyer =>
      'Your viewing of $title on $when was declined.',
    ViewingStatus.declined =>
      'You declined the viewing of $title on $when.',
    ViewingStatus.cancelled when forBuyer =>
      'You cancelled the viewing of $title on $when.',
    ViewingStatus.cancelled =>
      'The buyer cancelled the viewing of $title on $when.',
  };
}

/// The signed-in user may request a viewing only on someone else's published listing.
void assertCanRequestViewing({
  required String currentUserUid,
  required Listing listing,
}) {
  if (listing.status != ListingStatus.published) {
    throw const ViewingValidationException([
      'Viewings can only be requested on a published listing.',
    ]);
  }
  if (listing.sellerId == currentUserUid) {
    throw const ViewingPermissionException(
      'You cannot request a viewing on your own listing.',
    );
  }
}

DateTime? _parseTimestamp(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

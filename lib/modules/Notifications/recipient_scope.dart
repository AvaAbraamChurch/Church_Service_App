import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/userType_enum.dart';

/// Who a sender may notify from the «إرسال إشعار» screen.
class RecipientScope {
  /// The user types shown as selectable groups, in display order.
  final List<UserType> groups;

  /// True when recipients come from the whole church (every class and
  /// gender); false when limited to the sender's gender / class.
  final bool wholeChurch;

  const RecipientScope(this.groups, {required this.wholeChurch});
}

RecipientScope recipientScopeFor(UserModel sender) {
  if (sender.isAdmin) {
    return const RecipientScope([
      UserType.priest,
      UserType.superServant,
      UserType.servant,
      UserType.child,
    ], wholeChurch: true);
  }
  switch (sender.userType) {
    case UserType.priest:
      return const RecipientScope([
        UserType.superServant,
        UserType.servant,
        UserType.child,
      ], wholeChurch: true);
    case UserType.superServant:
      return const RecipientScope([
        UserType.servant,
        UserType.child,
      ], wholeChurch: false);
    case UserType.servant:
      return const RecipientScope([UserType.child], wholeChurch: false);
    default:
      return const RecipientScope([], wholeChurch: false);
  }
}

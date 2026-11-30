import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Club/club_screen.dart';
import 'stitch_bottom_nav.dart';
import 'package:flutter/material.dart';
import '../modules/Chat/conversations_list_screen.dart';
import '../modules/Home/home_screen.dart';
import '../modules/Notifications/notifications_screen.dart';
import '../modules/Profile/profile_screen.dart';
import '../modules/Attendance/attendance_screen.dart';
import 'package:church/core/repositories/messages_repository.dart';
import 'package:church/core/services/app_settings_service.dart';
import 'package:church/core/services/coupon_notification_router.dart';
import 'dart:async';

class HomeLayout extends StatefulWidget {
  final String userId;
  final UserType userType;
  final String userClass;
  final Gender gender;

  const HomeLayout(
      {super.key, required this.userId, required this.userType, required this.userClass, required this.gender});

  @override
  State<HomeLayout> createState() => _HomeLayoutState();
}

class _HomeLayoutState extends State<HomeLayout>
    with SingleTickerProviderStateMixin {
  int _tabIndex = 2;

  int get tabIndex => _tabIndex;

  set tabIndex(int v) {
    _tabIndex = v;
    setState(() {});
  }

  late PageController pageController;

  // Messages ---> 0
  // Profile ---> 1
  // Home ---> 2
  // Events ---> 3
  // Notifications ---> 4
  // Club ---> 5

  // We build icons dynamically in build() using the unread count stream.

  late Future<UserModel> _currentUserFuture;

  final AppSettingsService _appSettings = AppSettingsService();
  bool _clubEnabled = true;
  StreamSubscription<bool>? _clubSub;

  @override
  void initState() {
    super.initState();
    pageController = PageController(initialPage: _tabIndex);
    // Cold-start coupon notification tap: open the history once home is up.
    if (CouponNotificationRouter.hasPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        CouponNotificationRouter(navigatorKey: appNavigatorKey).openPending();
      });
    }
    _currentUserFuture = UsersRepository().getUserById(widget.userId);
    _clubSub = _appSettings.clubEnabledStream().listen((enabled) {
      if (!mounted) return;
      setState(() => _clubEnabled = enabled);
      // If the club tab was closed while the user was viewing it, go home.
      if (!enabled && _tabIndex == 5) {
        _tabIndex = 2;
        if (pageController.hasClients) pageController.jumpToPage(2);
      }
    });
  }

  @override
  void dispose() {
    _clubSub?.cancel();
    pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MessagesRepository messagesRepo = MessagesRepository();

    // Stream for unread messages count for this user
    final Stream<int> unreadStream = messagesRepo.getUnreadMessageCount(
        widget.userId);

    // Club tab shows only for boys AND only while an admin keeps it open.
    final bool showClub = widget.gender == Gender.male && _clubEnabled;

    return ThemedScaffold(
      bottomNavigationBar: StreamBuilder<int>(
        stream: unreadStream,
        initialData: 0,
        builder: (context, snapshot) {
          final unread = snapshot.data ?? 0;
          final items = [
            StitchNavItem(
              Icons.chat_bubble_outline_rounded,
              Icons.chat_bubble_rounded,
              'محادثاتي',
              badge: unread,
            ),
            const StitchNavItem(
              Icons.person_outline_rounded,
              Icons.person_rounded,
              'حسابي',
            ),
            const StitchNavItem(
              Icons.home_outlined,
              Icons.home_rounded,
              'الرئيسية',
            ),
            const StitchNavItem(
              Icons.event_note_outlined,
              Icons.event_note_rounded,
              'الأنشطة',
            ),
            const StitchNavItem(
              Icons.notifications_none_rounded,
              Icons.notifications_rounded,
              'الإشعارات',
            ),
            if (showClub)
              const StitchNavItem(
                Icons.sports_esports_outlined,
                Icons.sports_esports_rounded,
                'النادي',
              ),
          ];
          return StitchBottomNav(
            items: items,
            current: tabIndex < items.length ? tabIndex : 2,
            onTap: (index) {
              tabIndex = index;
              pageController.jumpToPage(tabIndex);
            },
          );
        },
      ),
      body: PageView(
        controller: pageController,
        reverse: true,
        onPageChanged: (index) {
          tabIndex = index;
        },
        children: [
          ConversationsListScreen(),
          ProfileScreen(),
          HomeScreen(userId: widget.userId),
          AttendanceScreen(
            userId: widget.userId,
            userType: widget.userType,
            userClass: widget.userClass,
            gender: widget.gender,
          ),
          NotificationsScreen(),
          if (showClub)
            FutureBuilder<UserModel>(
            future: _currentUserFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return const Center(child: Text('تعذر تحميل بيانات المستخدم'));
              }
              return ClubScreen(user: snapshot.data!);
            },
          ),
        ],
      ),
    );
  }
}

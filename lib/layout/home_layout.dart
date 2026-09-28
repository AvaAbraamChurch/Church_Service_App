import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Club/club_screen.dart';
import 'package:circle_nav_bar/circle_nav_bar.dart';
import 'package:flutter/material.dart';
import '../core/styles/colors.dart';
import '../modules/Chat/conversations_list_screen.dart';
import '../modules/Home/home_screen.dart';
import '../modules/Notifications/notifications_screen.dart';
import '../modules/Profile/profile_screen.dart';
import '../modules/Attendance/attendance_screen.dart';
import 'package:church/core/repositories/messages_repository.dart';
import 'package:church/core/services/app_settings_service.dart';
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

  Widget _iconWithBadge(Widget icon, int unreadCount, {bool active = false}) {
    if (unreadCount <= 0) return icon;
    final badgeText = unreadCount > 99 ? '99+' : unreadCount.toString();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -8,
          top: -8,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.8, end: 1.0),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeInOut,
            builder: (context, scale, child) {
              return Transform.scale(
                scale: scale,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF6B6B), Color(0xFFEE5A6F)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF6B6B).withValues(alpha: 0.5),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  constraints: const BoxConstraints(
                      minWidth: 22, minHeight: 18),
                  child: Center(
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        shadows: [
                          Shadow(
                            color: Colors.black26,
                            offset: Offset(0, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  late Future<UserModel> _currentUserFuture;

  final AppSettingsService _appSettings = AppSettingsService();
  bool _clubEnabled = true;
  StreamSubscription<bool>? _clubSub;

  @override
  void initState() {
    super.initState();
    pageController = PageController(initialPage: _tabIndex);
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

    // Icon builders that depend on current unread count
    List<Widget> buildActiveIcons(int unreadCount) =>
        [
          _iconWithBadge(
            Center(
              child: Icon(
                Icons.chat_outlined,
                color: Colors.white,
                size: 28,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    offset: const Offset(0, 2),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
            unreadCount,
            active: true,
          ),
          const Icon(Icons.person_pin, color: Colors.white),
          const Icon(Icons.home, color: Colors.white),
          const Icon(Icons.list, color: Colors.white),
          const Icon(Icons.notifications, color: Colors.white),
          if (showClub) ...[
            const Icon(Icons.sports_esports, color: Colors.white),
          ]
        ];

    List<Widget> buildInactiveIcons(int unreadCount) =>
        [
          _iconWithBadge(
            Center(
              child: Icon(
                Icons.chat_outlined,
                color: teal900,
                size: 26,
              ),
            ),
            unreadCount,
            active: false,
          ),
          const Icon(Icons.person_pin, color: teal900),
          const Icon(Icons.home, color: teal900),
          const Icon(Icons.list, color: teal900),
          const Icon(Icons.notifications, color: teal900),
          if (showClub) ...[
            const Icon(Icons.sports_esports, color: teal900),
          ]
        ];

    return ThemedScaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: StreamBuilder<int>(
            stream: unreadStream,
            initialData: 0,
            builder: (context, snapshot) {
              final unread = snapshot.data ?? 0;
              return CircleNavBar(
                height: MediaQuery
                    .of(context)
                    .size
                    .height * 0.06,
                circleWidth: MediaQuery
                    .of(context)
                    .size
                    .height * 0.06,
                shadowColor: Colors.black54,
                circleColor: teal500,
                activeIndex: tabIndex < (showClub ? 6 : 5) ? tabIndex : 2,
                activeIcons: buildActiveIcons(unread),
                inactiveIcons: buildInactiveIcons(unread),
                onTap: (index) {
                  tabIndex = index;
                  pageController.jumpToPage(tabIndex);
                },
                color: teal100,
                cornerRadius: const BorderRadius.only(
                  topLeft: Radius.circular(5),
                  topRight: Radius.circular(5),
                ),
                elevation: 10,
              );
            },
          ),
        ),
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

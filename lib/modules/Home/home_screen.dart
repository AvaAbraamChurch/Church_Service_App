import 'package:church/core/blocs/home/home_cubit.dart';
import 'package:church/core/blocs/home/home_states.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Curriculum/child_lessons_screen.dart';
import 'package:church/modules/Curriculum/weekly_lessons_screen.dart';
import 'package:church/modules/Home/Bible/bible_home_screen.dart';
import 'package:church/modules/Home/Hymns/hymns_screen.dart';
import 'package:church/shared/widgets.dart';
import 'package:conditional_builder_null_safety/conditional_builder_null_safety.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/repositories/auth_repository.dart';
import '../../core/styles/app_dimens.dart';
import '../../core/styles/colors.dart';
import '../../core/utils/session_checker.dart';
import '../../shared/avatar_display_widget.dart';
import '../../shared/brand_widgets.dart';
import 'endrawer.dart';

class HomeScreen extends StatefulWidget {
  final String userId; // Replace with actual user ID
  const HomeScreen({super.key, required this.userId});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// A single church activity, presented as a tappable card.
  ///
  /// [color] anchors the card in the palette; gold ([AppColors.accent]) is
  /// reserved for the one flagship activity. [comingSoon] mutes the card and
  /// shows a "قريباً" badge so a child can tell at a glance what's live.
  Widget _buildActivityButton({
    required String title,
    required String subtitle,
    IconData? icon,
    String? svgAsset,
    required Color color,
    bool comingSoon = false,
    VoidCallback? onTap,
  }) {
    final Color base = comingSoon ? AppColors.surfaceMuted : color;

    return Container(
      margin: AppSpacing.listGap,
      decoration: BoxDecoration(
        borderRadius: AppRadius.card,
        gradient: LinearGradient(
          colors: [base, base.withValues(alpha: 0.82)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: comingSoon ? AppElevation.soft : AppElevation.glow(base),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.card,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Row(
              children: [
                // Icon medallion
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.30),
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: svgAsset != null
                      ? SvgPicture.asset(
                          svgAsset,
                          colorFilter: const ColorFilter.mode(
                            Colors.white,
                            BlendMode.srcIn,
                          ),
                          fit: BoxFit.contain,
                        )
                      : Icon(icon ?? Icons.star, color: Colors.white, size: 32),
                ),
                const SizedBox(width: AppSpacing.lg),
                // Text content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                          if (comingSoon) ...[
                            const SizedBox(width: AppSpacing.sm),
                            _comingSoonBadge(),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time,
                            color: Colors.white.withValues(alpha: 0.9),
                            size: 15,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Text(
                              subtitle,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Affordance chevron (RTL-aware)
                Icon(
                  Icons.chevron_left,
                  color: Colors.white.withValues(alpha: 0.85),
                  size: 26,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _comingSoonBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
      ),
      child: const Text(
        'قريباً',
        style: TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  final AuthRepository _authRepository = AuthRepository();
  late SessionChecker _sessionChecker;

  late final HomeCubit cubit;
  late final UserModel currentUser;
  late final Stream userStream;

  /// Called when app resumes from background
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Check session when user returns to app
      _checkSession();
    }
  }

  /// Check if session is valid
  Future<void> _checkSession() async {
    final isValid = await _sessionChecker.checkAndHandleSession(context);
    if (!isValid) {
      // Session expired, user will be redirected to login
      return;
    }

    // Optional: Show warning if session expiring within 24 hours
    _sessionChecker.checkAndWarnIfExpiringSoon(
      context,
      warningThreshold: const Duration(hours: 24),
    );
  }

  @override
  void initState() {
    super.initState();

    _sessionChecker = SessionChecker(_authRepository);
    WidgetsBinding.instance.addObserver(this);

    // Check session on screen load
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkSession();
    });
    cubit = HomeCubit();
    // currentUser = cubit.currentUser!;
    userStream = cubit.getUserById(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: cubit,
      child: BlocConsumer<HomeCubit, HomeState>(
        builder: (BuildContext context, state) {
          final cubit = HomeCubit.get(context);
          return StreamBuilder(
            stream: userStream,
            builder: (context, snapshot) {
              return Scaffold(
                endDrawer: cubit.currentUser != null
                    ? drawer(context, cubit.currentUser!)
                    : null,
                backgroundColor: Colors.transparent,
                body: ConditionalBuilder(
                  condition: cubit.currentUser != null,
                  builder: (BuildContext context) {
                    return SizedBox(
                      width: MediaQuery.of(context).size.width,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: MediaQuery.of(context).padding.top),
                          _buildHeader(context, cubit.currentUser!),
                          _buildWelcome(cubit.currentUser!),
                          const SizedBox(height: AppSpacing.xl),
                          Expanded(
                            child: Container(
                              width: MediaQuery.of(context).size.width,
                              decoration: const BoxDecoration(
                                color: AppColors.surfacePanel,
                                borderRadius: AppRadius.sheet,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.xl,
                                  AppSpacing.xxl,
                                  AppSpacing.xl,
                                  0,
                                ),
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _sectionTitle('أنشطة الكنيسة'),
                                      const SizedBox(height: AppSpacing.lg),
                                      // Flagship — routes to the real
                                      // curriculum experience. The one card
                                      // that earns the gold accent.
                                      _buildActivityButton(
                                        title: 'مدارس الأحد',
                                        subtitle: 'الجمعة - الساعة ١٠:٣٠ص',
                                        svgAsset:
                                            'assets/svg/sunday school.svg',
                                        color: AppColors.accent,
                                        onTap: () {
                                          final u = cubit.currentUser;
                                          if (u == null) return;
                                          final code = u.userType.code;
                                          final isStaff =
                                              code == UserType.priest.code ||
                                              code ==
                                                  UserType.superServant.code ||
                                              code == UserType.servant.code;
                                          if (isStaff) {
                                            navigateTo(
                                              context,
                                              WeeklyLessonsScreen(user: u),
                                            );
                                          } else {
                                            navigateTo(
                                              context,
                                              ChildLessonsScreen(user: u),
                                            );
                                          }
                                        },
                                      ),
                                      // Live feature.
                                      _buildActivityButton(
                                        title: 'مدرسة الالحان',
                                        subtitle: 'الخميس - الساعة ٧:٠٠م',
                                        svgAsset: 'assets/svg/4mamsa.svg',
                                        color: AppColors.primary,
                                        onTap: () {
                                          navigateTo(context, HymnsScreen());
                                        },
                                      ),
                                      // Live — offline Arabic Bible (St-Takla
                                      // Van Dyck) with reader + advanced search.
                                      _buildActivityButton(
                                        title: 'الكتاب المقدس',
                                        subtitle:
                                            'الخميس - الساعة ٦م - اقرأ وابحث بالكلمة أو بالشاهد',
                                        icon: Icons.menu_book_rounded,
                                        color: AppColors.primary,
                                        onTap: () {
                                          navigateTo(
                                            context,
                                            BibleHomeScreen(
                                              user: cubit.currentUser,
                                            ),
                                          );
                                        },
                                      ),
                                      _buildActivityButton(
                                        title: 'القداس',
                                        subtitle: 'الجمعة - الساعة ٧:٣٠ص',
                                        svgAsset: 'assets/svg/church.svg',
                                        color: AppColors.primary,
                                        comingSoon: true,
                                        onTap: () {
                                          showComingSoonPopup(
                                            context,
                                            title: 'القداس الإلهي',
                                            icon: Icons.church_rounded,
                                          );
                                        },
                                      ),
                                      const SizedBox(height: AppSpacing.xl),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  fallback: (BuildContext context) => _buildLoading(),
                ),
              );
            },
          );
        },
        listener: (BuildContext context, state) {},
      ),
    );
  }

  Widget _buildHeader(BuildContext context, UserModel user) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        0,
      ),
      child: Row(
        children: [
          Text(
            user.serviceType.displayName,
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          AvatarDisplayWidget(
            user: user,
            imageUrl: user.profileImageUrl,
            name: user.fullName,
            size: 56,
            showBorder: true,
            borderColor: AppColors.accent,
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            onPressed: () {
              Scaffold.of(context).openEndDrawer();
            },
            icon: const Icon(Icons.menu, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcome(UserModel user) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'مرحبا بك',
            style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: 16),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            user.username,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              height: 1.2,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _classChip('${user.userType.label}: ${user.userClass}'),
        ],
      ),
    );
  }

  Widget _classChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.16),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.accent,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    // Shared ✛ gold section header, tuned for the light activities panel.
    return SectionHeader(
      title,
      color: AppColors.textOnLight,
      ruleColor: AppColors.accentDark,
    );
  }

  Widget _buildLoading() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: teal100,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: teal300.withValues(alpha: 0.3),
                  blurRadius: 20,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: const Center(
              child: SizedBox(
                width: 50,
                height: 50,
                child: CircularProgressIndicator(
                  color: teal500,
                  strokeWidth: 4,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxxl),
          const Text(
            'جاري التحميل...',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: teal900,
              fontFamily: 'Alexandria',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'يرجى الانتظار',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
              fontFamily: 'Alexandria',
            ),
          ),
        ],
      ),
    );
  }
}

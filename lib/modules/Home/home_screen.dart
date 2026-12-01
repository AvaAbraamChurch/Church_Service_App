import 'package:church/core/blocs/home/home_cubit.dart';
import 'package:church/core/blocs/home/home_states.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:conditional_builder_null_safety/conditional_builder_null_safety.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/repositories/auth_repository.dart';
import '../../core/styles/app_dimens.dart';
import '../../core/styles/colors.dart';
import '../../core/utils/session_checker.dart';
import 'endrawer.dart';
import 'home_dashboard.dart';

class HomeScreen extends StatefulWidget {
  final String userId; // Replace with actual user ID
  const HomeScreen({super.key, required this.userId});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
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
    if (!mounted) return;
    final isValid = await _sessionChecker.checkAndHandleSession(context);
    if (!mounted) return;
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
  void dispose() {
    // Without this a closed HomeScreen still got «app resumed» and used its
    // dead context (crash after logout / account switch).
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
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
                drawer: cubit.currentUser != null
                    ? drawer(context, cubit.currentUser!)
                    : null,
                backgroundColor: Colors.transparent,
                body: ConditionalBuilder(
                  condition: cubit.currentUser != null,
                  builder: (BuildContext context) {
                    return Builder(
                      builder: (ctx) => HomeDashboard(
                        user: cubit.currentUser!,
                        onMenu: () => Scaffold.of(ctx).openDrawer(),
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

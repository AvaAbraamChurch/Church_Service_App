import 'package:church/core/models/user/user_model.dart';
import 'package:flutter/foundation.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'home_states.dart';

class HomeCubit extends Cubit<HomeState> {
  final UsersRepository _usersRepository;

  HomeCubit({UsersRepository? usersRepository})
      : _usersRepository = usersRepository ?? UsersRepository(),
        super(HomeInitialState());

  static HomeCubit get(context) => BlocProvider.of(context);

  UserModel ? currentUser;

  // Fetch user data as stream
  Stream<UserModel?> getUserById(String userId) {
    emit(getUserLoadingState());
    return _usersRepository.getUserByIdStream(userId).map((user) {
      if (user != null) {
        currentUser = user;
        emit(getUserSuccessState());
      }
      return user;
    }).handleError((e) {
      emit(getUserErrorState(e.toString()));
      debugPrint(e.toString());
    });
  }

}
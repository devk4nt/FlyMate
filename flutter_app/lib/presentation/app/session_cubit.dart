import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/user.dart';

/// 로그인한 사용자. MaterialApp 위에 두어 모든 라우트에서 읽을 수 있다.
class SessionCubit extends Cubit<User?> {
  SessionCubit([super.initialState]);

  void update(User? user) => emit(user);
}

extension SessionContext on BuildContext {
  /// 현재 사용자 ID. 로그아웃 직후 화면이 사라지는 동안에는 빈 문자열이다.
  String get currentUserId => read<SessionCubit>().state?.id ?? '';
}

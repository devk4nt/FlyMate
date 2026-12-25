import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_error.dart';
import '../design_system/design_system.dart';
import '../services/analytics.dart';

/// Bloc이 화면에 한 번만 보여줄 안내.
///
/// 같은 문구를 연달아 보내도 다시 표시되도록 값이 아닌 인스턴스로 비교한다.
class UserMessage {
  const UserMessage(this.text, this.type);

  UserMessage.success(this.text) : type = ToastType.success;
  UserMessage.info(this.text) : type = ToastType.info;
  UserMessage.error(AppError error)
    : text = error.message,
      type = ToastType.error;

  final String text;
  final ToastType type;
}

/// 상태의 [UserMessage]가 바뀔 때마다 토스트를 띄운다.
class MessageListener<B extends StateStreamable<S>, S> extends StatelessWidget {
  const MessageListener({
    super.key,
    required this.selector,
    required this.child,
  });

  final UserMessage? Function(S state) selector;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlocListener<B, S>(
    listenWhen: (previous, current) =>
        !identical(selector(previous), selector(current)) &&
        selector(current) != null,
    listener: (context, state) {
      final message = selector(state)!;
      showToast(context, message.text, type: message.type);
    },
    child: child,
  );
}

/// 화면 진입을 `screen_view`로 기록한다.
class TrackedScreen extends StatefulWidget {
  const TrackedScreen({super.key, required this.name, required this.child});

  final String name;
  final Widget child;

  @override
  State<TrackedScreen> createState() => _TrackedScreenState();
}

class _TrackedScreenState extends State<TrackedScreen> {
  @override
  void initState() {
    super.initState();
    context.read<Analytics>().trackScreen(widget.name);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

extension BlocRefresh<Event> on Bloc<Event, Object?> {
  /// 당겨서 새로고침용: 이벤트 처리가 끝날 때 완료되는 Future를 반환한다.
  ///
  /// 결과가 이전과 같으면 Bloc은 상태를 내보내지 않으므로 `stream`으로는 완료를 알 수 없다.
  Future<void> refresh(Event Function(Completer<void> done) event) {
    final done = Completer<void>();
    add(event(done));
    return done.future;
  }
}

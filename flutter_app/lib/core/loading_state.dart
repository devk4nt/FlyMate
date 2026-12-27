import 'package:equatable/equatable.dart';

import 'app_constants.dart';
import 'app_error.dart';

/// 비동기 데이터 로딩 상태. View에서 `switch`로 빠짐없이 분기한다.
sealed class LoadingState<T> extends Equatable {
  const LoadingState();

  T? get valueOrNull => switch (this) {
    Loaded<T>(:final value) => value,
    _ => null,
  };

  bool get isLoading => this is Loading<T>;

  @override
  List<Object?> get props => const [];
}

final class Idle<T> extends LoadingState<T> {
  const Idle();
}

final class Loading<T> extends LoadingState<T> {
  const Loading();
}

final class Loaded<T> extends LoadingState<T> {
  const Loaded(this.value);
  final T value;

  @override
  List<Object?> get props => [value];
}

final class Failed<T> extends LoadingState<T> {
  const Failed(this.error);
  final AppError error;

  @override
  List<Object?> get props => [error];
}

/// 커서 기반 페이지네이션 상태.
final class PaginatedState<T> extends Equatable {
  const PaginatedState({
    this.items = const [],
    this.cursor,
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  /// 첫 페이지 결과로 새 상태를 만든다.
  factory PaginatedState.first(List<T> items, DateTime Function(T) createdAt) =>
      PaginatedState<T>(
        items: items,
        cursor: items.isEmpty ? null : createdAt(items.last),
        hasMore: items.length >= AppConstants.defaultPageSize,
      );

  final List<T> items;
  final DateTime? cursor;
  final bool hasMore;
  final bool isLoadingMore;

  bool get canLoadMore => hasMore && !isLoadingMore;

  PaginatedState<T> appending(List<T> page, DateTime Function(T) createdAt) =>
      PaginatedState<T>(
        items: [...items, ...page],
        cursor: page.isEmpty ? cursor : createdAt(page.last),
        hasMore: page.length >= AppConstants.defaultPageSize,
      );

  PaginatedState<T> copyWith({List<T>? items, bool? isLoadingMore}) =>
      PaginatedState<T>(
        items: items ?? this.items,
        cursor: cursor,
        hasMore: hasMore,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      );

  @override
  List<Object?> get props => [items, cursor, hasMore, isLoadingMore];
}

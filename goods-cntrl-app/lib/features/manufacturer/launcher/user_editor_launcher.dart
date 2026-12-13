import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models/user_profile.dart';

class UserEditorArgs extends Equatable {
  const UserEditorArgs({required this.profile});

  final UserProfile profile;

  @override
  List<Object?> get props => [profile];
}

class UserEditorResult extends Equatable {
  const UserEditorResult({required this.updated});

  final bool updated;

  @override
  List<Object?> get props => [updated];
}

class UserEditorLauncher {
  static const routePath = '/manufacturer/user-editor';

  Future<UserEditorResult?> launch(BuildContext context, UserEditorArgs args) {
    return context.push<UserEditorResult>(routePath, extra: args);
  }
}

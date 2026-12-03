enum AppFilter { all, user, system }

extension AppFilterLabel on AppFilter {
  String get label {
    switch (this) {
      case AppFilter.all:
        return '全部';
      case AppFilter.user:
        return '用户应用';
      case AppFilter.system:
        return '系统应用';
    }
  }
}

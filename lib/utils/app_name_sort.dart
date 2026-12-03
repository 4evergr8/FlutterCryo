import 'package:lpinyin/lpinyin.dart';

import '../models/app_info.dart';

/// Builds the sort key for an app name. Chinese characters are converted to
/// toneless pinyin so names starting with letters and names starting with
/// Chinese characters interleave in one ordering instead of splitting into
/// two blocks.
String appNameSortKey(String name) => PinyinHelper.getPinyinE(
      name,
      separator: '',
      defPinyin: '#',
      format: PinyinFormat.WITHOUT_TONE,
    ).toLowerCase();

int compareByAppName(AppInfo a, AppInfo b) => appNameSortKey(a.appName).compareTo(appNameSortKey(b.appName));

import 'dart:io';

/// Where the app keeps its maps and its exports, without a plugin:
/// - Windows: `%APPDATA%\LifeFlow Mindmap\maps` and `Documents\Mind maps`;
/// - Android: the app's private `files` folder (beside its cache folder,
///   which `Directory.systemTemp` is on Android);
/// - elsewhere: the home folder.
({Directory maps, Directory exports}) appDirs() {
  final sep = Platform.pathSeparator;
  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    final home = Platform.environment['USERPROFILE'] ?? appData;
    return (maps: Directory('$appData${sep}LifeFlow Mindmap${sep}maps'), exports: Directory('$home${sep}Documents${sep}Mind maps'));
  }
  if (Platform.isAndroid) {
    final appDir = Directory.systemTemp.parent.path; // /data/user/0/<package>
    return (maps: Directory('$appDir${sep}files${sep}maps'), exports: Directory('$appDir${sep}files${sep}exports'));
  }
  final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
  return (maps: Directory('$home$sep.mindmap${sep}maps'), exports: Directory('$home${sep}Mind maps'));
}

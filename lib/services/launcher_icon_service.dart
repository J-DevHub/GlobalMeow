/// Launcher icon toggling was removed to avoid Android security scanners
/// flagging dual activity-alias + setComponentEnabledSetting as suspicious.
/// The in-app golden streak medal badge remains active.
class LauncherIconService {
  static Future<void> syncGoldIcon(bool hasMedal) async {}
}

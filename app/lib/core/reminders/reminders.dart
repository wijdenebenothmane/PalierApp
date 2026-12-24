import '../api.dart';
import '../models.dart';
import 'reminders_io.dart' if (dart.library.js_interop) 'reminders_web.dart' as platform;

enum ReminderState {
  /// Allowed and set up on this device.
  on,
  off,
  /// Refused in the system or browser settings: only the user can undo it there.
  blocked,
  /// This device or server cannot do it.
  unavailable,
  /// iPhone browser: works once the app is on the Home Screen.
  needsInstall,
}

/// "Time to go heavier" on this device.
/// Phone app: scheduled locally from the board, no server involved. Web app: Web Push sent by the server.
abstract class Reminders {
  factory Reminders(ApiClient api) => platform.create(api);

  Future<ReminderState> state();
  Future<ReminderState> enable();
  Future<void> disable();

  /// Brings scheduled notifications in line with the latest data.
  Future<void> sync(Board board, User user);
  Future<void> clear();

  /// Path to open when a notification is tapped.
  void Function(String path)? onOpen;
}

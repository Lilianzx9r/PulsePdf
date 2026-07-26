/// Tracks whether the currently open document has unsaved changes, so that
/// the app can prompt for confirmation before the OS is allowed to fully
/// close the application (e.g. clicking the window's ✕ button on Windows,
/// Alt+F4, or Cmd+Q on macOS) — in addition to the per-document confirmation
/// already shown when leaving the editor screen via [PopScope].
///
/// [ViewerScreen] registers/updates its dirty state on every build and
/// clears it in [dispose]. [PulsePdfApp] consults [confirmExit] from an
/// [AppLifecycleListener.onExitRequested] callback.
class AppExitService {
  AppExitService._();
  static final instance = AppExitService._();

  bool _hasUnsavedChanges = false;
  Future<bool> Function()? _onConfirmExit;

  /// Called by the currently open editor screen on every rebuild.
  /// [onConfirmExit] must resolve to `true` if it's fine to proceed with
  /// closing the app (changes saved or explicitly discarded by the user),
  /// or `false` to cancel the exit and keep the app open.
  void registerUnsavedState(
    bool hasUnsavedChanges,
    Future<bool> Function() onConfirmExit,
  ) {
    _hasUnsavedChanges = hasUnsavedChanges;
    _onConfirmExit = hasUnsavedChanges ? onConfirmExit : null;
  }

  /// Called when the editor screen is disposed (document closed/saved).
  void clear() {
    _hasUnsavedChanges = false;
    _onConfirmExit = null;
  }

  bool get hasUnsavedChanges => _hasUnsavedChanges;

  /// Returns true if the app may proceed with exiting.
  Future<bool> confirmExit() async {
    if (!_hasUnsavedChanges || _onConfirmExit == null) return true;
    return _onConfirmExit!();
  }
}

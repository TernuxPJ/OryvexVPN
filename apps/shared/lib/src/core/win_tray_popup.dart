import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

typedef _ShowTrayNative = Int32 Function(
  Pointer<Utf16> spec,
  Pointer<Utf16> outAction,
  Int32 outCapacity,
);
typedef _ShowTrayDart = int Function(
  Pointer<Utf16> spec,
  Pointer<Utf16> outAction,
  int outCapacity,
);

typedef _CloseTrayNative = Void Function();
typedef _CloseTrayDart = void Function();

String? _showCustomWindowsTrayPopupSync(String specPayload) {
  try {
    final exe = DynamicLibrary.executable();
    final fn = exe.lookupFunction<_ShowTrayNative, _ShowTrayDart>('OryvexShowTrayMenu');
    final specPtr = specPayload.toNativeUtf16();
    const cap = 256;
    final outBuf = calloc<Uint16>(cap).cast<Utf16>();
    try {
      final res = fn(specPtr, outBuf, cap);
      if (res == 1) {
        return outBuf.toDartString();
      }
      return '';
    } finally {
      calloc.free(specPtr);
      calloc.free(outBuf);
    }
  } catch (_) {
    return null;
  }
}

/// Closes any currently open native Windows tray popup without blocking the UI thread.
void closeCustomWindowsTrayPopup() {
  if (!Platform.isWindows) return;
  try {
    final exe = DynamicLibrary.executable();
    final fn = exe.lookupFunction<_CloseTrayNative, _CloseTrayDart>('OryvexCloseTrayMenu');
    fn();
  } catch (_) {
    // Ignore when native export is unavailable.
  }
}

/// Invokes the native custom-designed OryvexVPN Windows tray popup exported
/// from OryvexVPN.exe (`tray_popup.h`) on a dedicated background OS thread via
/// [Isolate.run] so its Win32 message loop NEVER blocks or deadlocks Flutter's
/// main UI thread.
/// Returns the selected action string (e.g. `toggle`, `sysproxy`, `route:astral`,
/// `xray:<id>`, `copy_proxy`, `updates`, `show`, `quit`), `''` if dismissed,
/// or `null` if the native export is unavailable (so caller can fall back).
Future<String?> showCustomWindowsTrayPopup(String specPayload) async {
  if (!Platform.isWindows) return null;
  try {
    return await Isolate.run(() => _showCustomWindowsTrayPopupSync(specPayload));
  } catch (_) {
    return null;
  }
}

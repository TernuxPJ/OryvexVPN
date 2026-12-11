import 'dart:ffi';
import 'dart:io';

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

/// Invokes the native custom-designed OryvexVPN Windows tray popup exported
/// from OryvexVPN.exe (`tray_popup.h`).
/// Returns the selected action string (e.g. `toggle`, `sysproxy`, `route:astral`,
/// `xray:<id>`, `copy_proxy`, `updates`, `show`, `quit`), `''` if dismissed,
/// or `null` if the native export is unavailable (so caller can fall back).
String? showCustomWindowsTrayPopup(String specPayload) {
  if (!Platform.isWindows) return null;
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

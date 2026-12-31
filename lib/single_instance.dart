import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

DynamicLibrary? _kernel;

/// Returns false when another Beta Two process already holds the named mutex.
bool claimSingleInstance() {
  if (!Platform.isWindows) return true;
  _kernel ??= DynamicLibrary.open('kernel32.dll');
  final createMutex = _kernel!.lookupFunction<
      IntPtr Function(Pointer<Void>, Int32, Pointer<Utf16>),
      int Function(Pointer<Void>, int, Pointer<Utf16>)>('CreateMutexW');
  final getLastError = _kernel!.lookupFunction<Uint32 Function(), int Function()>('GetLastError');
  final name = 'Local\\BetaTwoSingleInstance'.toNativeUtf16();
  try {
    final handle = createMutex(nullptr, 1, name);
    if (handle == 0) return false;
    if (getLastError() == 183) {
      return false;
    }
    return true;
  } finally {
    malloc.free(name);
  }
}

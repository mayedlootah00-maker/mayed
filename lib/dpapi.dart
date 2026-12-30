import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;

  external Pointer<Uint8> pbData;
}

/// Protects bytes with Windows DPAPI for the current user. Other platforms return null.
Uint8List? dpapiProtect(Uint8List plain) {
  if (!Platform.isWindows) return null;
  return _crypt(plain, protect: true);
}

Uint8List? dpapiUnprotect(Uint8List packed) {
  if (!Platform.isWindows) return null;
  return _crypt(packed, protect: false);
}

Uint8List _crypt(Uint8List input, {required bool protect}) {
  final crypt32 = DynamicLibrary.open('crypt32.dll');
  final kernel32 = DynamicLibrary.open('kernel32.dll');
  final crypt = crypt32.lookupFunction<
      Int32 Function(
        Pointer<_DataBlob>,
        Pointer<Utf16>,
        Pointer<_DataBlob>,
        Pointer<Void>,
        Pointer<Void>,
        Uint32,
        Pointer<_DataBlob>,
      ),
      int Function(
        Pointer<_DataBlob>,
        Pointer<Utf16>,
        Pointer<_DataBlob>,
        Pointer<Void>,
        Pointer<Void>,
        int,
        Pointer<_DataBlob>,
      )>(protect ? 'CryptProtectData' : 'CryptUnprotectData');
  final localFree = kernel32.lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('LocalFree');

  final inBlob = calloc<_DataBlob>();
  final outBlob = calloc<_DataBlob>();
  final inBytes = calloc<Uint8>(input.length);
  try {
    inBytes.asTypedList(input.length).setAll(0, input);
    inBlob.ref.cbData = input.length;
    inBlob.ref.pbData = inBytes;
    final ok = crypt(inBlob, nullptr, nullptr, nullptr, nullptr, 0x1, outBlob);
    if (ok == 0 || outBlob.ref.pbData == nullptr) {
      throw StateError('Windows could not protect the local vault key.');
    }
    final out = Uint8List.fromList(outBlob.ref.pbData.asTypedList(outBlob.ref.cbData));
    localFree(outBlob.ref.pbData.cast());
    return out;
  } finally {
    calloc.free(inBytes);
    calloc.free(inBlob);
    calloc.free(outBlob);
  }
}

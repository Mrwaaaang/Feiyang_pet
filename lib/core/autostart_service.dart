import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// 开机自启：直接通过 Win32 API 读写 HKCU Run 注册表项，不申请管理员权限且无子进程黑框。
abstract final class AutostartService {
  static const _subKey = r'Software\Microsoft\Windows\CurrentVersion\Run';
  static const _name = 'FeiyangPet';

  @visibleForTesting
  static String normalizeCommandPath(String rawValue) {
    var s = rawValue.trim();
    if (s.startsWith('"') && s.endsWith('"') && s.length >= 2) {
      s = s.substring(1, s.length - 1).trim();
    }
    return s.replaceAll('/', r'\').toLowerCase();
  }

  @visibleForTesting
  static bool matchesExecutablePath(
    String? registeredValue,
    String currentExecutable,
  ) {
    if (registeredValue == null || registeredValue.trim().isEmpty) {
      return false;
    }
    return normalizeCommandPath(registeredValue) ==
        normalizeCommandPath(currentExecutable);
  }

  static String? _readRegisteredValue() {
    final phKey = calloc<HKEY>();
    final subKeyPtr = _subKey.toNativeUtf16();
    final valueNamePtr = _name.toNativeUtf16();
    final typePtr = calloc<DWORD>();
    final sizePtr = calloc<DWORD>();
    try {
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKeyPtr, 0, KEY_READ, phKey) !=
          ERROR_SUCCESS) {
        return null;
      }
      try {
        final querySize = RegQueryValueEx(
          phKey.value,
          valueNamePtr,
          nullptr,
          typePtr,
          nullptr,
          sizePtr,
        );
        if (querySize != ERROR_SUCCESS || sizePtr.value <= 0) {
          return null;
        }
        final buf = calloc<Uint8>(sizePtr.value);
        try {
          if (RegQueryValueEx(
                phKey.value,
                valueNamePtr,
                nullptr,
                typePtr,
                buf,
                sizePtr,
              ) !=
              ERROR_SUCCESS) {
            return null;
          }
          if (typePtr.value != REG_SZ && typePtr.value != REG_EXPAND_SZ) {
            return null;
          }
          return buf.cast<Utf16>().toDartString();
        } finally {
          calloc.free(buf);
        }
      } finally {
        RegCloseKey(phKey.value);
      }
    } finally {
      calloc.free(sizePtr);
      calloc.free(typePtr);
      calloc.free(valueNamePtr);
      calloc.free(subKeyPtr);
      calloc.free(phKey);
    }
  }

  static Future<bool> isEnabled() async {
    if (!Platform.isWindows) return false;
    final registered = _readRegisteredValue();
    return matchesExecutablePath(registered, Platform.resolvedExecutable);
  }

  static Future<void> setEnabled(bool enable) async {
    if (!Platform.isWindows) return;
    final phKey = calloc<HKEY>();
    final subKeyPtr = _subKey.toNativeUtf16();
    final valueNamePtr = _name.toNativeUtf16();
    try {
      if (RegOpenKeyEx(
            HKEY_CURRENT_USER,
            subKeyPtr,
            0,
            KEY_SET_VALUE,
            phKey,
          ) !=
          ERROR_SUCCESS) {
        return;
      }
      try {
        if (enable) {
          final command = '"${Platform.resolvedExecutable}"';
          final dataPtr = command.toNativeUtf16();
          final byteLen = (command.length + 1) * 2;
          try {
            RegSetValueEx(
              phKey.value,
              valueNamePtr,
              0,
              REG_SZ,
              dataPtr.cast<Uint8>(),
              byteLen,
            );
          } finally {
            calloc.free(dataPtr);
          }
        } else {
          RegDeleteValue(phKey.value, valueNamePtr);
        }
      } finally {
        RegCloseKey(phKey.value);
      }
    } finally {
      calloc.free(valueNamePtr);
      calloc.free(subKeyPtr);
      calloc.free(phKey);
    }
  }
}

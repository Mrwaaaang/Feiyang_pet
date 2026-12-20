import 'package:feiyang_pet/core/autostart_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AutostartService path verification', () {
    test('normalizes quotes, slashes, and case', () {
      expect(
        AutostartService.normalizeCommandPath(
          r' "C:/Apps/FeiyangPet/feiyang_pet.exe" ',
        ),
        r'c:\apps\feiyangpet\feiyang_pet.exe',
      );
    });

    test('matches same executable path regardless of quotes or case', () {
      expect(
        AutostartService.matchesExecutablePath(
          r'"D:\Tools\FEIYANG_PET.EXE"',
          r'd:\tools\feiyang_pet.exe',
        ),
        isTrue,
      );
    });

    test('rejects moved portable folder or empty values', () {
      expect(
        AutostartService.matchesExecutablePath(
          r'"C:\OldDir\feiyang_pet.exe"',
          r'C:\NewDir\feiyang_pet.exe',
        ),
        isFalse,
      );
      expect(
        AutostartService.matchesExecutablePath(null, r'C:\a\feiyang_pet.exe'),
        isFalse,
      );
      expect(
        AutostartService.matchesExecutablePath('   ', r'C:\a\feiyang_pet.exe'),
        isFalse,
      );
    });
  });
}

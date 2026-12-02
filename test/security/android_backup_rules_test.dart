import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _domains = {
  'root',
  'file',
  'database',
  'sharedpref',
  'external',
  'device_root',
  'device_file',
  'device_database',
  'device_sharedpref',
};

XmlDocument _resource(String ref) {
  expect(ref, startsWith('@xml/'));
  return XmlDocument.parse(
    File(
      'android/app/src/main/res/xml/${ref.substring(5)}.xml',
    ).readAsStringSync(),
  );
}

void _excludesPrivateStorage(XmlElement section) {
  final excluded = {
    for (final item in section.findElements('exclude'))
      if (item.getAttribute('path') == '.') item.getAttribute('domain'),
  };
  expect(excluded, containsAll(_domains));
}

void main() {
  test(
    'Android backup policy excludes session and offline storage in every transfer mode',
    () {
      final manifest = XmlDocument.parse(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      );
      final app = manifest.rootElement.getElement('application')!;
      expect(app.getAttribute('android:allowBackup'), 'false');
      final legacy = _resource(app.getAttribute('android:fullBackupContent')!);
      expect(legacy.rootElement.name.local, 'full-backup-content');
      _excludesPrivateStorage(legacy.rootElement);
      final modern = _resource(
        app.getAttribute('android:dataExtractionRules')!,
      );
      expect(modern.rootElement.name.local, 'data-extraction-rules');
      for (final mode in ['cloud-backup', 'device-transfer']) {
        _excludesPrivateStorage(modern.rootElement.getElement(mode)!);
      }
    },
  );
}

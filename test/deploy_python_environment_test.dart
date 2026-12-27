import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/server/models/deploy_python_config.dart';

void main() {
  test('project venv takes priority over a legacy configured interpreter', () {
    final root = Directory.systemTemp.createTempSync('oas deploy ');
    addTearDown(() => root.deleteSync(recursive: true));
    final python = File('${root.path}\\.venv\\Scripts\\python.exe');
    python.parent.createSync(recursive: true);
    python.writeAsStringSync('');
    const config = DeployPythonConfig(pythonExecutable: 'X:\\old\\python.exe');
    expect(config.getPythonPath(root.path), python.path);
    python.deleteSync();
    expect(config.getPythonPath(root.path), 'X:\\old\\python.exe');
  });
}

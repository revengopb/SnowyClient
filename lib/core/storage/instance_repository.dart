import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/launcher_instance.dart';

/// Persists launcher profiles in the app's private support directory.
class InstanceRepository {
  static const _fileName = 'instances.json';

  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return File('${directory.path}/$_fileName');
  }

  Future<List<LauncherInstance>> loadAll() async {
    final file = await _file();
    if (!await file.exists()) return [];
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! List) {
      throw const FormatException('Invalid instances database.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(LauncherInstance.fromJson)
        .toList();
  }

  Future<void> saveAll(List<LauncherInstance> instances) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode(instances.map((item) => item.toJson()).toList()),
      flush: true,
    );
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }

  Future<void> upsert(LauncherInstance instance) async {
    final items = await loadAll();
    final index = items.indexWhere((item) => item.id == instance.id);
    if (index == -1) {
      items.add(instance);
    } else {
      items[index] = instance;
    }
    await saveAll(items);
  }

  Future<void> delete(String id) async {
    final items = await loadAll();
    items.removeWhere((item) => item.id == id);
    await saveAll(items);
  }
}

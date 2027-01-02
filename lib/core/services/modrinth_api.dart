import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Small typed client for the public Modrinth API.
class ModrinthApi {
  ModrinthApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _baseUrl = 'https://api.modrinth.com/v2';
  static const _headers = {
    'User-Agent': 'FlashLauncher/0.1.0 (https://github.com/revengopb/FlashLauncher)',
  };

  Future<List<Map<String, dynamic>>> searchModpacks(
    String query, {
    int limit = 20,
  }) async {
    final uri = Uri.parse('$_baseUrl/search').replace(queryParameters: {
      'query': query,
      'limit': '$limit',
      'facets': jsonEncode([['project_type:modpack']]),
    });
    final response = await _client.get(uri, headers: _headers);
    if (response.statusCode != 200) {
      throw HttpException('Modrinth search failed: ${response.statusCode}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['hits'] as List)
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<List<Map<String, dynamic>>> getProjectVersions(String projectId) async {
    final uri = Uri.parse('$_baseUrl/project/${Uri.encodeComponent(projectId)}/version');
    final response = await _client.get(uri, headers: _headers);
    if (response.statusCode != 200) {
      throw HttpException('Could not load project versions: ${response.statusCode}');
    }
    return (jsonDecode(response.body) as List)
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  void dispose() => _client.close();
}

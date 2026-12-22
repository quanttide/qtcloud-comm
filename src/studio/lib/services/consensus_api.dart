import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/consensus.dart';
import '../models/memo.dart';

class ConsensusApiClient {
  ConsensusApiClient({String? endpoint, this.token, http.Client? client})
    : endpoint = endpoint ?? defaultEndpoint,
      _client = client ?? _defaultClient;

  static const defaultEndpoint = String.fromEnvironment(
    'QTCLOUD_CONNECT_PROVIDER_URL',
    defaultValue: 'https://api.quanttide.com/qtcloud-connect',
  );
  static final http.Client _defaultClient = http.Client();

  final String endpoint;

  /// 登录拿到的令牌；为空按匿名发（读公开，写会被 provider 拒 401）。
  final String? token;

  final http.Client _client;

  /// 带令牌的请求头：没登录就不加，免得发一个假的 Bearer。
  Map<String, String> get _headers {
    final value = token;
    if (value == null || value.isEmpty) {
      return const {};
    }
    return {'Authorization': 'Bearer $value'};
  }

  Map<String, String> get _jsonHeaders => {
    ..._headers,
    'Content-Type': 'application/json',
  };

  Future<List<Consensus>> listConsensuses() async {
    const pageSize = 100;
    final consensuses = <Consensus>[];
    var page = 1;

    while (true) {
      final decoded = await _request(
        'GET',
        '/consensuses?page=$page&page_size=$pageSize',
      );
      final items = switch (decoded['items']) {
        final List<dynamic> values => values,
        _ => throw const FormatException('Unexpected consensus response'),
      };
      consensuses.addAll(
        items
            .whereType<Map<String, dynamic>>()
            .map(Consensus.fromJson)
            .where((item) => item.id.isNotEmpty && item.title.isNotEmpty),
      );

      final total = (decoded['total'] as num?)?.toInt();
      if (total == null ||
          consensuses.length >= total ||
          items.isEmpty ||
          items.length < pageSize) {
        break;
      }
      page++;
    }

    return List.unmodifiable(consensuses);
  }

  Future<List<Message>> listMessages() async {
    final values = await _requestList('/messages');
    return values
        .whereType<Map<String, dynamic>>()
        .map(Message.fromJson)
        .where((item) => item.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<Message> getMessage(String id) async {
    final decoded = await _request('GET', '/messages/$id');
    return Message.fromJson(decoded);
  }

  Future<Message> createMessage({
    required String content,
    required List<String> recipients,
  }) async {
    final decoded = await _request(
      'POST',
      '/messages',
      body: {'content': content, 'recipients': recipients},
    );
    return Message.fromJson(decoded);
  }

  Future<List<Memo>> listMemos({String? status}) async {
    const pageSize = 100;
    final memos = <Memo>[];
    var page = 1;

    while (true) {
      final statusQuery = status == null || status.isEmpty
          ? ''
          : '&status=${Uri.encodeQueryComponent(status)}';
      final decoded = await _request(
        'GET',
        '/memos?page=$page&page_size=$pageSize$statusQuery',
      );
      final items = switch (decoded['items']) {
        final List<dynamic> values => values,
        _ => throw const FormatException('Unexpected memo response'),
      };
      memos.addAll(
        items
            .whereType<Map<String, dynamic>>()
            .map(Memo.fromJson)
            .where((item) => item.id.isNotEmpty && item.title.isNotEmpty),
      );

      final total = (decoded['total'] as num?)?.toInt();
      if (total == null ||
          memos.length >= total ||
          items.isEmpty ||
          items.length < pageSize) {
        break;
      }
      page++;
    }

    return List.unmodifiable(memos);
  }

  Future<MemoLineage> memoLineage(String memoId) async {
    final decoded = await _request('GET', '/memos/$memoId/lineage');
    return MemoLineage.fromJson(decoded);
  }

  Future<Memo> createMemo({
    required String title,
    String body = '',
    List<String> participants = const [],
    List<String> sourceMessageIds = const [],
  }) async {
    final decoded = await _request(
      'POST',
      '/memos',
      body: {
        'title': title,
        'body': body,
        'participants': participants,
        'source_message_ids': sourceMessageIds,
      },
    );
    return Memo.fromJson(decoded);
  }

  Future<Memo> updateMemo({
    required String id,
    required String title,
    required String body,
  }) async {
    final decoded = await _request(
      'PUT',
      '/memos/$id',
      body: {'title': title, 'body': body},
    );
    return Memo.fromJson(decoded);
  }

  Future<Memo> appendMemoMessages({
    required String id,
    required List<String> messageIds,
  }) async {
    final decoded = await _request(
      'POST',
      '/memos/$id/messages',
      body: {'message_ids': messageIds},
    );
    return Memo.fromJson(decoded);
  }

  Future<Memo> settleMemo({
    required String id,
    required String settledBy,
    required String conclusionTitle,
    required String conclusionDescription,
    required List<String> participants,
    String body = '',
  }) async {
    final decoded = await _request(
      'POST',
      '/memos/$id/settle',
      body: {
        'conclusion': {
          'title': conclusionTitle,
          'description': conclusionDescription,
        },
        'participants': participants,
        'settled_by': settledBy,
        'body': body,
      },
    );
    return Memo.fromJson(decoded);
  }

  Future<Memo> archiveMemo({required String id}) async {
    final decoded = await _request('POST', '/memos/$id/archive');
    return Memo.fromJson(decoded);
  }

  Future<List<ConsensusGraph>> listGraphs() async {
    final decoded = await _request('GET', '/consensus-graphs');
    final items = switch (decoded) {
      {'items': final List<dynamic> values} => values,
      final List<dynamic> values => values,
      _ => throw const FormatException('Unexpected graph response'),
    };
    return items
        .whereType<Map<String, dynamic>>()
        .map(ConsensusGraph.fromJson)
        .where((item) => item.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<ConsensusGraph> getGraph(String id) async {
    final decoded = await _request('GET', '/consensus-graphs/$id');
    return ConsensusGraph.fromJson(decoded);
  }

  Future<ConsensusGraph> createGraph({
    required String name,
    String description = '',
  }) async {
    final decoded = await _request(
      'POST',
      '/consensus-graphs',
      body: {'name': name, 'description': description},
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<Consensus> createConsensus({
    required String title,
    required String description,
  }) async {
    final decoded = await _request(
      'POST',
      '/consensuses',
      body: {'title': title, 'description': description},
    );
    return Consensus.fromJson(decoded);
  }

  Future<Consensus> updateConsensus({
    required String id,
    required String title,
    required String description,
  }) async {
    final decoded = await _request(
      'PUT',
      '/consensuses/$id',
      body: {'title': title, 'description': description},
    );
    return Consensus.fromJson(decoded);
  }

  Future<ConsensusGraph> addNode({
    required String graphId,
    required String consensusId,
  }) async {
    final decoded = await _request(
      'POST',
      '/consensus-graphs/$graphId/nodes',
      body: {'consensus_id': consensusId},
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<ConsensusGraph> removeNode({
    required String graphId,
    required String consensusId,
  }) async {
    final decoded = await _request(
      'DELETE',
      '/consensus-graphs/$graphId/nodes/$consensusId',
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<ConsensusGraph> updateNodePosition({
    required String graphId,
    required String consensusId,
    required double x,
    required double y,
  }) async {
    final decoded = await _request(
      'PUT',
      '/consensus-graphs/$graphId/nodes/$consensusId/position',
      body: {'x': x, 'y': y},
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<ConsensusRelation> createRelation({
    required String from,
    required String to,
    required String relationType,
  }) async {
    final decoded = await _request(
      'POST',
      '/consensus-relations',
      body: {'from': from, 'to': to, 'relation_type': relationType},
    );
    return ConsensusRelation.fromJson(decoded);
  }

  Future<ConsensusGraph> addEdge({
    required String graphId,
    required String relationId,
  }) async {
    final decoded = await _request(
      'POST',
      '/consensus-graphs/$graphId/edges',
      body: {'relation_id': relationId},
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<ConsensusGraph> createGraphRelation({
    required String graphId,
    required String from,
    required String to,
    required String relationType,
  }) async {
    final decoded = await _request(
      'POST',
      '/consensus-graphs/$graphId/relations',
      body: {'from': from, 'to': to, 'relation_type': relationType},
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<ConsensusGraph> removeEdge({
    required String graphId,
    required String relationId,
  }) async {
    final decoded = await _request(
      'DELETE',
      '/consensus-graphs/$graphId/edges/$relationId',
    );
    return ConsensusGraph.fromJson(decoded);
  }

  Future<List<dynamic>> _requestList(String path) async {
    final decoded = await _send('GET', path);
    if (decoded == null) {
      return const <dynamic>[];
    }
    if (decoded is! List<dynamic>) {
      throw const FormatException('Unexpected list response');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final decoded = await _send(method, path, body: body);
    if (decoded == null) {
      return const <String, dynamic>{};
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected object response');
    }
    return decoded;
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final uri = Uri.parse(
      '${endpoint.replaceAll(RegExp(r'/+$'), '')}/'
      '${path.replaceAll(RegExp(r'^/+'), '')}',
    );
    final encodedBody = body == null ? null : jsonEncode(body);
    final response = switch (method) {
      'GET' => await _client.get(uri, headers: _headers),
      'POST' => await _client.post(
        uri,
        headers: _jsonHeaders,
        body: encodedBody,
      ),
      'PUT' => await _client.put(uri, headers: _jsonHeaders, body: encodedBody),
      'DELETE' => await _client.delete(uri, headers: _headers),
      _ => throw ArgumentError.value(
        method,
        'method',
        'Unsupported HTTP method',
      ),
    };
    if (response.statusCode == 401) {
      throw const ConsensusApiException('未登录或登录已过期，请重新登录');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ConsensusApiException(
        'Provider returned ${response.statusCode}: ${response.body}',
      );
    }
    if (response.body.trim().isEmpty) {
      return null;
    }
    return jsonDecode(response.body);
  }
}

class ConsensusApiException implements Exception {
  const ConsensusApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qtcloud_connect_studio/services/consensus_api.dart';

void main() {
  test('listMessages reads the bare provider array', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/messages');
      return http.Response(
        jsonEncode([
          {
            'id': 'msg-1',
            'content': '支付失败的时候，用户应该能一键重试。',
            'type': 'user',
            'created_at': '2026-08-24T01:17:00Z',
          },
        ]),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final api = ConsensusApiClient(
      endpoint: 'http://provider.test',
      client: client,
    );

    final messages = await api.listMessages();

    expect(messages, hasLength(1));
    expect(messages.first.id, 'msg-1');
    expect(messages.first.content, '支付失败的时候，用户应该能一键重试。');
  });

  test('getMessage reads one provider message', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/messages/msg-1');
      return http.Response(
        jsonEncode({
          'id': 'msg-1',
          'content': '支付失败的时候，用户应该能一键重试。',
          'type': 'user',
          'sender': 'alice',
          'recipients': ['bob'],
          'created_at': '2026-08-24T01:17:00Z',
          'updated_at': null,
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final api = ConsensusApiClient(
      endpoint: 'http://provider.test',
      client: client,
    );

    final message = await api.getMessage('msg-1');

    expect(message.id, 'msg-1');
    expect(message.type, 'user');
    expect(message.sender, 'alice');
    expect(message.recipients, ['bob']);
    expect(message.updatedAt, isNull);
  });

  test('createMessage posts content and recipients', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/messages');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['content'], '今晚上线');
      expect(body['recipients'], ['bob', 'carol']);
      return http.Response(
        jsonEncode({
          'id': 'msg-new',
          'content': '今晚上线',
          'type': 'user',
          'sender': 'alice',
          'recipients': ['bob', 'carol'],
          'created_at': '2026-08-24T02:00:00Z',
        }),
        201,
        headers: const {'content-type': 'application/json'},
      );
    });

    final api = ConsensusApiClient(
      endpoint: 'http://provider.test',
      client: client,
      token: 'token-1',
    );

    final message = await api.createMessage(
      content: '今晚上线',
      recipients: ['bob', 'carol'],
    );

    expect(message.id, 'msg-new');
    expect(message.sender, 'alice');
    expect(message.recipients, ['bob', 'carol']);
  });

  test('listConsensuses fetches every provider page', () async {
    final requestedPages = <int>[];
    final client = MockClient((request) async {
      final page = int.parse(request.url.queryParameters['page']!);
      final pageSize = int.parse(request.url.queryParameters['page_size']!);
      requestedPages.add(page);

      final items = page == 1
          ? List.generate(
              pageSize,
              (index) => _consensusJson('consensus-$index'),
            )
          : [_consensusJson('consensus-$pageSize')];

      return http.Response(
        jsonEncode({
          'items': items,
          'total': pageSize + 1,
          'page': page,
          'page_size': pageSize,
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });

    final api = ConsensusApiClient(
      endpoint: 'http://provider.test',
      client: client,
    );

    final consensuses = await api.listConsensuses();

    expect(consensuses, hasLength(101));
    expect(requestedPages, [1, 2]);
  });
}

Map<String, dynamic> _consensusJson(String id) {
  return {
    'id': id,
    'title': '共识 $id',
    'description': '描述 $id',
    'status': 'proposed',
    'created_at': '2026-08-30T00:00:00Z',
    'updated_at': '2026-08-30T00:00:00Z',
  };
}

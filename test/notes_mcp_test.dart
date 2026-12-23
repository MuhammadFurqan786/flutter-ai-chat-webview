import 'package:ask_webview/mcp/notes_mcp.dart';
import 'package:ask_webview/notes/notes_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NotesStore store;
  late NotesMcp mcp;

  setUp(() {
    store = NotesStore.inMemory([
      Note(
        id: 'a',
        title: 'Compose list jank',
        body: 'Use a stable key in LazyColumn',
        updatedAt: DateTime(2026, 12, 1),
      ),
      Note(
        id: 'b',
        title: 'Release checklist',
        body: 'Staged rollout at 10 percent',
        updatedAt: DateTime(2026, 12, 20),
      ),
    ]);
    mcp = NotesMcp(store);
  });

  Future<Map<String, dynamic>> request(
    String method, [
    Map<String, Object?>? params,
  ]) async {
    final answer = await mcp.handle({
      'jsonrpc': '2.0',
      'id': 1,
      'method': method,
      'params': ?params,
    });
    return answer! as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, Object?> args = const {},
  ]) async {
    final answer = await request('tools/call', {
      'name': name,
      'arguments': args,
    });
    return answer['result'] as Map<String, dynamic>;
  }

  test(
    'initialize answers in the revision the client asks for, or 2025-06-18',
    () async {
      final asked = await request('initialize', {
        'protocolVersion': '2025-11-25',
      });
      expect((asked['result'] as Map)['protocolVersion'], '2025-11-25');
      final unknown = await request('initialize', {
        'protocolVersion': '2030-01-01',
      });
      expect((unknown['result'] as Map)['protocolVersion'], '2025-06-18');
    },
  );

  test(
    'a notification gets no answer, an unknown method gets -32601',
    () async {
      expect(
        await mcp.handle({
          'jsonrpc': '2.0',
          'method': 'notifications/initialized',
        }),
        isNull,
      );
      final unknown = await request('resources/list');
      expect((unknown['error'] as Map)['code'], -32601);
    },
  );

  test('the read tools are marked read only and add_note is not', () async {
    final tools =
        ((await request('tools/list'))['result'] as Map)['tools'] as List;
    final readOnly = {
      for (final t in tools.cast<Map>())
        t['name']: (t['annotations'] as Map)['readOnlyHint'],
    };
    expect(readOnly, {
      'list_notes': true,
      'search_notes': true,
      'get_note': true,
      'add_note': false,
    });
  });

  test('list_notes is newest first, search_notes needs every word', () async {
    final listed = (await call('list_notes'))['structuredContent'] as Map;
    expect((listed['notes'] as List).map((n) => (n as Map)['id']), ['b', 'a']);
    final found =
        (await call('search_notes', {
              'query': 'STABLE lazycolumn',
            }))['structuredContent']
            as Map;
    expect((found['notes'] as List).map((n) => (n as Map)['id']), ['a']);
    final none =
        (await call('search_notes', {
              'query': 'stable rollout',
            }))['structuredContent']
            as Map;
    expect(none['notes'], isEmpty);
  });

  test(
    'get_note returns the whole note, and an unknown id is a tool error',
    () async {
      final note =
          (await call('get_note', {'id': 'b'}))['structuredContent'] as Map;
      expect(note['body'], 'Staged rollout at 10 percent');
      expect((await call('get_note', {'id': 'zzz'}))['isError'], isTrue);
    },
  );

  test(
    'add_note saves to the store, and a missing title is a tool error',
    () async {
      final saved =
          (await call('add_note', {
                'title': 'Ask about Hilt',
                'body': 'Scopes',
              }))['structuredContent']
              as Map;
      expect(
        store.byId((saved['saved'] as Map)['id'] as String)?.title,
        'Ask about Hilt',
      );
      expect(
        (await call('add_note', {'title': ' ', 'body': 'x'}))['isError'],
        isTrue,
      );
      expect(store.notes, hasLength(3));
    },
  );
}

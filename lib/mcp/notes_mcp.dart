// The notes as MCP tools, for the chat page's model. A small JSON-RPC handler for the Streamable HTTP
// transport (https://modelcontextprotocol.io/specification/2025-06-18/basic/transports): each POST holds one
// message, a request gets one JSON answer, and a notification gets none. It keeps no session and sends no
// events, which the transport allows. Read tools carry readOnlyHint, so the chat runs them without a card;
// add_note does not, so the chat asks the user before it writes.
import 'dart:convert';

import '../notes/notes_store.dart';

class NotesMcp {
  NotesMcp(this.store);

  final NotesStore store;

  static const _versions = ['2025-11-25', '2025-06-18', '2025-03-26'];
  static const _maxResults = 20;
  static const _maxTitle = 200;
  static const _maxBody = 20000;

  // The answer to one message, or null for a notification.
  Future<Map<String, Object?>?> handle(Object? message) async {
    if (message is! Map<String, dynamic> ||
        message['jsonrpc'] != '2.0' ||
        message['method'] is! String) {
      return _error(null, -32600, 'Invalid request');
    }
    final id = message['id'];
    if (id == null) return null;
    final params = message['params'];
    final args = params is Map<String, dynamic>
        ? params
        : const <String, dynamic>{};
    switch (message['method'] as String) {
      case 'initialize':
        return _result(id, _initialize(args));
      case 'ping':
        return _result(id, const {});
      case 'tools/list':
        return _result(id, {'tools': _tools});
      case 'tools/call':
        return _result(id, await _call(args));
      default:
        return _error(id, -32601, 'Method not found');
    }
  }

  Map<String, Object?> _initialize(Map<String, dynamic> params) {
    final asked = params['protocolVersion'];
    return {
      'protocolVersion': _versions.contains(asked) ? asked : _versions[1],
      'capabilities': {
        'tools': {'listChanged': false},
      },
      'serverInfo': {
        'name': 'notes',
        'title': 'Notes on this phone',
        'version': '1.0.0',
      },
      'instructions':
          'The user\'s own notes, stored on their phone. Search before answering a question about them.',
    };
  }

  static const _readOnly = {
    'readOnlyHint': true,
    'destructiveHint': false,
    'openWorldHint': false,
  };

  static final List<Map<String, Object?>> _tools = [
    {
      'name': 'list_notes',
      'title': 'List notes',
      'description':
          'Lists the user\'s notes, newest first, with id, title, last change and the first line.',
      'inputSchema': {
        'type': 'object',
        'properties': {},
        'additionalProperties': false,
      },
      'annotations': _readOnly,
    },
    {
      'name': 'search_notes',
      'title': 'Search notes',
      'description':
          'Finds the notes whose title or text contains every word of the query, in any case.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'description': 'Words to look for'},
        },
        'required': ['query'],
        'additionalProperties': false,
      },
      'annotations': _readOnly,
    },
    {
      'name': 'get_note',
      'title': 'Read a note',
      'description':
          'Returns the whole text of one note, by its id from list_notes or search_notes.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
        },
        'required': ['id'],
        'additionalProperties': false,
      },
      'annotations': _readOnly,
    },
    {
      'name': 'add_note',
      'title': 'Add a note',
      'description':
          'Saves a new note on the user\'s phone. Only when the user asks for it.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'maxLength': _maxTitle},
          'body': {'type': 'string', 'maxLength': _maxBody},
        },
        'required': ['title', 'body'],
        'additionalProperties': false,
      },
      'annotations': {
        'readOnlyHint': false,
        'destructiveHint': false,
        'idempotentHint': false,
        'openWorldHint': false,
      },
    },
  ];

  Future<Map<String, Object?>> _call(Map<String, dynamic> params) async {
    final args = params['arguments'] is Map<String, dynamic>
        ? params['arguments'] as Map<String, dynamic>
        : const <String, dynamic>{};
    switch (params['name']) {
      case 'list_notes':
        return _structured({
          'notes': store.notes.take(_maxResults).map(_summary).toList(),
        });
      case 'search_notes':
        final query = args['query'];
        if (query is! String) return _toolError('query must be a string');
        return _structured({
          'notes': store.search(query).take(_maxResults).map(_summary).toList(),
        });
      case 'get_note':
        final note = args['id'] is String
            ? store.byId(args['id'] as String)
            : null;
        if (note == null) {
          return _toolError(
            'No note has that id. Use list_notes or search_notes to find one.',
          );
        }
        return _structured({...note.toJson()});
      case 'add_note':
        final title = args['title'];
        final body = args['body'];
        if (title is! String || body is! String || title.trim().isEmpty) {
          return _toolError('add_note needs a title and a body');
        }
        if (title.length > _maxTitle || body.length > _maxBody) {
          return _toolError('The note is too long');
        }
        final note = await store.add(title: title, body: body);
        return _structured({'saved': note.toJson()});
      default:
        return _toolError('Unknown tool ${params['name']}');
    }
  }

  static Map<String, Object?> _summary(Note note) => {
    'id': note.id,
    'title': note.title,
    'updatedAt': note.updatedAt.toUtc().toIso8601String(),
    'firstLine': note.body.split('\n').first,
  };

  // Each result goes as text, which every client reads, and as structured content.
  static Map<String, Object?> _structured(Map<String, Object?> value) => {
    'content': [
      {'type': 'text', 'text': jsonEncode(value)},
    ],
    'structuredContent': value,
  };

  static Map<String, Object?> _toolError(String text) => {
    'content': [
      {'type': 'text', 'text': text},
    ],
    'isError': true,
  };

  static Map<String, Object?> _result(Object id, Object result) => {
    'jsonrpc': '2.0',
    'id': id,
    'result': result,
  };

  static Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };
}

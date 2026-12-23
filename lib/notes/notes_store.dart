// The user's notes: kept in memory for the screens and the chat's tools, saved as one JSON file.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

@immutable
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.body,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final DateTime updatedAt;

  Note copyWith({String? title, String? body, DateTime? updatedAt}) => Note(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static Note fromJson(Map<String, dynamic> json) => Note(
    id: json['id'] as String,
    title: json['title'] as String,
    body: json['body'] as String,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

class NotesStore extends ChangeNotifier {
  NotesStore._(this._file, this._notes);

  // A store with no file, for tests.
  NotesStore.inMemory([List<Note> notes = const []])
    : _file = null,
      _notes = [...notes];

  final File? _file;
  final List<Note> _notes;
  final Random _random = Random.secure();

  // Newest first, the order both the list and the chat's tools show.
  List<Note> get notes => List.unmodifiable(
    [..._notes]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
  );

  static Future<NotesStore> open(File file) async {
    if (!await file.exists()) {
      final store = NotesStore._(file, [..._samples()]);
      await store._save();
      return store;
    }
    final raw = jsonDecode(await file.readAsString()) as List<dynamic>;
    return NotesStore._(
      file,
      raw.map((e) => Note.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  Note? byId(String id) {
    for (final note in _notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  // Every word of the query must appear in the title or the body, in any case.
  List<Note> search(String query) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return notes;
    return notes.where((note) {
      final text = '${note.title}\n${note.body}'.toLowerCase();
      return words.every(text.contains);
    }).toList();
  }

  Future<Note> add({required String title, required String body}) async {
    final note = Note(
      id: _newId(),
      title: title.trim(),
      body: body.trim(),
      updatedAt: DateTime.now(),
    );
    _notes.add(note);
    await _changed();
    return note;
  }

  Future<void> update(
    String id, {
    required String title,
    required String body,
  }) async {
    final index = _notes.indexWhere((n) => n.id == id);
    if (index < 0) return;
    _notes[index] = _notes[index].copyWith(
      title: title.trim(),
      body: body.trim(),
      updatedAt: DateTime.now(),
    );
    await _changed();
  }

  Future<void> delete(String id) async {
    _notes.removeWhere((n) => n.id == id);
    await _changed();
  }

  Future<void> _changed() async {
    notifyListeners();
    await _save();
  }

  // Written to a temporary file first, so a crash mid-write never leaves half a file.
  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode(_notes.map((n) => n.toJson()).toList()),
      flush: true,
    );
    await tmp.rename(file.path);
  }

  String _newId() =>
      List.generate(8, (_) => _random.nextInt(36).toRadixString(36)).join();

  static List<Note> _samples() {
    final now = DateTime.now();
    Note sample(String id, String title, String body, int daysAgo) => Note(
      id: id,
      title: title,
      body: body,
      updatedAt: now.subtract(Duration(days: daysAgo)),
    );
    return [
      sample(
        'welcome',
        'Welcome',
        'These notes live on this phone. Open Ask AI and ask about them, for example '
            '"What did I write about Compose?" The chat reads them through the app, and asks you before it adds one.',
        0,
      ),
      sample(
        'compose-jank',
        'Compose list jank',
        'Scrolling stutters in the orders list. Read scroll state in a lambda (Modifier.offset { }) instead of '
            'during composition, and give LazyColumn items a stable key.',
        2,
      ),
      sample(
        'release-checklist',
        'Release checklist',
        'Bump versionCode. Run the test suite. Staged rollout at 10 percent. Watch crash-free users for a day '
            'before 100 percent.',
        5,
      ),
    ];
  }
}

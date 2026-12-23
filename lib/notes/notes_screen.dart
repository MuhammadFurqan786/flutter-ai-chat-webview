// The notes list and the note editor. The list follows the store, so a note the chat adds shows at once.
import 'package:flutter/material.dart';

import 'notes_store.dart';

class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key, required this.store});

  final NotesStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final notes = store.notes;
          if (notes.isEmpty) {
            return const Center(
              child: Text('No notes yet. Tap + to write one.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: notes.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) =>
                _NoteTile(store: store, note: notes[index]),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New note',
        onPressed: () => _openEditor(context, store, null),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.store, required this.note});

  final NotesStore store;
  final Note note;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(note.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 24),
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => _delete(context),
      child: ListTile(
        title: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(note.body, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Text(
          MaterialLocalizations.of(context).formatShortMonthDay(note.updatedAt),
        ),
        onTap: () => _openEditor(context, store, note),
      ),
    );
  }

  // Deleted at once, with Undo, rather than behind a dialog.
  Future<void> _delete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final removed = note;
    await store.delete(removed.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text('Deleted "${removed.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.add(title: removed.title, body: removed.body),
        ),
      ),
    );
  }
}

Future<void> _openEditor(BuildContext context, NotesStore store, Note? note) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => NoteEditor(store: store, note: note),
    ),
  );
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, required this.store, this.note});

  final NotesStore store;
  final Note? note;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _title = TextEditingController(text: widget.note?.title);
  late final _body = TextEditingController(text: widget.note?.body);

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  // Saved on the way out, by the back button or the check mark. An empty new note is dropped.
  Future<void> _save() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    final note = widget.note;
    if (note == null) {
      if (title.isEmpty && body.isEmpty) return;
      await widget.store.add(
        title: title.isEmpty ? 'Untitled' : title,
        body: body,
      );
    } else if (title != note.title || body != note.body) {
      await widget.store.update(
        note.id,
        title: title.isEmpty ? 'Untitled' : title,
        body: body,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _save();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.note == null ? 'New note' : 'Edit note'),
          actions: [
            IconButton(
              tooltip: 'Save',
              icon: const Icon(Icons.check),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _title,
                  autofocus: widget.note == null,
                  textCapitalization: TextCapitalization.sentences,
                  style: Theme.of(context).textTheme.titleLarge,
                  decoration: const InputDecoration(
                    hintText: 'Title',
                    border: InputBorder.none,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _body,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Note',
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

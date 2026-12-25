// An agent without intelligence.

part of '../wo_automation.dart';

/// Stands in for an AI agent in the chat pane: it knows a few requests by heart
/// and does them with the same tools as a real one. Other requests can be the
/// name of a tool with its arguments:
///
/// ```text
/// doc_find {"text": "lake"}
/// ```
///
/// It is for one document: with another one, use a new one.
class WoDemoAgent implements WoAgent {
  late final Map<String, Future<void> Function(WoAgentChat chat)> _tasks =
      <String, Future<void> Function(WoAgentChat chat)>{
    woTr('What is in this document?'): _describe,
    woTr('Write an example text'): _write,
    woTr('Insert a table'): _insertTable,
    woTr('Highlight the most frequent word'): _highlight,
    woTr('Comment on the first paragraph'): _comment,
    woTr('Look at the first page'): _look,
    woTr('Undo your changes'): _undo,
  };

  // The states of the document before and after each request that changed it.
  final List<({int before, int after})> _changes = <({int before, int after})>[];
  int _version = 0;

  @override
  String get name => woTr('Demo agent');

  @override
  String get greeting => woTr('I am not an AI yet, only a stand-in: I do what the buttons say, with the same tools (MCP) that a real '
      'agent will use. You can also type a tool, e.g. doc_find {"text": "lake"}');

  @override
  List<String> get suggestions => _tasks.keys.toList();

  @override
  Future<void> run(String request, WoAgentChat chat) async {
    final Future<void> Function(WoAgentChat chat)? task = _tasks[request.trim()];
    if (task == null) return _runTool(request.trim(), chat);
    if (task == _undo) return _undo(chat);
    final int before = _version = _versionOf(await _call(chat, 'doc_info'));
    try {
      await task(chat);
    } finally {
      // (also when it was stopped halfway)
      if (_version != before) _changes.add((before: before, after: _version));
    }
  }

  // ---- Calls ----

  int _versionOf(Map<String, Object?> data) => data['version'] as int? ?? _version;

  // The data that the tool returns; throws if it has failed.
  Future<Map<String, Object?>> _call(WoAgentChat chat, String tool,
      [Map<String, Object?> arguments = const <String, Object?>{}]) async {
    final Map<String, Object?> result = await chat.call(tool, arguments);
    final String text = _list(result['content']).last['text']! as String;
    if (result['isError'] == true) throw WoCommandException(text, WoCommandError.failed);
    final Map<String, Object?> data = jsonDecode(text) as Map<String, Object?>;
    _version = _versionOf(data);
    return data;
  }

  List<Map<String, Object?>> _list(Object? json) => (json! as List<Object?>).cast<Map<String, Object?>>();

  Future<void> _runTool(String request, WoAgentChat chat) async {
    final Match? m = RegExp(r'^([a-z]+(?:_[a-z]+)+)\s*(\{.*\})?$', dotAll: true).firstMatch(request);
    if (m == null) {
      chat.say(woTr('I do not understand that: I have no intelligence yet. Use a button, or type the name of a tool.'));
      return;
    }
    final Object? arguments;
    try {
      arguments = jsonDecode(m[2] ?? '{}');
    } on FormatException catch (e) {
      chat.say(woTr('The arguments are not valid JSON: {error}', args: <String, String>{'error': e.message}));
      return;
    }
    await chat.call(m[1]!, arguments! as Map<String, Object?>);
  }

  // The paragraphs of the body.
  Future<List<Map<String, Object?>>> _paragraphs(WoAgentChat chat) async {
    final List<Map<String, Object?>> all = <Map<String, Object?>>[];
    Object? from;
    do {
      final Map<String, Object?> part =
          await _call(chat, 'doc_read', <String, Object?>{'from': ?from, 'count': 1000});
      all.addAll(_list(part['paragraphs']));
      from = part['next'];
    } while (from != null);
    return all;
  }

  // ---- The requests ----

  Future<void> _describe(WoAgentChat chat) async {
    final Map<String, Object?> info = await _call(chat, 'doc_info');
    final List<Map<String, Object?>> headings = _list((await _call(chat, 'doc_outline'))['headings']);
    chat.say(woTr('{name}: pages {pages}, words {words}, comments {comments}, notes {notes}.', args: <String, String>{
      for (final String key in <String>['name', 'pages', 'words', 'comments', 'notes']) key: '${info[key]}',
    }));
    if (headings.isEmpty) {
      chat.say(woTr('It has no headings.'));
      return;
    }
    const int most = 12;
    chat.say(<String>[
      woTr('Its headings:'),
      for (final Map<String, Object?> h in headings.take(most)) '${'\u00a0\u00a0\u00a0' * ((h['level']! as int) - 1)}• ${h['text']}',
      if (headings.length > most) '…',
    ].join('\n'));
  }

  // The last paragraph that is not in a table, and whether the document is empty.
  Future<({String id, bool isEmpty})> _end(WoAgentChat chat) async {
    final List<Map<String, Object?>> all = await _paragraphs(chat);
    final Map<String, Object?> last = all.lastWhere((Map<String, Object?> p) => p['cell'] == null);
    return (id: last['paragraph']! as String, isEmpty: all.length == 1 && last['text'] == '');
  }

  // Shows what was made: other changes leave the view where the user is.
  Future<void> _show(WoAgentChat chat, String paragraph) =>
      _call(chat, 'doc_select', <String, Object?>{'paragraph': paragraph, 'start': 0, 'end': 0});

  Future<void> _write(WoAgentChat chat) async {
    final ({String id, bool isEmpty}) end = await _end(chat);
    Future<List<String>> insert(String after, String text, String style) async {
      final Map<String, Object?> made = await _call(
          chat, 'doc_insert_paragraphs', <String, Object?>{'after': after, 'text': text, 'style': style});
      return (made['paragraphs']! as List<Object?>).cast<String>();
    }

    final String heading = (await insert(end.id, woTr('A weekend at the lake'), 'Heading 1')).single;
    if (end.isEmpty) await _call(chat, 'doc_delete_paragraphs', <String, Object?>{'paragraph': end.id});
    await _show(chat, heading);
    final String text = (await insert(
            heading,
            woTr('The train leaves in the morning and takes about two hours. From the station it is a short walk to the '
                'boat house by the lake.'),
            'Normal'))
        .single;
    final String second = (await insert(text, woTr('What to bring'), 'Heading 2')).single;
    final List<String> items = await insert(second, woTr('A warm jacket\nSwimming things\nSun cream'), 'Normal');
    await _call(chat, 'doc_set_list',
        <String, Object?>{'paragraph': items.first, 'endParagraph': items.last, 'kind': 'bullet'});
    chat.say(woTr('Done: two headings, a paragraph and a list, at the end of the document.'));
  }

  Future<void> _insertTable(WoAgentChat chat) async {
    final ({String id, bool isEmpty}) end = await _end(chat);
    final Map<String, Object?> made = await _call(chat, 'doc_insert_table', <String, Object?>{
      'after': end.id,
      'cells': <List<String>>[
        <String>[woTr('Day'), woTr('Plan'), woTr('Cost')],
        <String>[woTr('Saturday'), woTr('Boat trip'), '24 €'],
        <String>[woTr('Sunday'), woTr('Hike around the lake'), woTr('free')],
      ],
      'headerRow': true,
    });
    await _show(chat, ((made['cells']! as List<Object?>).first! as List<Object?>).first! as String);
    chat.say(woTr('Done: a table at the end of the document.'));
  }

  static const int _shortestWord = 4;
  static const int _mostPlaces = 20;

  Future<void> _highlight(WoAgentChat chat) async {
    final Map<String, int> counts = <String, int>{};
    for (final Map<String, Object?> p in await _paragraphs(chat)) {
      for (final Match m in RegExp(r'\p{L}+', unicode: true).allMatches(p['text']! as String)) {
        final String word = m[0]!.toLowerCase();
        if (word.length >= _shortestWord) counts[word] = (counts[word] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) {
      chat.say(woTr('There is no text yet.'));
      return;
    }
    final String word =
        counts.entries.reduce((MapEntry<String, int> a, MapEntry<String, int> b) => b.value > a.value ? b : a).key;
    final Map<String, Object?> found = await _call(
        chat, 'doc_find', <String, Object?>{'text': word, 'wholeWords': true, 'limit': _mostPlaces});
    final List<Map<String, Object?>> places = _list(found['matches']);
    for (final Map<String, Object?> place in places) {
      await _call(chat, 'doc_format_text', <String, Object?>{
        for (final String key in <String>['paragraph', 'start', 'end']) key: place[key],
        'highlight': 'yellow',
      });
    }
    chat.say(woTr('"{word}" is there {total} times; I have highlighted {count} of them.',
        args: <String, String>{'word': word, 'total': '${found['total']}', 'count': '${places.length}'}));
  }

  Future<void> _comment(WoAgentChat chat) async {
    final Map<String, Object?>? first = (await _paragraphs(chat))
        .where((Map<String, Object?> p) => (p['text']! as String).trim().isNotEmpty)
        .firstOrNull;
    if (first == null) {
      chat.say(woTr('There is no text yet.'));
      return;
    }
    await _call(chat, 'doc_add_comment', <String, Object?>{
      'paragraph': first['paragraph'],
      'text': woTr('A good beginning.'),
      'author': name,
    });
    chat.say(woTr('Done: Review > Show comments shows it.'));
  }

  Future<void> _look(WoAgentChat chat) async {
    await _call(chat, 'doc_page_picture', <String, Object?>{'page': 1, 'zoom': 50});
    chat.say(woTr('I have got the page as a picture. An AI can check with it what its changes look like.'));
  }

  Future<void> _undo(WoAgentChat chat) async {
    if (_changes.isEmpty) {
      chat.say(woTr('I have changed nothing.'));
      return;
    }
    final ({int before, int after}) change = _changes.last;
    int version = _versionOf(await _call(chat, 'doc_info'));
    if (version != change.after) {
      // Undo takes the last change back, whoever made it.
      chat.say(woTr('The document has been changed since. Take those changes back first, then I can undo mine.'));
      return;
    }
    while (version != change.before) {
      version = _versionOf(await _call(chat, 'doc_undo'));
    }
    _changes.removeLast();
    chat.say(woTr('My last work is undone.'));
  }
}

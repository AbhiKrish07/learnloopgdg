import 'text_import.dart';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import 'dart:convert';

import 'auth.dart';
import 'buddy.dart';
import 'cloud.dart';
import 'coach.dart';
import 'gate.dart';
import 'models.dart';
import 'notebook.dart';
import 'path.dart';
import 'placement.dart';
import 'progress.dart';
import 'story.dart';
import 'trash.dart';
import 'services.dart';
import 'share.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen(
    this.store, {
    super.key,
    required this.account,
    required this.onSignOut,
  });
  final Store store;
  final Account account;
  final VoidCallback onSignOut;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int ix = 0;
  // Keep the shell light until an explicit theme preference is wired in.
  bool darkMode = false;
  Store get s => widget.store;
  static const nav = [
    ('Library', Icons.menu_book_rounded),
    ('Files', Icons.folder_copy_outlined),
    ('Growth', Icons.trending_up_rounded),
    ('Path', Icons.route_rounded),
    ('Check', Icons.fact_check_outlined),
    ('Settings', Icons.settings_rounded),
  ];

  @override
  void initState() {
    super.initState();
    s.addListener(_r);
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_r);
    super.dispose();
  }

  Widget _body() {
    switch (ix) {
      case 0:
        return Library(s);
      case 1:
        return FilesView(s);
      case 2:
        return Growth(s);
      case 3:
        return PathView(s);
      case 4:
        return CheckView(s);
      default:
        return SettingsScreen(s, embedded: true, onSignOut: widget.onSignOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 800;
    // Keep one coherent WreNote visual language across every section.
    // Dark mode can be added as an explicit account preference later; it must
    // never change implicitly just because the user opened the Library.
    final dk = darkMode;
    final fg = dk ? C.bg : C.ink;
    return DarkScope(
      dark: dk,
      child: Scaffold(
        backgroundColor: dk ? C.ink : C.bg,
        bottomNavigationBar: wide
            ? null
            : Container(
                decoration: BoxDecoration(
                  color: dk ? darkPanel : C.panel,
                  border: Border(
                    top: BorderSide(color: dk ? darkLine : C.line, width: 1),
                  ),
                ),
                child: SafeArea(
                  child: Row(
                    children: [
                      for (var i = 0; i < nav.length; i++)
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => ix = i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              color: ix == i ? C.accent : null,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(nav[i].$2, color: ix == i ? C.ink : fg),
                                  Text(
                                    nav[i].$1,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: ix == i ? C.ink : fg,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Container(
                  width: 220,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: dk ? darkPanel : C.panel,
                    border: Border(
                      right: BorderSide(
                        color: dk ? darkLine : C.line,
                        width: 1,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Wrenote', style: h1(26).copyWith(color: fg)),
                      const SizedBox(height: 22),
                      for (var i = 0; i < nav.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: NbRow(
                            color: ix == i
                                ? C.accent
                                : (dk ? darkPanel : C.panel),
                            border: dk ? darkLine : C.line,
                            onTap: () => setState(() => ix = i),
                            child: Row(
                              children: [
                                Icon(
                                  nav[i].$2,
                                  size: 20,
                                  color: ix == i ? C.ink : fg,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  nav[i].$1,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: ix == i ? C.ink : fg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const Spacer(),
                      Text(
                        widget.account.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      Text(
                        widget.account.email,
                        style: const TextStyle(color: C.mute, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      NbBtn(
                        'Sign out',
                        small: true,
                        primary: false,
                        onTap: widget.onSignOut,
                      ),
                    ],
                  ),
                ),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }
}

class Library extends StatefulWidget {
  const Library(this.s, {super.key});
  final Store s;
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  Store get s => widget.s;
  final find = TextEditingController();
  String? folder; // null = every notebook
  String sort = 'favourites'; // favourites recent name

  @override
  void dispose() {
    find.dispose();
    super.dispose();
  }

  /// Notebooks matching the search: title, subject, typed text, handwriting converted to text, the text of its sources, and its study material titles.
  List<Notebook> get shown {
    final q = find.text.trim().toLowerCase();
    final all = [...s.notebooks];
    switch (sort) {
      case 'recent':
        all.sort((a, b) => b.updated.compareTo(a.updated));
      case 'name':
        all.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      default:
        all.sort(
          (a, b) => a.favorite == b.favorite ? 0 : (a.favorite ? -1 : 1),
        );
    }
    final inFolder = folder == null
        ? all
        : all.where((n) => n.folder == folder).toList();
    if (q.isEmpty) return inFolder;
    return all
        .where(
          (n) =>
              '${n.title} ${n.subject} ${n.concept} ${n.sources.map((x) => '${x.title} ${x.authorLine} ${x.abstract} ${x.passages.map((p) => p['text']).join(' ')}').join(' ')} ${n.artifacts.map((a) => a.title).join(' ')} ${n.pages.map((p) => '${p.allText} ${p.ocr} ${p.nodes.map((x) => '${x.title} ${x.body}').join(' ')}').join(' ')}'
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
  }

  Future<void> _newFolder() async {
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('New folder', style: serif(24)),
        content: SizedBox(
          width: 380,
          child: NbField(
            controller: t,
            autofocus: true,
            hint: 'Folder name, e.g. Semester 2',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          NbBtn('Create', small: true, onTap: () => Navigator.pop(c, true)),
        ],
      ),
    );
    final n = t.text.trim();
    if (ok == true && n.isNotEmpty && !s.folders.contains(n)) {
      s.folders.add(n);
      s.changed();
      setState(() => folder = n);
    }
  }

  Future<void> _deleteFolder(String f) async {
    final y = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete folder "$f"?'),
        content: const Text(
          'The notebooks inside move back to the main Library. Nothing else is deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          NbBtn(
            'Delete folder',
            small: true,
            onTap: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    if (y == true) {
      for (final n in s.notebooks) {
        if (n.folder == f) n.folder = '';
      }
      s.folders.remove(f);
      s.changed();
      setState(() => folder = null);
    }
  }

  Future<void> _move(Notebook nb) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        side: const BorderSide(color: C.line, width: 1),
      ),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Move to folder', style: serif(22)),
            ),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('No folder'),
              selected: nb.folder.isEmpty,
              onTap: () => Navigator.pop(c, ''),
            ),
            for (final f in s.folders)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(f),
                selected: nb.folder == f,
                onTap: () => Navigator.pop(c, f),
              ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('New folder…'),
              onTap: () => Navigator.pop(c, '\u0000new'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (pick == null) return;
    if (pick == '\u0000new') {
      await _newFolder();
      if (folder != null) {
        nb.folder = folder!;
        s.changed();
      }
      return;
    }
    nb.folder = pick;
    s.changed();
  }

  /// Long press: rename, change cover colour, duplicate.
  Future<void> _more(Notebook nb) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        side: const BorderSide(color: C.line, width: 1),
      ),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                nb.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: serif(22),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(c, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: const Text('Duplicate'),
              onTap: () => Navigator.pop(c, 'dup'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  const Text('Cover'),
                  const SizedBox(width: 14),
                  for (var i = 0; i < C.covers.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => Navigator.pop(c, 'c$i'),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: C.covers[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: C.ink,
                              width: nb.color % 5 == i ? 3 : 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (pick == null) return;
    if (pick == 'rename') {
      await _rename(nb);
      return;
    }
    if (pick == 'dup') {
      final copy = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(nb.toJson())) as Map,
      ); // deep copy through JSON
      final dup = Notebook.fromJson({
        ...copy,
        'id': newId('nb'),
        'title': '${nb.title} (copy)',
        'fav': false,
      });
      s.notebooks.insert(0, dup);
      s.changed();
      return;
    }
    nb.color = int.parse(pick.substring(1));
    s.changed();
  }

  Future<void> _rename(Notebook nb) async {
    final t = TextEditingController(text: nb.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Rename notebook', style: serif(24)),
        content: SizedBox(
          width: 380,
          child: NbField(controller: t, autofocus: true, hint: 'Title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          NbBtn('Save', small: true, onTap: () => Navigator.pop(c, true)),
        ],
      ),
    );
    if (ok == true && t.text.trim().isNotEmpty) {
      nb.title = t.text.trim();
      s.changed();
    }
  }

  Future<void> _openShared(BuildContext context) async {
    if (!CloudShare.signedIn) {
      toast(
        context,
        'Sign in with an account to open shared notebooks. Guest mode is offline only.',
      );
      return;
    }
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Open a shared notebook', style: serif(24)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste the share code someone sent you. You get your own copy; it does not change theirs.',
              ),
              const SizedBox(height: 10),
              NbField(controller: t, autofocus: true, hint: 'Share code'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          NbBtn('Open', small: true, onTap: () => Navigator.pop(c, true)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final code = parseShareCode(t.text);
    if (code == null) {
      toast(context, 'That does not look like a share code.', error: true);
      return;
    }
    try {
      final nb = await CloudShare.open(code);
      s.notebooks.insert(0, nb);
      s.changed();
      if (context.mounted && await CloudShare.allowsComments(code)) {
        final text = TextEditingController();
        final send = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Leave a comment?', style: serif(22)),
            content: TextField(
              controller: text,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'The owner will see this',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Skip'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Send'),
              ),
            ],
          ),
        );
        if (send == true && text.text.trim().isNotEmpty) {
          try {
            await CloudShare.comment(code, s.profileName, text.text);
          } catch (_) {}
        }
      }
      if (context.mounted)
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => NotebookScreen(s, nb)),
        );
    } catch (e) {
      if (context.mounted)
        toast(
          context,
          e is String ? e : 'Could not open that notebook. Check the code and your connection.',
          error: true,
        );
    }
  }

  Future<void> _new(BuildContext context) async {
    final t = TextEditingController(), sub = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('New notebook', style: serif(24)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NbField(
                controller: t,
                hint: 'Title, e.g. Calculus: chain rule',
                autofocus: true,
              ),
              const SizedBox(height: 10),
              NbField(controller: sub, hint: 'Subject (optional)'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          NbBtn('Create', small: true, onTap: () => Navigator.pop(c, true)),
        ],
      ),
    );
    if (ok == true && t.text.trim().isNotEmpty && context.mounted) {
      final nb = s.add(t.text.trim(), sub.text.trim());
      if (folder != null) nb.folder = folder!;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => NotebookScreen(s, nb)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      iconTheme: const IconThemeData(color: C.bg),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: C.bg),
      ),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: C.bg),
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
              child: Centered(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'My\nNotes',
                            style: h1(54).copyWith(color: C.bg),
                          ),
                        ),
                        if (!localOnly)
                          NbBtn(
                            'Open shared',
                            icon: Icons.link_rounded,
                            primary: false,
                            small: true,
                            onTap: () => _openShared(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (s.trash.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: Text('Trash (${s.trash.length})'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => TrashScreen(s)),
                          ),
                        ),
                      ),
                    if (s.notebooks.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: NbField(
                          controller: find,
                          hint: 'Search all notebooks',
                          onChanged: (_) => setState(() {}),
                          suffix: find.text.isEmpty
                              ? const Icon(Icons.search_rounded)
                              : IconButton(
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () {
                                    find.clear();
                                    setState(() {});
                                  },
                                ),
                        ),
                      ),
                    if (s.notebooks.isNotEmpty || s.folders.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: NbBtn(
                                  'All ${s.notebooks.length}',
                                  small: true,
                                  primary: folder == null,
                                  onTap: () => setState(() => folder = null),
                                ),
                              ),
                              for (final f in s.folders)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: NbBtn(
                                    f,
                                    small: true,
                                    icon: Icons.folder_outlined,
                                    primary: folder == f,
                                    onTap: () => setState(() => folder = f),
                                  ),
                                ),
                              NbBtn(
                                'New folder',
                                small: true,
                                primary: false,
                                icon: Icons.create_new_folder_outlined,
                                onTap: _newFolder,
                              ),
                              Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: PopupMenuButton<String>(
                                  tooltip: 'Sort',
                                  onSelected: (v) => setState(() => sort = v),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: darkPanel,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: darkLine,
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.sort_rounded,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          switch (sort) {
                                            'recent' => 'Recent',
                                            'name' => 'A to Z',
                                            _ => 'Favourites',
                                          },
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'favourites',
                                      child: Text('Favourites first'),
                                    ),
                                    PopupMenuItem(
                                      value: 'recent',
                                      child: Text('Recently changed'),
                                    ),
                                    PopupMenuItem(
                                      value: 'name',
                                      child: Text('A to Z'),
                                    ),
                                  ],
                                ),
                              ),
                              if (folder != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: IconButton(
                                    tooltip: 'Delete this folder',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    onPressed: () => _deleteFolder(folder!),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (s.notebooks.isNotEmpty && shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '${folder != null && find.text.isEmpty ? 'This folder is empty. Use the folder icon on a notebook to move it here.' : 'No notebook matches that search.'}',
                          style: const TextStyle(color: C.mute),
                        ),
                      ),
                    if (s.notebooks.isEmpty)
                      NbCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Buddy(
                              size: 84,
                              mood: Mood.happy,
                              shadow: true,
                            ),
                            const SizedBox(height: 8),
                            Text('Start your first notebook', style: serif(28)),
                            const SizedBox(height: 8),
                            const Text(
                              'Write or draw like paper. The Coach watches quietly and flags slips, and the Studio turns your sources into study material.',
                              style: TextStyle(color: C.mute, height: 1.5),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              children: [
                                NbBtn(
                                  'New notebook',
                                  onTap: () => _new(context),
                                ),
                                NbBtn(
                                  'Try the demo notebook',
                                  primary: false,
                                  onTap: () {
                                    final nb = s.loadDemo();
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => NotebookScreen(s, nb),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else
                      Wrap(
                        spacing: 28,
                        runSpacing: 26,
                        children: [
                          for (final nb in shown)
                            SizedBox(
                              width: 190,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    height: 240,
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: GestureDetector(
                                            onLongPress: () => _more(nb),
                                            onTap: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    NotebookScreen(s, nb),
                                              ),
                                            ),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: C.covers[nb.color % 5],
                                                borderRadius:
                                                    BorderRadius.circular(30),
                                                boxShadow: softShadow,
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.fromLTRB(
                                                            20,
                                                            52,
                                                            18,
                                                            18,
                                                          ),
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          if (nb
                                                              .subject
                                                              .isNotEmpty)
                                                            Lb(
                                                              nb.subject,
                                                              color: C.ink,
                                                            ),
                                                          const SizedBox(
                                                            height: 6,
                                                          ),
                                                          Text(
                                                            nb.title,
                                                            maxLines: 4,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: serif(
                                                              26,
                                                              h: 1.1,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          right: 4,
                                          top: 4,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                color: C.ink,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                tooltip: 'Move to folder',
                                                icon: Icon(
                                                  nb.folder.isEmpty
                                                      ? Icons.folder_outlined
                                                      : Icons.folder_rounded,
                                                  size: 20,
                                                ),
                                                onPressed: () => _move(nb),
                                              ),
                                              IconButton(
                                                color: C.ink,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                tooltip: nb.favorite
                                                    ? 'Remove from favourites'
                                                    : 'Add to favourites',
                                                icon: Icon(
                                                  nb.favorite
                                                      ? Icons.star_rounded
                                                      : Icons
                                                            .star_border_rounded,
                                                  size: 21,
                                                ),
                                                onPressed: () {
                                                  nb.favorite = !nb.favorite;
                                                  s.changed();
                                                },
                                              ),
                                              IconButton(
                                                color: C.ink,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                tooltip: 'Delete',
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 20,
                                                ),
                                                onPressed: () async {
                                                  final y = await showDialog<bool>(
                                                    context: context,
                                                    builder: (c) => AlertDialog(
                                                      title: Text(
                                                        'Delete "${nb.title}"?',
                                                      ),
                                                      content: const Text(
                                                        'It moves to the Trash for 30 days, so you can bring it back.',
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                c,
                                                                false,
                                                              ),
                                                          child: const Text(
                                                            'Cancel',
                                                          ),
                                                        ),
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                c,
                                                                true,
                                                              ),
                                                          child: const Text(
                                                            'Delete',
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                  if (y == true) s.remove(nb);
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    nb.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                      color: C.bg,
                                    ),
                                  ),
                                  Text(
                                    '${nb.pages.length} page${nb.pages.length == 1 ? '' : 's'}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFFB8B39C),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 24,
            bottom: 24,
            child: Semantics(
              button: true,
              label: 'New notebook',
              child: GestureDetector(
                onTap: () => _new(context),
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(
                    color: C.accent,
                    shape: BoxShape.circle,
                    boxShadow: softShadow,
                  ),
                  child: const Icon(Icons.add_rounded, color: C.ink, size: 34),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class Growth extends StatelessWidget {
  const Growth(this.s, {super.key});
  final Store s;
  @override
  Widget build(BuildContext context) {
    final cs = s.concepts;
    final pats = s.patterns.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Centered(
        max: 860,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Growth', style: h1(38)),
            const SizedBox(height: 6),
            const Text(
              'Mastery comes from what you proved, not from time spent.',
              style: TextStyle(color: C.mute),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NbChip(
                  '${s.streak} day streak',
                  fill: s.streak > 0 ? C.slip : C.track,
                ),
                NbChip('${s.xp} XP · level ${xpLevel(s.xp)}', fill: C.track),
                Builder(
                  builder: (ctx) => TextButton(
                    onPressed: () => Navigator.push(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => StoryScreen(
                          s,
                          s.streak > 0 ? streakStory(s) : progressStory(s),
                        ),
                      ),
                    ),
                    child: const Text('Share as a Story card'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            NbBtn(
              'Take the placement quiz',
              primary: false,
              small: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => PlacementQuiz(s)),
              ),
            ),
            const SizedBox(height: 20),
            if (s.evidence.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: NbCard(
                  child: Text(
                    'Nothing proved yet. Your progress here comes from what you do: fix a slip the Coach finds, pass a retest, a quiz or a course level. Time spent does not count.',
                    style: TextStyle(height: 1.5),
                  ),
                ),
              ),
            for (final c in cs)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: NbCard(
                  shadow: false,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: s.level(c) / 4,
                                minHeight: 12,
                                backgroundColor: C.track,
                                color: C.green,
                              ),
                            ),
                            if (s.evidence.any(
                              (e) => e.concept.toLowerCase() == c.toLowerCase(),
                            )) ...[
                              const SizedBox(height: 8),
                              Text(
                                s.nextFor(c).text,
                                style: const TextStyle(
                                  color: C.mute,
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      NbChip(
                        levelNames[s.level(c)],
                        fill: s.level(c) >= 3 ? C.green : C.slip,
                      ),
                    ],
                  ),
                ),
              ),
            if (pats.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('Your slip patterns', style: serif(26)),
              const SizedBox(height: 10),
              for (final p in pats.take(8))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: NbRow(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.key,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '${p.value}×',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 20),
            if (s.evidence.isNotEmpty) ...[
              Text('Recent proof', style: serif(26)),
              const SizedBox(height: 10),
              for (final e in s.evidence.take(12))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${e.kind.replaceAll('_', ' ')} · ${e.concept}${e.text.isNotEmpty && e.kind != 'page' ? ' · ${e.text}' : ''}',
                    style: const TextStyle(color: C.mute),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Paste or photograph working; find the first step that breaks.
class CheckView extends StatefulWidget {
  const CheckView(this.s, {super.key});
  final Store s;
  @override
  State<CheckView> createState() => _CheckViewState();
}

class _CheckViewState extends State<CheckView> {
  final steps = TextEditingController(),
      concept = TextEditingController(),
      image = TextEditingController();
  Map<String, dynamic>? r;
  bool busy = false;
  String? photo; // base64 of a picked image
  String? photoName;
  Store get s => widget.s;

  Future<void> _pick() async {
    final f = await FilePicker.pickFiles(type: FileType.image);
    final bytes = f == null ? null : await f.single.readAsBytes();
    if (bytes == null) return;
    if (bytes.length > 4 * 1024 * 1024) {
      if (mounted) toast(context, 'Pick an image under 4 MB');
      return;
    }
    setState(() {
      photo = base64Encode(bytes);
      photoName = f!.single.name;
    });
  }

  Future<void> _go() async {
    if ((steps.text.trim().isEmpty && photo == null) ||
        !await aiReady(context, s))
      return;
    setState(() {
      busy = true;
      r = null;
    });
    final d = await guarded(
      context,
      () =>
          Coach(Ai(s.cfg))
              .diagnose(steps.text, concept.text.trim(), imagePng: photo),
    );
    if (d != null) {
      r = d;
      if (d['break'] >= 0) s.log('slip', '${d['concept']}', '${d['pattern']}');
      s.changed();
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final steps2 = (r?['steps'] as List?) ?? [];
    final br = r?['break'] as int? ?? -1;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Centered(
        max: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Check my working', style: h1(38)),
            const SizedBox(height: 6),
            const Text(
              'One step per line. I find the first step that breaks.',
              style: TextStyle(color: C.mute),
            ),
            const SizedBox(height: 16),
            NbField(controller: concept, hint: 'Concept (optional)'),
            const SizedBox(height: 10),
            NbField(
              controller: steps,
              lines: 7,
              hint: '2x + 3 = 11\n2x = 14\nx = 7',
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NbBtn('Find the break', busy: busy, onTap: _go),
                NbBtn(
                  photo == null ? 'Use a photo' : 'Change photo',
                  primary: false,
                  icon: Icons.photo_camera_outlined,
                  onTap: _pick,
                ),
                if (photo != null)
                  Text(
                    photoName ?? 'photo attached',
                    style: const TextStyle(color: C.mute),
                  ),
              ],
            ),
            if (r != null) ...[
              const SizedBox(height: 22),
              for (var i = 0; i < steps2.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: NbRow(
                    color: br < 0
                        ? const Color(0xFFC9F0D6)
                        : i == br
                        ? const Color(0xFFFFD3C8)
                        : i > br
                        ? C.track
                        : const Color(0xFFC9F0D6),
                    child: Row(
                      children: [
                        Expanded(child: Text('${steps2[i]['text']}')),
                        Text(
                          br < 0 || i < br
                              ? 'ok'
                              : i == br
                              ? 'break'
                              : 'built on break',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              if (br < 0)
                const Text(
                  'Every step holds up.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                )
              else ...[
                Text(
                  '${r!['explanation']}',
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 12),
                NbBtn(
                  'Retest me on this',
                  onTap: () => showRetest(
                    context,
                    s,
                    pattern: '${r!['pattern']}',
                    concept: '${r!['concept']}',
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Every source from every notebook in one place, so files can be found without opening each notebook.
class FilesView extends StatefulWidget {
  const FilesView(this.s, {super.key});
  final Store s;
  @override
  State<FilesView> createState() => _FilesViewState();
}

class _FilesViewState extends State<FilesView> {
  final find = TextEditingController();
  String kind = 'all'; // all pdf paper note

  @override
  void dispose() {
    find.dispose();
    super.dispose();
  }

  List<(Notebook, Paper)> get items {
    final q = find.text.trim().toLowerCase();
    return [
      for (final n in widget.s.notebooks)
        for (final p in n.sources)
          if ((kind == 'all' ||
                  (kind == 'pdf'
                      ? p.kind == 'pdf'
                      : kind == 'note'
                      ? (p.kind == 'note' || p.kind == 'doc')
                      : p.kind != 'pdf' &&
                            p.kind != 'note' &&
                            p.kind != 'doc')) &&
              (q.isEmpty ||
                  '${p.title} ${p.authorLine} ${n.title} ${n.folder}'
                      .toLowerCase()
                      .contains(q)))
            (n, p),
    ];
  }

  Future<void> _addPdf() async {
    final s = widget.s;
    Notebook? target = s.notebooks.length == 1 ? s.notebooks.first : null;
    target ??= await showModalBottomSheet<Notebook>(
      context: context,
      backgroundColor: C.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        side: const BorderSide(color: C.line, width: 1),
      ),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Add the file to which notebook?',
                  style: serif(22),
                ),
              ),
              for (final n in s.notebooks)
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(n.title),
                  subtitle: n.folder.isEmpty ? null : Text(n.folder),
                  onTap: () => Navigator.pop(c, n),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (target == null) return;
    final f = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', ...textExtensions],
    );
    final file = f?.single;
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (isTextFile(file.name)) {
      try {
        final p = importDocument(file.name, bytes);
        if (target.sources.any((x) => x.id == p.id)) {
          toast(
            context,
            '"${target.title}" already has that file.',
            error: true,
          );
          return;
        }
        target.sources.add(p);
        s.changed();
        if (mounted) toast(context, 'Added "${p.title}" to "${target.title}"');
      } catch (e) {
        if (mounted)
          toast(
            context,
            e is String ? e : 'Could not read that file.',
            error: true,
          );
      }
      return;
    }
    if (bytes.length > 50 * 1024 * 1024) {
      toast(context, 'PDFs can be up to 50 MB', error: true);
      return;
    }
    try {
      final pages = extractPdf(bytes);
      final text = pages.map((p) => p['text'] as String).join(' ').trim();
      if (text.length < 40) {
        if (mounted)
          toast(
            context,
            'That PDF is a scan. Open the notebook, go to Studio and add it there so AI can read it.',
            error: true,
          );
        return;
      }
      target.sources.add(
        Paper(
          id: newId('pdf'),
          title: file.name.replaceAll(
            RegExp(r'\.pdf$', caseSensitive: false),
            '',
          ),
          kind: 'pdf',
          abstract: text.substring(0, text.length < 400 ? text.length : 400),
          passages: pages,
        ),
      );
      s.changed();
      if (mounted)
        toast(context, 'Added ${pages.length} pages to "${target.title}"');
    } catch (_) {
      if (mounted) toast(context, 'Could not read that PDF.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    final total = widget.s.notebooks.fold<int>(
      0,
      (a, n) => a + n.sources.length,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Centered(
        max: 860,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Files', style: h1(38))),
                if (widget.s.notebooks.isNotEmpty)
                  NbBtn(
                    'Add file',
                    icon: Icons.upload_file_rounded,
                    onTap: _addPdf,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$total source${total == 1 ? '' : 's'} across ${widget.s.notebooks.length} notebook${widget.s.notebooks.length == 1 ? '' : 's'}.',
              style: const TextStyle(color: C.mute),
            ),
            const SizedBox(height: 16),
            NbField(
              controller: find,
              hint: 'Search files by name, author or notebook',
              onChanged: (_) => setState(() {}),
              suffix: const Icon(Icons.search_rounded),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final k in const [
                    ('all', 'All'),
                    ('pdf', 'PDFs'),
                    ('paper', 'Papers'),
                    ('note', 'Text'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: NbBtn(
                        k.$2,
                        small: true,
                        primary: kind == k.$1,
                        onTap: () => setState(() => kind = k.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (total == 0)
              const NbCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Buddy(size: 84, mood: Mood.idle, shadow: true),
                    SizedBox(height: 8),
                    Text(
                      'No files yet. Add a PDF here, or open a notebook, go to Studio, and add papers or pasted text. They all show up in this list.',
                      style: TextStyle(height: 1.5),
                    ),
                  ],
                ),
              )
            else if (list.isEmpty)
              const Text(
                'No file matches that.',
                style: TextStyle(color: C.mute),
              ),
            for (final (nb, p) in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: NbCard(
                  shadow: false,
                  padding: const EdgeInsets.all(14),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => NotebookScreen(widget.s, nb),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        p.kind == 'pdf'
                            ? Icons.picture_as_pdf_outlined
                            : (p.kind == 'note' || p.kind == 'doc')
                            ? Icons.notes_rounded
                            : Icons.article_outlined,
                        size: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${p.meta}  ·  in ${nb.title}${nb.folder.isEmpty ? '' : ' / ${nb.folder}'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: C.mute,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove from notebook',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          final y = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: Text('Remove "${p.title}"?'),
                              content: Text(
                                'It is removed from "${nb.title}". Answers and documents already made from it keep their citations.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: const Text('Cancel'),
                                ),
                                NbBtn(
                                  'Remove',
                                  small: true,
                                  onTap: () => Navigator.pop(c, true),
                                ),
                              ],
                            ),
                          );
                          if (y == true) {
                            nb.sources.remove(p);
                            widget.s.changed();
                            setState(() {});
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Deleted notebooks, with a way back.
class TrashScreen extends StatefulWidget {
  const TrashScreen(this.s, {super.key});
  final Store s;
  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        foregroundColor: C.ink,
        title: const Text('Trash'),
        actions: [
          if (s.trash.isNotEmpty)
            TextButton(
              onPressed: () => setState(s.emptyTrash),
              child: const Text('Empty trash'),
            ),
        ],
      ),
      body: s.trash.isEmpty
          ? const Center(
              child: Text('Trash is empty.', style: TextStyle(color: C.mute)),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Deleted notebooks stay here for 30 days.',
                  style: TextStyle(color: C.mute),
                ),
                const SizedBox(height: 12),
                for (final t in [...s.trash])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: NbCard(
                      shadow: false,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.nb.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  '${t.nb.pages.length} pages · ${daysLeft(t)} days left',
                                  style: const TextStyle(
                                    color: C.mute,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => s.restore(t)),
                            child: const Text('Restore'),
                          ),
                          TextButton(
                            onPressed: () => setState(() => s.deleteForever(t)),
                            child: const Text('Delete forever'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

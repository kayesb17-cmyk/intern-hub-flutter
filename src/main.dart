import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'phone_login.dart';

final FirebaseFirestore db = FirebaseFirestore.instance;
User get me => FirebaseAuth.instance.currentUser!;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'AIzaSyBR8CQuBSDXus1AjJ7z_YG-XOuFeaPHtoE',
      appId: '1:743296613432:android:2480875f6233fd44ac3acd',
      messagingSenderId: '743296613432',
      projectId: 'intern-hub-973de',
      storageBucket: 'intern-hub-973de.firebasestorage.app',
    ),
  );
  runApp(MaterialApp(
    title: 'Intern Hub',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6B5D)),
    home: const Gate(),
  ));
}

// Keeps the users and usersByEmail records the web app also uses.
Future<void> saveProfile(User user) async {
  final email = (user.email ?? '').toLowerCase();
  final ref = db.collection('users').doc(user.uid);
  final old = (await ref.get()).data();
  final name = (old?['name'] as String?) ?? user.displayName ?? email;
  await ref.set({'name': name}, SetOptions(merge: true));
  if (email.isNotEmpty) {
    await db.collection('usersByEmail').doc(email).set({'uid': user.uid, 'name': name});
  }
}

Future<String> myDisplayName() async {
  final data = (await db.collection('users').doc(me.uid).get()).data();
  return (data?['name'] as String?) ?? me.displayName ?? 'Intern';
}

void snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<String?> askEmail(BuildContext context, String title) async {
  final ctl = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(c, ctl.text.trim().toLowerCase()),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  return (result == null || result.isEmpty) ? null : result;
}

class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return snap.data == null ? const LoginPage() : const HomePage();
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String error = '';

  Future<void> signIn() async {
    setState(() => error = '');
    try {
      await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
    } on FirebaseAuthException catch (e) {
      setState(() => error = '${e.code}: ${e.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Intern Hub')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(onPressed: signIn, child: const Text('Sign in with Google')),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PhoneLoginPage()),
                ),
                child: const Text('Sign in with phone'),
              ),
              const SizedBox(height: 16),
              Text(error, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 1;

  @override
  void initState() {
    super.initState();
    saveProfile(me).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Groups', 'Chats', 'Explore'];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[tab]),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: switch (tab) {
        0 => const ChatList(group: true),
        1 => const ChatList(group: false),
        _ => const Center(child: Text('Explore: coming later')),
      },
      floatingActionButton: tab == 2
          ? null
          : FloatingActionButton(
              onPressed: () => tab == 0 ? newGroup(context) : startChat(context),
              child: Icon(tab == 0 ? Icons.group_add : Icons.add),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.groups), label: 'Groups'),
          NavigationDestination(icon: Icon(Icons.chat), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.explore), label: 'Explore'),
        ],
      ),
    );
  }
}

class ChatList extends StatelessWidget {
  const ChatList({super.key, required this.group});

  final bool group;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('chats').where('members', arrayContains: me.uid).snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Problem: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final chats = snap.data!.docs.where((d) => (d.data()['group'] == true) == group).toList()
          ..sort((a, b) => _seconds(b).compareTo(_seconds(a)));
        if (chats.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                group
                    ? 'No groups yet. Tap the group button to create one.'
                    : "No chats yet. Tap + and enter a friend's Gmail.",
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView(children: [for (final d in chats) ChatTile(id: d.id, data: d.data())]);
      },
    );
  }
}

int _seconds(QueryDocumentSnapshot<Map<String, dynamic>> d) {
  final t = d.data()['updatedAt'];
  return t is Timestamp ? t.seconds : 0;
}

class ChatTile extends StatelessWidget {
  const ChatTile({super.key, required this.id, required this.data});

  final String id;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final isGroup = data['group'] == true;
    final names = Map<String, dynamic>.from(data['names'] ?? {});
    final others = names.entries
        .where((e) => e.key != me.uid)
        .map((e) => e.value.toString())
        .toList();
    final groupName = (data['name'] ?? '').toString().trim();
    final title = isGroup
        ? (groupName.isEmpty ? 'Group' : groupName)
        : (others.isEmpty ? 'Chat' : others.first);
    final last = (data['last'] ?? '').toString();
    final subtitle = isGroup ? '${names.length} members${last.isEmpty ? '' : ' · $last'}' : last;
    return ListTile(
      leading: CircleAvatar(child: Text(title.isEmpty ? '?' : title[0].toUpperCase())),
      title: Text(title),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            id: id,
            title: title,
            group: isGroup,
            admin: (data['admin'] ?? '').toString(),
          ),
        ),
      ),
    );
  }
}

Future<void> startChat(BuildContext context) async {
  final email = await askEmail(context, "Friend's Gmail");
  if (email == null || !context.mounted) return;
  final found = await db.collection('usersByEmail').doc(email).get();
  if (!context.mounted) return;
  if (!found.exists) {
    snack(context, '$email has not signed in to Intern Hub yet');
    return;
  }
  final other = found.data()!;
  final otherUid = other['uid'] as String;
  final otherName = (other['name'] ?? email).toString();
  if (otherUid == me.uid) return;

  final members = [me.uid, otherUid]..sort();
  final id = members.join('_');
  final ref = db.collection('chats').doc(id);
  if (!(await ref.get()).exists) {
    await ref.set({
      'group': false,
      'name': '',
      'admin': me.uid,
      'members': members,
      'names': {me.uid: await myDisplayName(), otherUid: otherName},
      'last': '',
      'lastBy': me.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
  if (!context.mounted) return;
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ChatPage(id: id, title: otherName, group: false, admin: me.uid)),
  );
}

Future<void> newGroup(BuildContext context) async {
  final nameCtl = TextEditingController();
  final emailsCtl = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('New group'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtl,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Group name'),
          ),
          TextField(
            controller: emailsCtl,
            maxLines: 2,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Gmail addresses, comma separated'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Create')),
      ],
    ),
  );
  if (go != true || !context.mounted) return;

  final members = [me.uid];
  final names = <String, String>{me.uid: await myDisplayName()};
  final emails = emailsCtl.text
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();
  for (final e in emails) {
    final p = await db.collection('usersByEmail').doc(e).get();
    if (!context.mounted) return;
    if (!p.exists) {
      snack(context, '$e has not signed in to Intern Hub yet');
      return;
    }
    final uid = p.data()!['uid'] as String;
    if (uid == me.uid) continue;
    members.add(uid);
    names[uid] = (p.data()!['name'] ?? e).toString();
  }
  if (members.length < 2) {
    snack(context, 'Add at least one friend');
    return;
  }

  final name = nameCtl.text.trim().isEmpty ? 'Group' : nameCtl.text.trim();
  final ref = db.collection('chats').doc();
  await ref.set({
    'group': true,
    'name': name,
    'admin': me.uid,
    'members': members,
    'names': names,
    'last': '',
    'lastBy': me.uid,
    'updatedAt': FieldValue.serverTimestamp(),
  });
  if (!context.mounted) return;
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ChatPage(id: ref.id, title: name, group: true, admin: me.uid)),
  );
}

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.id,
    required this.title,
    required this.group,
    required this.admin,
  });

  final String id;
  final String title;
  final bool group;
  final String admin;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  String error = '';

  CollectionReference<Map<String, dynamic>> get messages =>
      db.collection('chats').doc(widget.id).collection('messages');

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    input.clear();
    try {
      await messages.add({
        'uid': me.uid,
        'name': await myDisplayName(),
        'text': text,
        'handover': false,
        'at': FieldValue.serverTimestamp(),
      });
      await db.collection('chats').doc(widget.id).update({
        'last': text.length > 80 ? text.substring(0, 80) : text,
        'lastBy': me.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      setState(() => error = '');
    } catch (e) {
      input.text = text;
      setState(() => error = 'Not sent: $e');
    }
  }

  Future<void> addMember() async {
    final email = await askEmail(context, 'Add by Gmail');
    if (email == null || !mounted) return;
    final p = await db.collection('usersByEmail').doc(email).get();
    if (!mounted) return;
    if (!p.exists) {
      snack(context, '$email has not signed in yet');
      return;
    }
    final uid = p.data()!['uid'] as String;
    final name = (p.data()!['name'] ?? email).toString();
    try {
      await db.collection('chats').doc(widget.id).update({
        'members': FieldValue.arrayUnion([uid]),
        'names.$uid': name,
      });
      if (mounted) snack(context, '$name added');
    } catch (e) {
      if (mounted) snack(context, 'Not added: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.group && widget.admin == me.uid;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.person_add),
              tooltip: 'Add member',
              onPressed: addMember,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: messages.orderBy('at').limitToLast(100).snapshots(),
              builder: (context, snap) {
                if (snap.hasError) return Center(child: Text('Problem: ${snap.error}'));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs.reversed.toList();
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(8),
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final m = docs[i].data();
                    final mine = m['uid'] == me.uid;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFFD8F5C8) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!mine)
                              Text(m['name']?.toString() ?? '',
                                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
                            Text(m['text']?.toString() ?? ''),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(error, style: const TextStyle(color: Colors.red)),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        hintText: 'Message (no patient names)',
                        counterText: '',
                      ),
                      onSubmitted: (_) => send(),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.send), onPressed: send),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

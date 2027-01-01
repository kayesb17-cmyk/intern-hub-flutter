import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

import 'main.dart';

class FoundContact {
  FoundContact({required this.uid, required this.name, required this.phone});

  final String uid;
  final String name;
  final String phone;
}

// Turns "017xx-xxxxxx", "+88017xx..." or "00880..." into "8801xxxxxxxxx".
String? normalizeBdPhone(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.length == 11 && d.startsWith('01')) d = '880${d.substring(1)}';
  return (d.length == 13 && d.startsWith('8801')) ? d : null;
}

// Reads the phone contacts and returns the ones that already use Intern Hub.
Future<List<FoundContact>> findContactsOnApp() async {
  final granted = await FlutterContacts.requestPermission(readonly: true);
  if (!granted) throw 'Contacts permission was not granted';

  final contacts = await FlutterContacts.getContacts(withProperties: true);
  final phones = <String>{};
  for (final c in contacts) {
    for (final p in c.phones) {
      final n = normalizeBdPhone(p.number);
      if (n != null) phones.add(n);
    }
  }

  final myUid = FirebaseAuth.instance.currentUser!.uid;
  final list = phones.toList();
  final found = <FoundContact>[];
  for (var i = 0; i < list.length; i += 30) {
    final chunk = list.sublist(i, min(i + 30, list.length));
    final snap = await db
        .collection('usersByPhone')
        .where(FieldPath.documentId, whereIn: chunk)
        .get();
    for (final d in snap.docs) {
      final uid = d.data()['uid'] as String;
      if (uid == myUid) continue;
      found.add(FoundContact(
        uid: uid,
        name: (d.data()['name'] ?? d.id).toString(),
        phone: d.id,
      ));
    }
  }
  found.sort((a, b) => a.name.compareTo(b.name));
  return found;
}

Future<void> openDirectChat(BuildContext context, FoundContact other) async {
  final myUid = me.uid;
  final members = [myUid, other.uid]..sort();
  final id = members.join('_');
  final ref = db.collection('chats').doc(id);
  if (!(await ref.get()).exists) {
    await ref.set({
      'group': false,
      'name': '',
      'admin': myUid,
      'members': members,
      'names': {myUid: await myDisplayName(), other.uid: other.name},
      'last': '',
      'lastBy': myUid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
  if (!context.mounted) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ChatPage(id: id, title: other.name, group: false, admin: myUid),
    ),
  );
}

// Bottom sheet opened by the + button on the Chats tab.
Future<void> chooseChat(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.alternate_email),
            title: const Text('Chat by Gmail'),
            onTap: () {
              Navigator.pop(sheet);
              startChat(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.contacts),
            title: const Text('From phone contacts'),
            subtitle: const Text('Only people who signed in with a phone number'),
            onTap: () {
              Navigator.pop(sheet);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ContactsPage()),
              );
            },
          ),
        ],
      ),
    ),
  );
}

class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  late final Future<List<FoundContact>> _future = findContactsOnApp();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contacts on Intern Hub')),
      body: FutureBuilder<List<FoundContact>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${snap.error}', textAlign: TextAlign.center),
              ),
            );
          }
          final people = snap.data ?? [];
          if (people.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'None of your contacts are on Intern Hub yet. Invite them to sign in with their phone number.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            children: [
              for (final p in people)
                ListTile(
                  leading: CircleAvatar(child: Text(p.name.isEmpty ? '?' : p.name[0].toUpperCase())),
                  title: Text(p.name),
                  subtitle: Text(p.phone),
                  onTap: () => openDirectChat(context, p),
                ),
            ],
          );
        },
      ),
    );
  }
}

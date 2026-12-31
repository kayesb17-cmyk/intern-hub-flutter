import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const String businessWhatsApp = '8801894895612';

class PhoneLoginPage extends StatefulWidget {
  const PhoneLoginPage({super.key});

  @override
  State<PhoneLoginPage> createState() => _PhoneLoginPageState();
}

class _PhoneLoginPageState extends State<PhoneLoginPage> {
  static const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final _rand = Random.secure();
  late final String _code;
  late final String _sessionId;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  String _status = 'Creating your code...';
  bool _ready = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _code = (1000 + _rand.nextInt(9000)).toString();
    _sessionId = List.generate(28, (_) => _chars[_rand.nextInt(_chars.length)]).join();
    _start();
  }

  Future<void> _start() async {
    try {
      final ref = FirebaseFirestore.instance.collection('phoneLogins').doc(_sessionId);
      await ref.set({
        'code': _code,
        'status': 'waiting',
        'createdAt': FieldValue.serverTimestamp(),
      });
      _sub = ref.snapshots().listen(_onUpdate, onError: (e) {
        _show('Connection problem: $e');
      });
      if (mounted) {
        setState(() {
          _ready = true;
          _status = 'Send the code on WhatsApp. We will sign you in automatically.';
        });
      }
    } catch (e) {
      _show('Could not create code: $e');
    }
  }

  Future<void> _onUpdate(DocumentSnapshot<Map<String, dynamic>> snap) async {
    final data = snap.data();
    if (data == null || _finished) return;
    if (data['status'] == 'done' && data['token'] is String) {
      _finished = true;
      await _sub?.cancel();
      try {
        await FirebaseAuth.instance.signInWithCustomToken(data['token'] as String);
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      } catch (e) {
        _finished = false;
        _show('Sign-in failed: $e');
      }
    } else if (data['status'] == 'expired') {
      _finished = true;
      await _sub?.cancel();
      _show('This code expired. Go back and try again.');
    }
  }

  void _show(String text) {
    if (mounted) {
      setState(() {
        _status = text;
        _ready = false;
      });
    }
  }

  Future<void> _openWhatsApp() async {
    final text = Uri.encodeComponent('VERIFY $_code');
    final uri = Uri.parse('https://wa.me/$businessWhatsApp?text=$text');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) _show('Could not open WhatsApp. Make sure it is installed.');
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in with phone')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Your code'),
              const SizedBox(height: 8),
              Text(
                _code,
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold, letterSpacing: 8),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _ready ? _openWhatsApp : null,
                icon: const Icon(Icons.chat),
                label: const Text('Send code on WhatsApp'),
              ),
              const SizedBox(height: 24),
              Text(_status, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

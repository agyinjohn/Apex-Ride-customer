import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Phone number, then 6-digit code. New numbers are registered automatically.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _devCode;

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      _devCode = await context.read<Session>().requestOtp(_phone.text);
      setState(() => _codeSent = true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    try {
      await context.read<Session>().verifyOtp(_phone.text, _code.text);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Brand.accent, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.north_east, color: Colors.white),
                ),
                const SizedBox(width: 12),
                const Text('Apex Ride', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 32),
              Text(_codeSent ? 'Enter the 6-digit code' : "Let's go places.\nWhat's your number?", style: AppText.display),
              const SizedBox(height: 8),
              Text(_codeSent ? 'We sent it by SMS to ${_phone.text}' : 'We will text you a code to sign in.',
                  style: TextStyle(fontSize: 16, color: textMuted(context))),
              const SizedBox(height: 28),
              if (!_codeSent)
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  autofocus: true,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(prefixText: '🇬🇭  +233  ', hintText: '24 123 4567'),
                )
              else ...[
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 12),
                  decoration: const InputDecoration(counterText: '', hintText: '000000'),
                  onChanged: (v) {
                    if (v.length == 6) _verify();
                  },
                ),
                if (_devCode != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Development code: $_devCode', style: TextStyle(color: textMuted(context))),
                  ),
                TextButton(onPressed: _busy ? null : () => setState(() => _codeSent = false), child: const Text('Change number')),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : (_codeSent ? _verify : _send),
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(_codeSent ? 'Verify' : 'Continue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'common.dart';

/// Who receives a parcel. Sent with the delivery request.
class Recipient {
  const Recipient({required this.name, required this.phone, this.note = ''});
  final String name, phone, note;

  Map<String, dynamic> toJson() => {'recipientName': name, 'recipientPhone': phone, if (note.isNotEmpty) 'note': note};
}

/// Accepts 024 123 4567, 24 123 4567, +233 24 123 4567 or 233241234567 (Ghana mobile numbers).
bool isGhanaPhone(String raw) {
  var d = raw.replaceAll(RegExp(r'[^\d+]'), '');
  if (d.startsWith('+233')) {
    d = d.substring(4);
  } else if (d.startsWith('233')) {
    d = d.substring(3);
  } else if (d.startsWith('0')) {
    d = d.substring(1);
  }
  return RegExp(r'^[235]\d{8}$').hasMatch(d);
}

Future<Recipient?> showRecipientSheet(BuildContext context, {Recipient? initial}) => showModalBottomSheet<Recipient>(
      context: context,
      isScrollControlled: true,
      builder: (_) => RecipientSheet(initial: initial),
    );

class RecipientSheet extends StatefulWidget {
  const RecipientSheet({super.key, this.initial});
  final Recipient? initial;

  @override
  State<RecipientSheet> createState() => _RecipientSheetState();
}

class _RecipientSheetState extends State<RecipientSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _phone = TextEditingController(text: widget.initial?.phone);
  late final _note = TextEditingController(text: widget.initial?.note);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, Recipient(name: _name.text.trim(), phone: _phone.text.trim(), note: _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SheetHandle(),
              const Text('Who is receiving it?', style: AppText.headline),
              const SizedBox(height: 6),
              Text('We text them a code when the parcel is collected. The courier needs that code to hand it over.',
                  style: TextStyle(fontSize: 15, color: textMuted(context))),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                autofocus: widget.initial == null,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'Recipient name', prefixIcon: Icon(Icons.person_outline)),
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter their name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d+ ]'))],
                decoration: const InputDecoration(hintText: 'Phone number, e.g. 024 123 4567', prefixIcon: Icon(Icons.phone_outlined)),
                validator: (v) => isGhanaPhone(v ?? '') ? null : 'Enter a Ghana phone number',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                maxLength: 200,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'What is it, and any instructions (optional)',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(onPressed: _save, child: const Text('Continue')),
            ]),
          ),
        ),
      );
}

import 'package:flutter/material.dart';

import '../models/visit.dart';
import '../sync/sync_engine.dart';
import 'theme.dart';

/// Screen 2: Fast, field-friendly form for logging a shop visit offline-first.
class LogVisitScreen extends StatefulWidget {
  const LogVisitScreen({super.key, required this.controller});

  final VisitSyncController controller;

  @override
  State<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends State<LogVisitScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _shopNameController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  VisitOutcome? _selectedOutcome;
  bool _outcomeMissing = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _shopNameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    final hasOutcome = _selectedOutcome != null;
    if (!hasOutcome) {
      setState(() => _outcomeMissing = true);
    }
    if (!formValid || !hasOutcome) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      final visit = await widget.controller.logVisit(
        shopName: _shopNameController.text,
        outcome: _selectedOutcome!,
        note: _noteController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop<Visit>(visit);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save visit: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log Shop Visit')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Shop name',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('shop_name_field'),
                  controller: _shopNameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Sharma General Store',
                    prefixIcon: Icon(Icons.storefront_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Enter the shop name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                const Text(
                  'Outcome',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children:
                      VisitOutcome.values.map((outcome) {
                        final isSelected = _selectedOutcome == outcome;
                        return ChoiceChip(
                          key: Key('outcome_${outcome.key}'),
                          label: Text(outcome.label),
                          selected: isSelected,
                          showCheckmark: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _selectedOutcome = outcome;
                              _outcomeMissing = false;
                            });
                          },
                        );
                      }).toList(),
                ),
                if (_outcomeMissing) ...<Widget>[
                  const SizedBox(height: 8),
                  const Text(
                    'Select a visit outcome',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFFB3261E),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'Note (optional)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('visit_note_field'),
                  controller: _noteController,
                  maxLines: 4,
                  minLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText:
                        'Stock notes, next order date, or owner feedback...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3F2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: <Widget>[
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Saved directly to your phone first. Nothing is lost if signal drops — sync runs automatically.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF1F4544),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.cardBorder)),
          ),
          child: FilledButton.icon(
            key: const Key('save_visit_button'),
            onPressed: _isSaving ? null : _submit,
            icon:
                _isSaving
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : const Icon(Icons.check_rounded),
            label: Text(_isSaving ? 'Saving...' : 'Save Visit'),
          ),
        ),
      ),
    );
  }
}

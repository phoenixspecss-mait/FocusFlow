import 'package:FocusFlow/services/database/database_service.dart';
import 'package:FocusFlow/views/widgets/entry_surface.dart';
import 'package:FocusFlow/views/widgets/focusflow_wordmark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef ProfileDetails = ({String name, String? phoneNumber});

Future<bool> promptForMissingProfileDetails(
  BuildContext context, {
  required DatabaseService database,
  required String ownerUserId,
  String? verifiedPhoneNumber,
}) async {
  final Map<String, dynamic> profile;
  try {
    profile = await database.getUserProfile(ownerUserId: ownerUserId);
  } catch (_) {
    return false;
  }

  final storedName = profile['name'];
  final name = storedName is String ? storedName.trim() : '';
  if (name.isNotEmpty ||
      !context.mounted ||
      ModalRoute.of(context)?.isCurrent == false) {
    return false;
  }

  final details = await showProfileDetailsDialog(
    context,
    initialDetails: (
      name: name,
      phoneNumber: profile['phoneNumber']?.toString() ?? verifiedPhoneNumber,
    ),
    isSetup: true,
    save: (details) => database.updateProfileDetails(
      ownerUserId: ownerUserId,
      name: details.name,
      phoneNumber: details.phoneNumber,
    ),
  );
  return details != null;
}

Future<ProfileDetails?> showProfileDetailsDialog(
  BuildContext context, {
  required ProfileDetails initialDetails,
  required Future<void> Function(ProfileDetails) save,
  bool isSetup = false,
}) {
  return showDialog<ProfileDetails>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProfileDetailsDialog(
      initialDetails: initialDetails,
      save: save,
      isSetup: isSetup,
    ),
  );
}

class _ProfileDetailsDialog extends StatefulWidget {
  const _ProfileDetailsDialog({
    required this.initialDetails,
    required this.save,
    required this.isSetup,
  });

  final ProfileDetails initialDetails;
  final Future<void> Function(ProfileDetails) save;
  final bool isSetup;

  @override
  State<_ProfileDetailsDialog> createState() => _ProfileDetailsDialogState();
}

class _ProfileDetailsDialogState extends State<_ProfileDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialDetails.name);
  late final _phone = TextEditingController(
    text: widget.initialDetails.phoneNumber,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _validatePhone(String? input) {
    final phone = input?.trim() ?? '';
    if (phone.isEmpty) return null;
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^\+?[\d ().-]+$').hasMatch(phone) ||
        digits.length < 7 ||
        digits.length > 15) {
      return 'Enter a valid phone number.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final phone = _phone.text.trim();
    final details = (
      name: _name.text.trim(),
      phoneNumber: phone.isEmpty ? null : phone,
    );
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.save(details);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn’t save your profile. Please try again.';
        });
      }
      return;
    }

    if (mounted) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(details);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = EntryPalette.accent;
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(13)),
    );

    final title = widget.isSetup ? 'Set up your profile' : 'Edit profile';
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        semanticLabel: title,
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        contentPadding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        content: SizedBox(
          width: 365,
          child: GlassSurface(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const FocusFlowMark(size: 53),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 17),
                  Form(
                    key: _formKey,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.isSetup) ...[
                            const Text(
                              'Add a name so FocusFlow knows what to call you.',
                            ),
                            const SizedBox(height: 18),
                          ],
                          TextFormField(
                            controller: _name,
                            enabled: !_saving,
                            autofillHints: const [AutofillHints.name],
                            textCapitalization: TextCapitalization.words,
                            keyboardType: TextInputType.name,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Name',
                              prefixIcon: Icon(Icons.badge_outlined),
                              border: border,
                            ),
                            validator: (input) =>
                                (input?.trim().isEmpty ?? true)
                                ? 'Enter your name.'
                                : null,
                          ),
                          const SizedBox(height: 13),
                          TextFormField(
                            controller: _phone,
                            enabled: !_saving,
                            autofillHints: const [
                              AutofillHints.telephoneNumber,
                            ],
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _save(),
                            decoration: const InputDecoration(
                              labelText: 'Phone number (optional)',
                              prefixIcon: Icon(Icons.phone_outlined),
                              border: border,
                            ),
                            validator: _validatePhone,
                          ),
                          if (_error case final error?) ...[
                            const SizedBox(height: 12),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                error,
                                style: TextStyle(color: colors.error),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: 8,
                    overflowSpacing: 6,
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(foregroundColor: accent),
                        child: Text(widget.isSetup ? 'Later' : 'Cancel'),
                      ),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        style: EntryPalette.primaryButton(
                          context,
                          loading: _saving,
                          minHeight: 48,
                        ),
                        child: _saving
                            ? const Text('Saving…')
                            : const Text('Save profile'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

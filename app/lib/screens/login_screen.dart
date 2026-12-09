import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _rememberCredentials = true;
  bool _didPrefillFromStorage = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    _applySavedIfNeeded(appState);
  }

  void _applySavedIfNeeded(AppState appState) {
    if (_didPrefillFromStorage) return;
    if (appState.savedLoginIdentifier.isNotEmpty) {
      _didPrefillFromStorage = true;
      _rememberCredentials = appState.rememberLoginCredentials;
      if (_identifierController.text.isEmpty) {
        _identifierController.text = appState.savedLoginIdentifier;
      }
      if (_passwordController.text.isEmpty) {
        _passwordController.text = appState.savedLoginPasscode;
      }
    }
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final err = await context.read<AppState>().signIn(
          _identifierController.text,
          _passwordController.text,
          rememberCredentials: _rememberCredentials,
        );

    if (err == null) {
      TextInput.finishAutofillContext(shouldSave: _rememberCredentials);
    }

    if (mounted) {
      setState(() {
        _isSubmitting = false;
        _errorMessage = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    _applySavedIfNeeded(appState);
    final savedAccounts = appState.savedLoginAccounts;

    return Scaffold(
      backgroundColor: InstitutionalTheme.creamBackground,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 440),
            decoration: BoxDecoration(
              color: InstitutionalTheme.creamCard,
              border: Border.all(color: InstitutionalTheme.primaryNavy, width: 1.5),
              borderRadius: BorderRadius.circular(3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Formal Institutional Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
                  decoration: BoxDecoration(
                    color: InstitutionalTheme.primaryNavy,
                    border: Border(
                      bottom: BorderSide(color: InstitutionalTheme.goldAccent, width: 3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: InstitutionalTheme.goldAccent.withOpacity(0.14),
                          border: Border.all(color: InstitutionalTheme.goldAccent, width: 1.5),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Icon(
                          Icons.account_balance,
                          color: InstitutionalTheme.goldAccent,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'MEETING TRACKER',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: InstitutionalTheme.creamBackground,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Office of the Secretariat • Institutional Access Portal',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: InstitutionalTheme.goldLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(28),
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'SIGN IN TO YOUR ACCOUNT',
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: InstitutionalTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Enter your Admin-issued institutional email or username and passcode to access the ledger.',
                          style: TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                        ),
                        const SizedBox(height: 18),

                        if (savedAccounts.isNotEmpty) ...[
                          Text(
                            'SAVED CREDENTIALS ON THIS DEVICE:',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: InstitutionalTheme.primaryNavy,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: savedAccounts.map((acc) {
                              final id = acc['identifier'] ?? '';
                              return InputChip(
                                visualDensity: VisualDensity.compact,
                                backgroundColor: InstitutionalTheme.creamSurface,
                                side: const BorderSide(color: InstitutionalTheme.borderLedger),
                                avatar: Icon(Icons.person, size: 15, color: InstitutionalTheme.primaryNavy),
                                label: Text(
                                  id,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _identifierController.text = id;
                                    _passwordController.text = acc['passcode'] ?? '';
                                    _rememberCredentials = true;
                                  });
                                },
                                onDeleted: () => appState.removeSavedLoginAccount(id),
                                deleteIconColor: InstitutionalTheme.textMuted,
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 14),
                        ],

                        if (_errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: InstitutionalTheme.bgEliminated,
                              border: Border.all(color: InstitutionalTheme.statusEliminated),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline, color: InstitutionalTheme.statusEliminated, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: InstitutionalTheme.statusEliminated,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        TextField(
                          controller: _identifierController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username, AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'Email / Username *',
                            hintText: 'e.g. member@institution.gov',
                            prefixIcon: Icon(Icons.person_outline, size: 18),
                          ),
                        ),
                        const SizedBox(height: 16),

                        TextField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => _submitLogin(),
                          decoration: InputDecoration(
                            labelText: 'Passcode / Password *',
                            prefixIcon: const Icon(Icons.lock_outline, size: 18),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        InkWell(
                          borderRadius: BorderRadius.circular(2),
                          onTap: () {
                            final next = !_rememberCredentials;
                            setState(() => _rememberCredentials = next);
                            appState.setRememberLoginCredentials(next);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: Checkbox(
                                    value: _rememberCredentials,
                                    activeColor: InstitutionalTheme.primaryNavy,
                                    onChanged: (val) {
                                      final next = val ?? true;
                                      setState(() => _rememberCredentials = next);
                                      appState.setRememberLoginCredentials(next);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Save email / username & passcode for next login',
                                    style: TextStyle(fontSize: 12, color: InstitutionalTheme.textDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        SizedBox(
                          height: 46,
                          child: ElevatedButton.icon(
                            onPressed: _isSubmitting ? null : _submitLogin,
                            icon: _isSubmitting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.login, size: 18),
                            label: Text(
                              _isSubmitting ? 'VERIFYING CREDENTIALS...' : 'SIGN IN TO DOCKET',
                              style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.7),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: InstitutionalTheme.creamSurface,
                            border: Border.all(color: InstitutionalTheme.borderLedger),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: const Text(
                            'Credentials are provisioned and managed exclusively by the Institutional Administrator.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted),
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
    );
  }
}

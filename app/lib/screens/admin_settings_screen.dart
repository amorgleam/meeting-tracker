import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import '../models/app_settings_model.dart';
import '../models/connected_device_model.dart';
import '../sync/sync_service.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  late TextEditingController _serverUrlController;
  late TextEditingController _orgNameController;
  late TextEditingController _orgSubtitleController;
  late TextEditingController _primaryHexController;
  late TextEditingController _accentHexController;
  final TextEditingController _newAdminPwController = TextEditingController();
  final TextEditingController _confirmAdminPwController = TextEditingController();
  final FocusNode _orgNameFocus = FocusNode();
  final FocusNode _orgSubtitleFocus = FocusNode();
  final FocusNode _primaryHexFocus = FocusNode();
  final FocusNode _accentHexFocus = FocusNode();
  bool _isSyncingCloudSettings = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppState>().settings;
    _serverUrlController = TextEditingController(text: settings.serverUrl);
    _orgNameController = TextEditingController(text: settings.organizationName);
    _orgSubtitleController = TextEditingController(text: settings.organizationSubtitle);
    _primaryHexController = TextEditingController(text: settings.primaryColorHex);
    _accentHexController = TextEditingController(text: settings.accentColorHex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AppState>().isAdmin) {
        context.read<AppState>().refreshConnectedDevices();
        context.read<AppState>().refreshLastDeletedMeeting();
      }
    });
  }

  @override
  void dispose() {
    _serverUrlController.dispose();
    _orgNameController.dispose();
    _orgSubtitleController.dispose();
    _primaryHexController.dispose();
    _accentHexController.dispose();
    _newAdminPwController.dispose();
    _confirmAdminPwController.dispose();
    _orgNameFocus.dispose();
    _orgSubtitleFocus.dispose();
    _primaryHexFocus.dispose();
    _accentHexFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final settings = appState.settings;
    if (!_orgNameFocus.hasFocus && _orgNameController.text != settings.organizationName) {
      _orgNameController.text = settings.organizationName;
    }
    if (!_orgSubtitleFocus.hasFocus && _orgSubtitleController.text != settings.organizationSubtitle) {
      _orgSubtitleController.text = settings.organizationSubtitle;
    }
    if (!_primaryHexFocus.hasFocus && _primaryHexController.text != settings.primaryColorHex) {
      _primaryHexController.text = settings.primaryColorHex;
    }
    if (!_accentHexFocus.hasFocus && _accentHexController.text != settings.accentColorHex) {
      _accentHexController.text = settings.accentColorHex;
    }

    if (!appState.isAdmin) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: InstitutionalTheme.creamCard,
            border: Border.all(color: InstitutionalTheme.borderLedger),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 36, color: InstitutionalTheme.primaryNavy),
              const SizedBox(height: 12),
              Text(
                'ADMINISTRATOR ACCESS REQUIRED',
                style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: InstitutionalTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Settings, theme customization, letterhead branding, and server configuration are restricted to the Admin account.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
              ),
            ],
          ),
        ),
      );
    }

    final isMobile = MediaQuery.of(context).size.width < 640;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14 : 24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 16 : 24, vertical: 18),
                decoration: BoxDecoration(
                  color: InstitutionalTheme.primaryNavy,
                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(3), topRight: Radius.circular(3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.admin_panel_settings, color: InstitutionalTheme.goldAccent, size: 26),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ADMINISTRATIVE GOVERNANCE & PROTOCOL CONFIGURATION',
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: InstitutionalTheme.creamBackground,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Enforce institutional rules, synchronization endpoints and role authorizations',
                            style: TextStyle(fontSize: 11.5, color: InstitutionalTheme.goldLight),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Container(
                padding: EdgeInsets.all(isMobile ? 16 : 28),
                decoration: BoxDecoration(
                  color: InstitutionalTheme.creamCard,
                  border: Border.all(color: InstitutionalTheme.borderLedger),
                  borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(3), bottomRight: Radius.circular(3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // REQUIREMENT 7: MAIN TASK COMPLETION RULE
                    Text(
                      'MAIN TASK COMPLETION RULE',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Determines institutional prerequisites before a main docket task can be transitioned to "Completed". Stored and replicated across all synchronized devices.',
                      style: TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                    ),
                    const SizedBox(height: 14),

                    // Mode A: Strict (Default)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: settings.completionRule == CompletionRuleMode.strict ? InstitutionalTheme.creamSurface : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(3),
                          side: BorderSide(
                            color: settings.completionRule == CompletionRuleMode.strict ? InstitutionalTheme.primaryNavy : InstitutionalTheme.borderLedger,
                            width: settings.completionRule == CompletionRuleMode.strict ? 1.5 : 1,
                          ),
                        ),
                        child: RadioListTile<CompletionRuleMode>(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          value: CompletionRuleMode.strict,
                          groupValue: settings.completionRule,
                          onChanged: appState.isAdmin
                              ? (val) {
                                  if (val != null) appState.updateCompletionRule(val);
                                }
                              : null,
                          title: Text(
                            'MODE A: STRICT (DEFAULT INSTITUTIONAL MANDATE)',
                            style: TextStyle(fontFamily: 'serif', fontSize: 13.5, fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
                          ),
                          subtitle: const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              'A main task with subtasks can be set to "Completed" ONLY when ALL its subtasks are Completed. Subtasks marked Eliminated or Pending will prevent completion.',
                              style: TextStyle(fontSize: 12, color: InstitutionalTheme.textBody),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Mode B: Relaxed
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Material(
                        color: settings.completionRule == CompletionRuleMode.relaxed ? InstitutionalTheme.creamSurface : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(3),
                          side: BorderSide(
                            color: settings.completionRule == CompletionRuleMode.relaxed ? InstitutionalTheme.primaryNavy : InstitutionalTheme.borderLedger,
                            width: settings.completionRule == CompletionRuleMode.relaxed ? 1.5 : 1,
                          ),
                        ),
                        child: RadioListTile<CompletionRuleMode>(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          value: CompletionRuleMode.relaxed,
                          groupValue: settings.completionRule,
                          onChanged: appState.isAdmin
                              ? (val) {
                                  if (val != null) appState.updateCompletionRule(val);
                                }
                              : null,
                          title: Text(
                            'MODE B: RELAXED (PERMISSIVE RESOLUTION)',
                            style: TextStyle(fontFamily: 'serif', fontSize: 13.5, fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
                          ),
                          subtitle: const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              'Allowed when EVERY subtask is either Completed or Eliminated, with AT LEAST ONE Completed. Allows completion when minor non-viable subtasks were formally cancelled.',
                              style: TextStyle(fontSize: 12, color: InstitutionalTheme.textBody),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Override Explanation Box
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: InstitutionalTheme.bgOverride,
                        border: Border.all(color: InstitutionalTheme.statusOverride.withOpacity(0.5)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.gavel, size: 16, color: InstitutionalTheme.statusOverride),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'EXECUTIVE OVERRIDE ("FORCE COMPLETE") PRIVILEGE',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color: InstitutionalTheme.statusOverride,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 6),
                          Text(
                            'An Admin or Secretary can invoke "Force Complete" on a main task regardless of subtask states. Requires a mandatory recorded justification, prompts a confirmation dialog, and is visibly branded "Completed by override" in all docket views, PDF/Excel exports, and the tamper-evident activity log.',
                            style: TextStyle(fontSize: 12, color: Color(0xFF4C1D95)),
                          ),
                        ],
                      ),
                    ),

                    if (appState.isAdmin) ...[
                      const SizedBox(height: 28),
                      const Divider(),
                      const SizedBox(height: 24),

                      // ADMIN ACCOUNT PASSWORD CONTROL (STRICTLY ADMIN ONLY)
                      Text(
                        'ADMINISTRATOR PASSWORD & ACCOUNT SECURITY',
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: InstitutionalTheme.primaryNavy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Signed in as Admin (${appState.currentUserEmail}). Only Admin can edit the Admin password or Member account passwords (via Members Roster).',
                        style: const TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final pw1 = TextField(
                            controller: _newAdminPwController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'New Admin Password',
                              hintText: 'Minimum 4 characters',
                            ),
                          );
                          final pw2 = TextField(
                            controller: _confirmAdminPwController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Confirm Admin Password',
                            ),
                          );
                          final updateBtn = ElevatedButton.icon(
                            onPressed: () async {
                              final pw = _newAdminPwController.text.trim();
                              final conf = _confirmAdminPwController.text.trim();
                              if (pw.length < 4) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Admin password must be at least 4 characters.'),
                                    backgroundColor: InstitutionalTheme.statusEliminated,
                                  ),
                                );
                                return;
                              }
                              if (pw != conf) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Passwords do not match.'),
                                    backgroundColor: InstitutionalTheme.statusEliminated,
                                  ),
                                );
                                return;
                              }
                              final err = await appState.changeAdminPassword(pw);
                              if (context.mounted) {
                                _newAdminPwController.clear();
                                _confirmAdminPwController.clear();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(err ?? 'Administrator password updated successfully.'),
                                    backgroundColor: err == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.primaryNavy,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.lock_reset, size: 16),
                            label: const Text('UPDATE ADMIN PASSWORD'),
                          );
                          if (constraints.maxWidth < 600) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                pw1,
                                const SizedBox(height: 10),
                                pw2,
                                const SizedBox(height: 12),
                                updateBtn,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: pw1),
                              const SizedBox(width: 12),
                              Expanded(child: pw2),
                              const SizedBox(width: 12),
                              updateBtn,
                            ],
                          );
                        },
                      ),
                    ],

                    const SizedBox(height: 28),
                    const Divider(),
                    const SizedBox(height: 24),

                    // INSTITUTIONAL THEME COLOR PALETTE
                    Text(
                      'INSTITUTIONAL THEME COLOR PALETTE',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Select from verified classic institutional palettes. Changes reflect immediately across all screens and PDF exports.',
                      style: TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                    ),
                    const SizedBox(height: 14),

                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: InstitutionalTheme.presetPalettes.map((palette) {
                        final isSelected = settings.themePaletteName == palette['name'];
                        final primColor = InstitutionalTheme.parseHex(palette['primary'], InstitutionalTheme.primaryNavy);
                        final accColor = InstitutionalTheme.parseHex(palette['accent'], InstitutionalTheme.goldAccent);

                        return InkWell(
                          onTap: () {
                            _primaryHexController.text = palette['primary']!;
                            _accentHexController.text = palette['accent']!;
                            appState.updateSettings(
                              settings.copyWith(
                                primaryColorHex: palette['primary'],
                                accentColorHex: palette['accent'],
                                themePaletteName: palette['name'],
                              ),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Theme switched to ${palette['name']}'),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(3),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.white : InstitutionalTheme.creamSurface,
                              border: Border.all(
                                color: isSelected ? primColor : InstitutionalTheme.borderLedger,
                                width: isSelected ? 2 : 1,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: primColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: accColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    palette['name']!,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                      color: isSelected ? primColor : InstitutionalTheme.textDark,
                                    ),
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 6),
                                  Icon(Icons.check_circle, size: 14, color: primColor),
                                ],
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final primField = TextField(
                          controller: _primaryHexController,
                          focusNode: _primaryHexFocus,
                          decoration: const InputDecoration(
                            labelText: 'Primary Color Hex (e.g. #1F3A5F)',
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        );
                        final accField = TextField(
                          controller: _accentHexController,
                          focusNode: _accentHexFocus,
                          decoration: const InputDecoration(
                            labelText: 'Accent Color Hex (e.g. #B8923A)',
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        );
                        final applyBtn = ElevatedButton(
                          onPressed: () {
                            final prim = _primaryHexController.text.trim();
                            final acc = _accentHexController.text.trim();
                            appState.updateSettings(
                              settings.copyWith(
                                primaryColorHex: prim.isNotEmpty ? prim : settings.primaryColorHex,
                                accentColorHex: acc.isNotEmpty ? acc : settings.accentColorHex,
                                themePaletteName: 'Custom Palette',
                              ),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Custom palette applied.')),
                            );
                          },
                          child: const Text('APPLY HEX'),
                        );
                        if (constraints.maxWidth < 540) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              primField,
                              const SizedBox(height: 10),
                              accField,
                              const SizedBox(height: 10),
                              applyBtn,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: primField),
                            const SizedBox(width: 10),
                            Expanded(child: accField),
                            const SizedBox(width: 10),
                            applyBtn,
                          ],
                        );
                      },
                    ),

                    if (appState.isAdmin) ...[
                      const SizedBox(height: 28),
                      const Divider(),
                      const SizedBox(height: 24),

                      // ORGANIZATION LETTERHEAD & PDF BRANDING (ADMIN ONLY - HIDDEN FROM MEMBERS)
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'OFFICIAL ORGANIZATION LETTERHEAD & PDF BANNER',
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: InstitutionalTheme.primaryNavy,
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: _isSyncingCloudSettings
                                ? null
                                : () async {
                                    setState(() => _isSyncingCloudSettings = true);
                                    appState.updateSettings(
                                      settings.copyWith(
                                        organizationName: _orgNameController.text.trim().isNotEmpty
                                            ? _orgNameController.text.trim()
                                            : settings.organizationName,
                                        organizationSubtitle: _orgSubtitleController.text.trim(),
                                      ),
                                    );
                                    final err = await appState.syncAllAdminSettingsToCloud();
                                    if (!context.mounted) return;
                                    setState(() => _isSyncingCloudSettings = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          err ?? 'Theme, letterhead banner, header titles, and all records synced to every account & device!',
                                        ),
                                        backgroundColor: err == null
                                            ? InstitutionalTheme.statusCompleted
                                            : InstitutionalTheme.statusEliminated,
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                            label: Text(_isSyncingCloudSettings ? 'SYNCING...' : 'SYNC HEADER & THEME TO ALL DEVICES'),
                          ),
                        ],
                      ),
                    const SizedBox(height: 6),
                    const Text(
                      'Upload your organization high-resolution letterhead banner, customize alignment, and scale for formal PDF meeting proceedings and audit exports.',
                      style: TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                    ),
                    const SizedBox(height: 14),

                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Include Official Letterhead on PDF Exports', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        subtitle: const Text('When enabled, the header banner will be rendered prominently at the top of generated PDFs.', style: TextStyle(fontSize: 12)),
                        value: settings.enableLetterhead,
                        activeColor: InstitutionalTheme.primaryNavy,
                        onChanged: (val) {
                          appState.updateSettings(settings.copyWith(enableLetterhead: val));
                        },
                      ),
                    ),

                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final orgField = TextField(
                          controller: _orgNameController,
                          focusNode: _orgNameFocus,
                          decoration: const InputDecoration(labelText: 'Organization / Institution Name'),
                        );
                        final subField = TextField(
                          controller: _orgSubtitleController,
                          focusNode: _orgSubtitleFocus,
                          decoration: const InputDecoration(labelText: 'Department / Sub-header (e.g. Office of Secretariat)'),
                        );
                        void saveHeaders() {
                          appState.updateSettings(
                            settings.copyWith(
                              organizationName: _orgNameController.text.trim(),
                              organizationSubtitle: _orgSubtitleController.text.trim(),
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Organization letterhead titles saved.')),
                          );
                        }

                        if (constraints.maxWidth < 540) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              orgField,
                              const SizedBox(height: 10),
                              subField,
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: saveHeaders,
                                icon: const Icon(Icons.save, size: 16),
                                label: const Text('SAVE HEADER TITLES'),
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: orgField),
                            const SizedBox(width: 12),
                            Expanded(child: subField),
                            const SizedBox(width: 12),
                            IconButton(
                              icon: Icon(Icons.save, color: InstitutionalTheme.primaryNavy),
                              tooltip: 'Save Header Titles',
                              onPressed: saveHeaders,
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    if (settings.letterheadBase64 != null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: InstitutionalTheme.borderLedger),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'LETTERHEAD BANNER PREVIEW',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: InstitutionalTheme.creamSurface,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                  child: Text(
                                    'ALIGNMENT: ${settings.letterheadAlignment}',
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: InstitutionalTheme.textMuted),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              height: settings.letterheadHeight,
                              alignment: settings.letterheadAlignment == 'LEFT'
                                  ? Alignment.centerLeft
                                  : (settings.letterheadAlignment == 'RIGHT' ? Alignment.centerRight : Alignment.center),
                              decoration: BoxDecoration(
                                color: InstitutionalTheme.creamBackground,
                                border: Border.all(color: InstitutionalTheme.borderLedger, style: BorderStyle.solid),
                              ),
                              child: Image.memory(
                                base64Decode(settings.letterheadBase64!),
                                fit: settings.letterheadAlignment == 'FULL_WIDTH' ? BoxFit.fitWidth : BoxFit.contain,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Alignment selection
                            const Text('BANNER ALIGNMENT & SIZING:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: [
                                {'label': 'Full Width (Banner)', 'val': 'FULL_WIDTH'},
                                {'label': 'Center Aligned', 'val': 'CENTER'},
                                {'label': 'Left Aligned', 'val': 'LEFT'},
                                {'label': 'Right Aligned', 'val': 'RIGHT'},
                              ].map((opt) {
                                final isSel = settings.letterheadAlignment == opt['val'];
                                return ChoiceChip(
                                  label: Text(opt['label'] as String),
                                  selected: isSel,
                                  selectedColor: InstitutionalTheme.primaryNavy,
                                  labelStyle: TextStyle(
                                    color: isSel ? Colors.white : InstitutionalTheme.textDark,
                                    fontSize: 11,
                                    fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                  ),
                                  onSelected: (val) {
                                    if (val) {
                                      appState.updateSettings(settings.copyWith(letterheadAlignment: opt['val'] as String));
                                    }
                                  },
                                );
                              }).toList(),
                            ),

                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Text('Height: ${settings.letterheadHeight.toInt()} pt', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                Expanded(
                                  child: Slider(
                                    value: settings.letterheadHeight.clamp(40.0, 140.0),
                                    min: 40.0,
                                    max: 140.0,
                                    divisions: 10,
                                    label: '${settings.letterheadHeight.toInt()} pt',
                                    activeColor: InstitutionalTheme.primaryNavy,
                                    onChanged: (val) {
                                      appState.updateSettings(settings.copyWith(letterheadHeight: val));
                                    },
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 10),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _pickLetterheadImage(context, appState),
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('REPLACE BANNER IMAGE'),
                                ),
                                const SizedBox(width: 12),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                                  onPressed: () {
                                    appState.updateSettings(
                                      settings.copyWith(
                                        clearLetterhead: true,
                                        enableLetterhead: false,
                                      ),
                                      explicitClearLetterhead: true,
                                    );
                                  },
                                  icon: const Icon(Icons.delete_outline, size: 16),
                                  label: const Text('REMOVE LETTERHEAD'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: InstitutionalTheme.creamSurface,
                          border: Border.all(color: InstitutionalTheme.borderLedger, style: BorderStyle.solid),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final uploadBtn = ElevatedButton.icon(
                              onPressed: () => _pickLetterheadImage(context, appState),
                              icon: const Icon(Icons.upload_file, size: 16),
                              label: const Text('UPLOAD LETTERHEAD'),
                            );
                            final infoRow = Row(
                              children: [
                                const Icon(Icons.image_outlined, size: 32, color: InstitutionalTheme.textMuted),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'No Letterhead Uploaded',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: InstitutionalTheme.primaryNavy),
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'Upload a high-resolution PNG or JPG header graphic to brand your PDF outputs.',
                                        style: TextStyle(fontSize: 11.5, color: InstitutionalTheme.textBody),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                            if (constraints.maxWidth < 540) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  infoRow,
                                  const SizedBox(height: 12),
                                  uploadBtn,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: infoRow),
                                const SizedBox(width: 12),
                                uploadBtn,
                              ],
                            );
                          },
                        ),
                      ),
                    ],

                    const SizedBox(height: 28),
                    const Divider(),
                    const SizedBox(height: 24),

                    // SERVER AND SYNC CONFIGURATION
                    Text(
                      'SERVER & SYNC INFRASTRUCTURE',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'PostgreSQL + Fastify/Express Node.js cluster on Render with Cloudflare proxy and WebSocket stream.',
                      style: TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _serverUrlController,
                      decoration: InputDecoration(
                        labelText: 'Institutional Server Base URL',
                        hintText: 'https://meeting-tracker-api-kb6s.onrender.com',
                        suffixIcon: IconButton(
                          icon: Icon(Icons.save, color: InstitutionalTheme.primaryNavy),
                          onPressed: () {
                            appState.updateSettings(
                              settings.copyWith(serverUrl: _serverUrlController.text.trim()),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Server endpoint configuration saved.')),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: InstitutionalTheme.creamSurface,
                            border: Border.all(color: InstitutionalTheme.borderLedger),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: Text(
                            'DEVICE ID: ${settings.deviceId}',
                            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final enteredUrl = _serverUrlController.text.trim();
                            if (enteredUrl.isNotEmpty && enteredUrl != settings.serverUrl) {
                              appState.updateSettings(settings.copyWith(serverUrl: enteredUrl));
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Connecting to server and initiating sync...')),
                            );
                            final success = await SyncService.instance.sync();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(success ? 'Synchronization successful with server.' : 'Sync completed or server is offline/waking up.'),
                                  backgroundColor: success ? InstitutionalTheme.statusCompleted : InstitutionalTheme.primaryNavy,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('TRIGGER OUTBOX SYNC'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => appState.refreshConnectedDevices(),
                          icon: const Icon(Icons.devices, size: 16),
                          label: const Text('REFRESH DEVICES'),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 20),

                    // CONNECTED DEVICES PANEL
                    ValueListenableBuilder<List<ConnectedDevice>>(
                      valueListenable: SyncService.instance.connectedDevicesNotifier,
                      builder: (context, devices, _) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Text(
                                    'CONNECTED DEVICES (${devices.length})',
                                    style: TextStyle(
                                      fontFamily: 'serif',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: InstitutionalTheme.primaryNavy,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: devices.isNotEmpty ? const Color(0xFFE6F4EA) : InstitutionalTheme.creamSurface,
                                      border: Border.all(
                                        color: devices.isNotEmpty ? const Color(0xFF1E7E34) : InstitutionalTheme.borderLedger,
                                      ),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                    child: Text(
                                      devices.isNotEmpty ? 'REALTIME HUB ACTIVE' : 'WAITING FOR CONNECTION',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: devices.isNotEmpty ? const Color(0xFF1E7E34) : InstitutionalTheme.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Desktop, Android, and Web terminals actively connected or recently synchronized with the server.',
                              style: TextStyle(fontSize: 12, color: InstitutionalTheme.textBody),
                            ),
                            const SizedBox(height: 12),
                            if (devices.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: InstitutionalTheme.creamSurface,
                                  border: Border.all(color: InstitutionalTheme.borderLedger),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                                child: const Text(
                                  'No active connected devices reported yet. Click TRIGGER OUTBOX SYNC or REFRESH DEVICES to connect to your server.',
                                  style: TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                                ),
                              )
                            else
                              Container(
                                decoration: BoxDecoration(
                                  border: Border.all(color: InstitutionalTheme.borderLedger),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                                child: Column(
                                  children: devices.asMap().entries.map((entry) {
                                    final idx = entry.key;
                                    final dev = entry.value;
                                    final isSelf = dev.deviceId == settings.deviceId;
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: idx.isEven ? Colors.white : InstitutionalTheme.creamSurface,
                                        border: idx == 0
                                            ? null
                                            : const Border(top: BorderSide(color: InstitutionalTheme.borderLedger)),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            dev.platform.toLowerCase().contains('win')
                                                ? Icons.desktop_windows
                                                : (dev.platform.toLowerCase().contains('android')
                                                    ? Icons.phone_android
                                                    : Icons.language),
                                            size: 20,
                                            color: InstitutionalTheme.primaryNavy,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Text(
                                                      dev.deviceName,
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w700,
                                                        fontSize: 13,
                                                        color: InstitutionalTheme.textDark,
                                                      ),
                                                    ),
                                                    if (isSelf) ...[
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                        decoration: BoxDecoration(
                                                          color: InstitutionalTheme.primaryNavy,
                                                          borderRadius: BorderRadius.circular(2),
                                                        ),
                                                        child: const Text(
                                                          'THIS DEVICE',
                                                          style: TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 9,
                                                            fontWeight: FontWeight.bold,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'ID: ${dev.deviceId}  •  Platform: ${dev.platform}  •  User: ${dev.userName} (${dev.userRole})  •  IP: ${dev.ip}',
                                                  style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE6F4EA),
                                              border: Border.all(color: const Color(0xFF1E7E34)),
                                              borderRadius: BorderRadius.circular(2),
                                            ),
                                            child: Text(
                                              '${dev.transport.toUpperCase()} • ONLINE',
                                              style: const TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF1E7E34),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    ], // End if (appState.isAdmin)

                    const SizedBox(height: 28),
                    const Divider(),
                    const SizedBox(height: 20),

                    // UNDO DELETED LAST MEETING (ADMIN ONLY)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        border: Border.all(color: const Color(0xFFD97706).withOpacity(0.55)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final deletedMeeting = appState.lastDeletedMeeting;
                          final deletedLabel = deletedMeeting != null
                              ? 'Last deleted meeting ready to restore: "${deletedMeeting.title.isNotEmpty ? deletedMeeting.title : 'Official Session'}" (${deletedMeeting.meetingDate.toIso8601String().split('T').first})'
                              : 'No recently deleted last meeting waiting to be restored.';
                          final info = Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.restore_outlined, color: Color(0xFFB45309), size: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'UNDO DELETED LAST MEETING',
                                      style: TextStyle(
                                        fontFamily: 'serif',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF92400E),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      deletedLabel,
                                      style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textBody),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                          final undoBtn = ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFB45309),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: appState.canUndoDeleteLastMeeting
                                ? () async {
                                    final err = await appState.undoDeleteLastMeeting();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          err ?? 'Deleted last meeting and its docket records have been restored.',
                                        ),
                                        backgroundColor: err == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.statusEliminated,
                                      ),
                                    );
                                  }
                                : null,
                            icon: const Icon(Icons.undo, size: 16),
                            label: const Text('UNDO DELETE MEETING'),
                          );
                          if (constraints.maxWidth < 560) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                info,
                                const SizedBox(height: 12),
                                undoBtn,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: info),
                              const SizedBox(width: 12),
                              undoBtn,
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 16),

                    // DOCKET FRESH START RESET (ADMIN ONLY)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: InstitutionalTheme.bgEliminated,
                        border: Border.all(color: InstitutionalTheme.statusEliminated.withOpacity(0.4)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const info = Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.cleaning_services_outlined, color: InstitutionalTheme.statusEliminated, size: 22),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'FRESH START — CLEAR MEETINGS & TASKS (KEEP MEMBERS)',
                                      style: TextStyle(
                                        fontFamily: 'serif',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: InstitutionalTheme.statusEliminated,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'Removes all past meetings, tasks, subtasks, and docket activity logs from this device and the cloud server while keeping all enrolled Members and login accounts.',
                                      style: TextStyle(fontSize: 11.5, color: InstitutionalTheme.textBody),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                          final clearBtn = OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: InstitutionalTheme.statusEliminated,
                              side: const BorderSide(color: InstitutionalTheme.statusEliminated),
                            ),
                            onPressed: () => _confirmResetDocket(context, appState),
                            icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                            label: const Text('CLEAR DOCKET'),
                          );
                          if (constraints.maxWidth < 560) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                info,
                                const SizedBox(height: 12),
                                clearBtn,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              const Expanded(child: info),
                              const SizedBox(width: 12),
                              clearBtn,
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SESSION ACCOUNT: ${appState.settings.currentUserName}',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: InstitutionalTheme.primaryNavy),
                            ),
                            Text(
                              appState.isAdmin ? 'Administrator Privileges (Full Access)' : 'Member Privileges (Standard Operations)',
                              style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textMuted),
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          onPressed: () => appState.signOut(),
                          icon: const Icon(Icons.logout, size: 16, color: InstitutionalTheme.statusEliminated),
                          label: const Text('SIGN OUT', style: TextStyle(color: InstitutionalTheme.statusEliminated)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickLetterheadImage(BuildContext context, AppState appState) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg'],
      );

      if (file != null) {
        final bytes = await file.readAsBytes();

        if (bytes.isNotEmpty) {
          final base64Str = base64Encode(bytes);
          appState.updateSettings(
            appState.settings.copyWith(
              letterheadBase64: base64Str,
              enableLetterhead: true,
            ),
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Official letterhead image uploaded and configured for PDF exports.'),
                backgroundColor: InstitutionalTheme.statusCompleted,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error uploading image: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _confirmResetDocket(BuildContext context, AppState appState) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: InstitutionalTheme.creamCard,
        title: const Text(
          'CLEAR ALL MEETINGS & TASKS?',
          style: TextStyle(fontFamily: 'serif', fontSize: 15, color: InstitutionalTheme.statusEliminated, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'This will clear all past meetings, tasks, subtasks, and docket history locally and on the cloud server so you can start fresh.\n\nAll enrolled Members and user accounts will be kept untouched.',
          style: TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: InstitutionalTheme.statusEliminated, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final err = await appState.resetDocketKeepMembers();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err ?? 'Past meetings and tasks cleared. Ready for a fresh start (members preserved).'),
                    backgroundColor: err == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.primaryNavy,
                  ),
                );
              }
            },
            child: const Text('CLEAR & START FRESH'),
          ),
        ],
      ),
    );
  }
}

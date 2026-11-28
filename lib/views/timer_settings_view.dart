import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/services/timer_settings_service.dart';
import 'package:FocusFlow/services/settings_service.dart';
import 'package:FocusFlow/services/platform/focus_session_platform.dart';
import 'package:FocusFlow/views/widgets/skeleton_loader.dart';

class TimerSettingsView extends StatefulWidget {
  const TimerSettingsView({super.key});
  @override
  State<TimerSettingsView> createState() => _TimerSettingsViewState();
}

class _TimerSettingsViewState extends State<TimerSettingsView> {
  final _svc = TimerSettingsService.instance;

  int _focus = 25;
  int _short = 5;
  int _long = 15;
  bool _saving = false;
  bool _loaded = false;
  bool _changingFocusSettings = false;
  String? _audioName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (FocusSessionPlatform.supportsAudio) {
      try {
        _audioName = await FocusSessionPlatform.audioName();
      } catch (_) {
        // The optional audio control can still offer the picker.
      }
    }
    try {
      await _svc.load();
    } catch (_) {
      if (mounted) _showSettingsError('Could not load saved timer durations.');
    }
    if (!mounted) return;
    setState(() {
      _focus = _svc.settings.focusMinutes;
      _short = _svc.settings.shortBreakMinutes;
      _long = _svc.settings.longBreakMinutes;
      _loaded = true;
    });
  }

  Future<void> _updateFocusSettings(Future<void> Function() change) async {
    if (_changingFocusSettings) return;
    setState(() => _changingFocusSettings = true);
    try {
      await change();
    } on PlatformException catch (error) {
      if (mounted)
        _showSettingsError(
          error.message ?? 'Could not update this focus setting.',
        );
    } catch (_) {
      if (mounted) _showSettingsError('Could not update this focus setting.');
    } finally {
      if (mounted) setState(() => _changingFocusSettings = false);
    }
  }

  void _showSettingsError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildFocusControls() {
    return DecoratedBox(
      decoration: FF.panel(context, radius: 16),
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('Strict Focus'),
            subtitle: const Text(
              'Locks other tabs and asks before you pause or reset a running timer.',
            ),
            value: SettingsService.instance.strictFocus,
            onChanged: _changingFocusSettings
                ? null
                : (value) => _updateFocusSettings(
                    () => SettingsService.instance.setStrictFocus(value),
                  ),
          ),
          if (FocusSessionPlatform.supportsAudio)
            ListTile(
              leading: const Icon(Icons.music_note_outlined),
              title: const Text('Exit reminder audio'),
              subtitle: Text(
                _audioName ??
                    'Choose a file to play briefly when you try to leave',
              ),
              onTap: _changingFocusSettings
                  ? null
                  : () => _updateFocusSettings(() async {
                      final name = await FocusSessionPlatform.chooseAudio();
                      if (name != null && mounted)
                        setState(() => _audioName = name);
                    }),
              trailing: _audioName == null
                  ? const Icon(Icons.chevron_right_rounded)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Preview reminder audio',
                          icon: const Icon(Icons.play_arrow_rounded),
                          onPressed: _changingFocusSettings
                              ? null
                              : () => _updateFocusSettings(
                                  FocusSessionPlatform.previewAudio,
                                ),
                        ),
                        IconButton(
                          tooltip: 'Remove reminder audio',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: _changingFocusSettings
                              ? null
                              : () => _updateFocusSettings(() async {
                                  await FocusSessionPlatform.removeAudio();
                                  if (mounted)
                                    setState(() => _audioName = null);
                                }),
                        ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _svc.save(
        TimerSettings(
          focusMinutes: _focus,
          shortBreakMinutes: _short,
          longBreakMinutes: _long,
        ),
      );
    } catch (_) {
      if (mounted) _showSettingsError('Could not save the timer durations.');
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Settings saved!'),
          backgroundColor: FF.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(12),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FocusFlowScaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text('Timer Settings', style: FF.display(25)),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: FF.accent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: !_loaded
          ? const TimerSettingsSkeleton()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoCard(),
                  const SizedBox(height: 16),
                  _buildFocusControls(),
                  const SizedBox(height: 24),
                  _buildSliderCard(
                    label: 'Focus Duration',
                    value: _focus,
                    min: 5,
                    max: 90,
                    color: FF.accent,
                    icon: Icons.timer_rounded,
                    onChanged: (v) => setState(() => _focus = v),
                  ),
                  const SizedBox(height: 16),
                  _buildSliderCard(
                    label: 'Short Break',
                    value: _short,
                    min: 1,
                    max: 15,
                    color: FF.success,
                    icon: Icons.coffee_rounded,
                    onChanged: (v) => setState(() => _short = v),
                  ),
                  const SizedBox(height: 16),
                  _buildSliderCard(
                    label: 'Long Break',
                    value: _long,
                    min: 5,
                    max: 30,
                    color: FF.purple,
                    icon: Icons.self_improvement_rounded,
                    onChanged: (v) => setState(() => _long = v),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FF.accentFill,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Save Settings',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FF.accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: FF.accent.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: FF.accent, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Timer durations are saved to your account. Strict Focus and reminder audio stay on this device.',
              style: TextStyle(color: FF.textSec, fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliderCard({
    required String label,
    required int value,
    required int min,
    required int max,
    required Color color,
    required IconData icon,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: FF.panel(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: FF.textPri,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$value min',
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: color,
              inactiveTrackColor: FF.divider,
              thumbColor: color,
              overlayColor: color.withOpacity(0.15),
              trackHeight: 4,
            ),
            child: Slider(
              value: value.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$min min',
                style: TextStyle(color: FF.textSec, fontSize: 11),
              ),
              Text(
                '$max min',
                style: TextStyle(color: FF.textSec, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

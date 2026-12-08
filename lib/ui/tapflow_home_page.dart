import 'package:flutter/material.dart';

import '../core/models/click_profile.dart';
import '../core/models/execution_state.dart';
import '../core/models/sequence_step.dart';
import '../state/tapflow_controller.dart';
import 'widgets/shortcut_dialog.dart';
import 'widgets/step_editor_dialog.dart';

class TapFlowHomePage extends StatefulWidget {
  const TapFlowHomePage({super.key, required this.controller});

  final TapFlowController controller;

  @override
  State<TapFlowHomePage> createState() => _TapFlowHomePageState();
}

class _TapFlowHomePageState extends State<TapFlowHomePage> {
  TapFlowController get _ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    _ctrl.initialize();
  }

  String _formatElapsed(int ms) {
    final totalSeconds = ms ~/ 1000;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    final tenths = ((ms % 1000) ~/ 100).toString();
    return '$minutes:$seconds.$tenths';
  }

  Future<void> _handleStart() async {
    final profile = _ctrl.activeProfile;
    if (profile == null) return;

    final validation = _ctrl.validateForStart();
    if (!validation.isValid) {
      await _ctrl.startSequence();
      return;
    }

    if (profile.runLimit.isUnlimited) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm Unlimited Run'),
          content: Text(
            'This profile is set to run indefinitely until you stop it.\n\n'
            '${_ctrl.capabilities.canGlobalEmergencyShortcut ? 'Press ${profile.emergencyShortcut} or click Emergency Stop at any time to halt.' : 'Use the Stop button${_ctrl.capabilities.platform.name == 'android' ? ' or the notification Stop action' : ''} to halt.'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Start Unlimited Run'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    await _ctrl.startSequence();
  }

  Future<void> _showProfileNameDialog({required bool isRename}) async {
    final current = _ctrl.activeProfile;
    final textCtrl = TextEditingController(
      text: isRename ? (current?.name ?? '') : '',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isRename ? 'Rename Profile' : 'New Profile'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Profile Name',
            hintText: 'e.g. Form Entry Helper',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
            child: Text(isRename ? 'Save' : 'Create'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (result != null && result.isNotEmpty) {
      if (isRename) {
        await _ctrl.renameActiveProfile(result);
      } else {
        await _ctrl.createProfile(result);
      }
    }
  }

  Future<void> _openStepEditor({int? index}) async {
    final profile = _ctrl.activeProfile;
    if (profile == null) return;
    final initial = index != null ? profile.steps[index] : null;
    final edited = await showDialog<SequenceStep>(
      context: context,
      builder: (ctx) => StepEditorDialog(
        initialStep: initial,
        existingSteps: profile.steps,
        capabilities: _ctrl.capabilities,
        onCaptureCoordinate: _ctrl.captureCoordinateFromScreen,
      ),
    );
    if (edited != null) {
      if (index != null) {
        await _ctrl.updateStep(index, edited);
      } else {
        await _ctrl.addStep(edited);
      }
    }
  }

  Future<void> _openShortcutDialog() async {
    final profile = _ctrl.activeProfile;
    if (profile == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => ShortcutDialog(
        currentShortcut: profile.emergencyShortcut,
        onApply: _ctrl.applyEmergencyShortcut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final caps = _ctrl.capabilities;
        final snap = _ctrl.snapshot;
        final profile = _ctrl.activeProfile;
        final isRunning = snap.status == ExecutionStatus.running;
        final isPaused = snap.status == ExecutionStatus.paused;
        final isStopped = snap.status == ExecutionStatus.stopped;

        final width = MediaQuery.sizeOf(context).width;
        final isCompactAppBar = width < 960;
        final isNarrow = width < 520;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.touch_app_rounded, size: 24),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'TapFlow',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 10),
                _StatusPill(status: snap.status),
              ],
            ),
            actions: [
              if (!isCompactAppBar &&
                  caps.canGlobalEmergencyShortcut &&
                  profile != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    avatar: const Icon(Icons.keyboard_rounded, size: 16),
                    label: Text('Stop Key: ${profile.emergencyShortcut}'),
                    tooltip: 'Change emergency-stop shortcut',
                    onPressed: isStopped ? _openShortcutDialog : null,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isStopped ? null : _ctrl.emergencyStop,
                  icon: const Icon(Icons.stop_circle_rounded, size: 18),
                  label: Text(isNarrow ? 'Stop' : 'Emergency Stop'),
                ),
              ),
            ],
          ),
          body: !_ctrl.initialized
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 900;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _PlatformBanner(
                            capabilities: caps,
                            onOpenSettings: _ctrl.openPermissionSettings,
                            onRefresh: _ctrl.refreshCapabilities,
                          ),
                          if (_ctrl.shortcutError != null) ...[
                            const SizedBox(height: 12),
                            _ErrorBanner(
                              message: _ctrl.shortcutError!,
                              onDismiss: null,
                            ),
                          ],
                          if (_ctrl.bannerError != null || snap.lastError != null) ...[
                            const SizedBox(height: 12),
                            _ErrorBanner(
                              message: _ctrl.bannerError ?? snap.lastError!,
                              onDismiss: _ctrl.clearBannerError,
                            ),
                          ],
                          const SizedBox(height: 14),
                          _ProfileBar(
                            profiles: _ctrl.profiles,
                            selectedIndex: _ctrl.selectedProfileIndex,
                            isStopped: isStopped,
                            onSelect: _ctrl.selectProfile,
                            onCreate: () => _showProfileNameDialog(isRename: false),
                            onRename: () => _showProfileNameDialog(isRename: true),
                            onDelete: _ctrl.profiles.length > 1 && isStopped
                                ? _ctrl.deleteActiveProfile
                                : null,
                          ),
                          const SizedBox(height: 16),
                          if (profile != null)
                            isWide
                                ? Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: _SequencePanel(
                                          profile: profile,
                                          snapshot: snap,
                                          isStopped: isStopped,
                                          onAdd: () => _openStepEditor(),
                                          onEdit: (i) => _openStepEditor(index: i),
                                          onDelete: _ctrl.removeStep,
                                          onMoveUp: (i) => _ctrl.moveStep(i, i - 1),
                                          onMoveDown: (i) => _ctrl.moveStep(i, i + 1),
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        flex: 2,
                                        child: _ControlsAndTelemetryPanel(
                                          profile: profile,
                                          capabilities: caps,
                                          snapshot: snap,
                                          validationErrors:
                                              _ctrl.currentValidation.errors,
                                          elapsedText:
                                              _formatElapsed(snap.elapsedMs),
                                          isRunning: isRunning,
                                          isPaused: isPaused,
                                          isStopped: isStopped,
                                          onStart: _handleStart,
                                          onPause: _ctrl.pauseSequence,
                                          onResume: _ctrl.resumeSequence,
                                          onStop: _ctrl.stopSequence,
                                          onUpdateRunLimit: _ctrl.updateRunLimit,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      _ControlsAndTelemetryPanel(
                                        profile: profile,
                                        capabilities: caps,
                                        snapshot: snap,
                                        validationErrors:
                                            _ctrl.currentValidation.errors,
                                        elapsedText:
                                            _formatElapsed(snap.elapsedMs),
                                        isRunning: isRunning,
                                        isPaused: isPaused,
                                        isStopped: isStopped,
                                        onStart: _handleStart,
                                        onPause: _ctrl.pauseSequence,
                                        onResume: _ctrl.resumeSequence,
                                        onStop: _ctrl.stopSequence,
                                        onUpdateRunLimit: _ctrl.updateRunLimit,
                                      ),
                                      const SizedBox(height: 16),
                                      _SequencePanel(
                                        profile: profile,
                                        snapshot: snap,
                                        isStopped: isStopped,
                                        onAdd: () => _openStepEditor(),
                                        onEdit: (i) => _openStepEditor(index: i),
                                        onDelete: _ctrl.removeStep,
                                        onMoveUp: (i) => _ctrl.moveStep(i, i - 1),
                                        onMoveDown: (i) => _ctrl.moveStep(i, i + 1),
                                      ),
                                    ],
                                  ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final ExecutionStatus status;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;

    switch (status) {
      case ExecutionStatus.running:
        bg = Colors.green.shade100;
        fg = Colors.green.shade900;
        icon = Icons.play_circle_filled_rounded;
        break;
      case ExecutionStatus.paused:
        bg = Colors.amber.shade100;
        fg = Colors.amber.shade900;
        icon = Icons.pause_circle_filled_rounded;
        break;
      case ExecutionStatus.stopped:
        bg = Colors.grey.shade200;
        fg = Colors.grey.shade800;
        icon = Icons.stop_circle_outlined;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            status.displayName,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformBanner extends StatelessWidget {
  const _PlatformBanner({
    required this.capabilities,
    required this.onOpenSettings,
    required this.onRefresh,
  });

  final dynamic capabilities;
  final VoidCallback onOpenSettings;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final bool ready = capabilities.canExecuteSequences as bool;
    final Color borderColor =
        ready ? Colors.green.shade300 : Colors.orange.shade300;
    final Color bgColor =
        ready ? Colors.green.shade50 : Colors.orange.shade50;
    final IconData icon =
        ready ? Icons.verified_user_rounded : Icons.info_outline_rounded;

    return Card(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              color: ready ? Colors.green.shade800 : Colors.orange.shade900,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    capabilities.statusHeadline as String,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(capabilities.permissionExplanation as String),
                  if (capabilities.limitationNotice != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      capabilities.limitationNotice as String,
                      style: TextStyle(
                        color: Colors.grey.shade800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (capabilities.canOpenPermissionSettings as bool) ...[
              const SizedBox(width: 8),
              Column(
                children: [
                  FilledButton.tonal(
                    onPressed: onOpenSettings,
                    child: const Text('Open Settings'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: onRefresh,
                    child: const Text('Refresh Status'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      backgroundColor: Colors.red.shade50,
      leading: Icon(Icons.error_outline, color: Colors.red.shade800),
      content: Text(
        message,
        style: TextStyle(color: Colors.red.shade900),
      ),
      actions: [
        if (onDismiss != null)
          TextButton(
            onPressed: onDismiss,
            child: const Text('Dismiss'),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }
}

class _ProfileBar extends StatelessWidget {
  const _ProfileBar({
    required this.profiles,
    required this.selectedIndex,
    required this.isStopped,
    required this.onSelect,
    required this.onCreate,
    required this.onRename,
    required this.onDelete,
  });

  final List<ClickProfile> profiles;
  final int selectedIndex;
  final bool isStopped;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;
  final VoidCallback onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Profile:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            SizedBox(
              width: 260,
              child: DropdownButtonFormField<int>(
                initialValue: selectedIndex,
                isExpanded: true,
                isDense: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: List.generate(profiles.length, (i) {
                  return DropdownMenuItem(
                    value: i,
                    child: Text(
                      profiles[i].name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
                onChanged: isStopped
                    ? (idx) {
                        if (idx != null) onSelect(idx);
                      }
                    : null,
              ),
            ),
            OutlinedButton.icon(
              onPressed: isStopped ? onCreate : null,
              icon: const Icon(Icons.add),
              label: const Text('New Profile'),
            ),
            OutlinedButton.icon(
              onPressed: isStopped ? onRename : null,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Rename'),
            ),
            IconButton(
              tooltip: 'Delete Profile',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _SequencePanel extends StatelessWidget {
  const _SequencePanel({
    required this.profile,
    required this.snapshot,
    required this.isStopped,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final ClickProfile profile;
  final ExecutionSnapshot snapshot;
  final bool isStopped;
  final VoidCallback onAdd;
  final ValueChanged<int> onEdit;
  final ValueChanged<int> onDelete;
  final ValueChanged<int> onMoveUp;
  final ValueChanged<int> onMoveDown;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Action Sequence',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                FilledButton.icon(
                  onPressed: isStopped ? onAdd : null,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Add Step'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (profile.steps.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'No steps yet. Click "Add Step" to add a Click, Wait, Repeat, or Pause action.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: profile.steps.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final step = profile.steps[index];
                  final isActive = snapshot.status != ExecutionStatus.stopped &&
                      snapshot.currentStepIndex == index;
                  return Container(
                    decoration: BoxDecoration(
                      color: isActive
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isActive
                            ? Theme.of(context).colorScheme.primary
                            : Colors.grey.shade300,
                      ),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text('${index + 1}'),
                      ),
                      title: Text(
                        step.effectiveLabel(index),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(_describeStep(step)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Move Up',
                            onPressed: isStopped && index > 0
                                ? () => onMoveUp(index)
                                : null,
                            icon: const Icon(Icons.arrow_upward, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Move Down',
                            onPressed:
                                isStopped && index < profile.steps.length - 1
                                    ? () => onMoveDown(index)
                                    : null,
                            icon: const Icon(Icons.arrow_downward, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Edit Step',
                            onPressed: isStopped ? () => onEdit(index) : null,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Delete Step',
                            onPressed: isStopped ? () => onDelete(index) : null,
                            icon: const Icon(Icons.delete_outline, size: 18),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  String _describeStep(SequenceStep step) {
    switch (step.type) {
      case StepType.click:
        return '${step.button.displayName} at (${step.x}, ${step.y}) • '
            'Before ${step.delayBeforeMs}ms, After ${step.delayAfterMs}ms • '
            'Repeat ×${step.repeatCount}';
      case StepType.wait:
        return 'Wait ${step.durationMs}ms • Repeat ×${step.repeatCount}';
      case StepType.repeatStep:
        return 'Repeats Step ${step.targetStepIndex + 1} ×${step.repeatCount}';
      case StepType.pause:
        return 'Pauses sequence until Resume is clicked';
    }
  }
}

class _ControlsAndTelemetryPanel extends StatefulWidget {
  const _ControlsAndTelemetryPanel({
    required this.profile,
    required this.capabilities,
    required this.snapshot,
    required this.validationErrors,
    required this.elapsedText,
    required this.isRunning,
    required this.isPaused,
    required this.isStopped,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onUpdateRunLimit,
  });

  final ClickProfile profile;
  final dynamic capabilities;
  final ExecutionSnapshot snapshot;
  final List<String> validationErrors;
  final String elapsedText;
  final bool isRunning;
  final bool isPaused;
  final bool isStopped;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final ValueChanged<RunLimit> onUpdateRunLimit;

  @override
  State<_ControlsAndTelemetryPanel> createState() =>
      _ControlsAndTelemetryPanelState();
}

class _ControlsAndTelemetryPanelState
    extends State<_ControlsAndTelemetryPanel> {
  late TextEditingController _limitValueCtrl;

  @override
  void initState() {
    super.initState();
    _limitValueCtrl =
        TextEditingController(text: '${widget.profile.runLimit.value}');
  }

  @override
  void didUpdateWidget(covariant _ControlsAndTelemetryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.profile.runLimit.value != widget.profile.runLimit.value) {
      _limitValueCtrl.text = '${widget.profile.runLimit.value}';
    }
  }

  @override
  void dispose() {
    _limitValueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canExecute = widget.capabilities.canExecuteSequences as bool;
    final limit = widget.profile.runLimit;
    final snap = widget.snapshot;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Run Controls',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          canExecute && widget.isStopped ? widget.onStart : null,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start'),
                    ),
                    if (widget.isRunning)
                      FilledButton.tonalIcon(
                        onPressed: widget.onPause,
                        icon: const Icon(Icons.pause_rounded),
                        label: const Text('Pause'),
                      ),
                    if (widget.isPaused)
                      FilledButton.tonalIcon(
                        onPressed: widget.onResume,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Resume'),
                      ),
                    OutlinedButton.icon(
                      onPressed: !widget.isStopped ? widget.onStop : null,
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Stop'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<RunLimitMode>(
                  initialValue: limit.mode,
                  decoration: const InputDecoration(
                    labelText: 'Overall Run Limit',
                    border: OutlineInputBorder(),
                  ),
                  items: RunLimitMode.values
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text(m.displayName),
                        ),
                      )
                      .toList(),
                  onChanged: widget.isStopped
                      ? (mode) {
                          if (mode != null) {
                            widget.onUpdateRunLimit(limit.copyWith(mode: mode));
                          }
                        }
                      : null,
                ),
                if (!limit.isUnlimited) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _limitValueCtrl,
                    enabled: widget.isStopped,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: limit.mode == RunLimitMode.cycles
                          ? 'Number of Cycles'
                          : limit.mode == RunLimitMode.clicks
                              ? 'Maximum Clicks'
                              : 'Maximum Seconds',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (val) {
                      final parsed = int.tryParse(val.trim());
                      if (parsed != null && parsed >= 1) {
                        widget.onUpdateRunLimit(limit.copyWith(value: parsed));
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Live Status & Telemetry',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                _TelemetryRow(
                  label: 'Current Step',
                  value: snap.currentStepIndex >= 0
                      ? '#${snap.currentStepIndex + 1} — ${snap.currentStepLabel}'
                      : snap.currentStepLabel,
                ),
                _TelemetryRow(
                  label: 'Coordinates',
                  value: snap.currentX != null && snap.currentY != null
                      ? '(${snap.currentX}, ${snap.currentY})'
                      : '—',
                ),
                _TelemetryRow(
                  label: 'Elapsed Time',
                  value: widget.elapsedText,
                ),
                _TelemetryRow(
                  label: 'Completed Clicks',
                  value: '${snap.completedClicks}',
                ),
                _TelemetryRow(
                  label: 'Completed Cycles',
                  value: '${snap.completedCycles}',
                ),
              ],
            ),
          ),
        ),
        if (widget.validationErrors.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            color: Colors.amber.shade50,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Check Settings',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  ...widget.validationErrors.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $e'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TelemetryRow extends StatelessWidget {
  const _TelemetryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey.shade700),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
